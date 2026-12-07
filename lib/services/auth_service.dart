import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A user-facing auth error. [message] is safe to show on screen as-is.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => 'AuthFailure: $message';
}

enum SignUpOutcome {
  /// The account is ready and the user is signed in.
  signedIn,

  /// Email confirmation is on; the user must tap the link we emailed them.
  confirmEmail,
}

/// The only place the app talks to Supabase Auth, so screens deal in plain
/// results and [AuthFailure] messages rather than Supabase types and errors.
///
/// Accounts are optional: when Supabase isn't configured the client is null,
/// [isAvailable] is false and every action fails with a friendly message.
class AuthService {
  AuthService(this._client) {
    // Logs launches with a saved session, sign ins, sign outs and token
    // refreshes, whichever screen caused them.
    _client?.auth.onAuthStateChange.listen(
      (state) => _log(
        'state ${state.event.name}, user ${state.session?.user.id ?? 'none'}',
      ),
      onError: (Object error) => _log('state error: $error'),
    );
  }

  final SupabaseClient? _client;

  /// For new passwords, on sign up and reset.
  static const minPasswordLength = 8;

  bool get isAvailable => _client != null;

  User? get currentUser => _client?.auth.currentUser;

  /// Supabase saves the session on the device, so this stays true across
  /// launches until [signOut].
  bool get isSignedIn => currentUser != null;

  String? get userId => currentUser?.id;

  /// Null for an Apple account that hid its email.
  String? get email => currentUser?.email;

  /// The name friends will see, captured at sign-up.
  String? get displayName =>
      currentUser?.userMetadata?['display_name'] as String?;

  Stream<AuthState> get authChanges =>
      _client?.auth.onAuthStateChange ?? const Stream.empty();

  Future<SignUpOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _run(
      'sign up ${_mask(email)}',
      () => _auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': name.trim()},
      ),
    );
    final user = response.user;
    // With email confirmation on, an already-registered email "succeeds" with
    // no identities rather than erroring, so log that too.
    _log(
      'sign up result: user ${user?.id}, '
      'session ${response.session != null}, '
      'identities ${user?.identities?.length}',
    );
    return response.session == null
        ? SignUpOutcome.confirmEmail
        : SignUpOutcome.signedIn;
  }

  Future<void> signIn({required String email, required String password}) async {
    final response = await _run(
      'log in ${_mask(email)}',
      () => _auth.signInWithPassword(email: email.trim(), password: password),
    );
    _log('log in result: user ${response.user?.id}');
  }

  /// Signs in (or up) with the native Apple sheet. Returns false if the user
  /// closed the sheet, which isn't an error.
  Future<bool> signInWithApple() async {
    final auth = _auth;
    // Apple gets the hash, Supabase the raw value, so Supabase can check the
    // token was minted for this request.
    final rawNonce = auth.generateRawNonce();
    final AuthorizationCredentialAppleID credential;
    _log('Apple: opening sheet');
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) {
        _log('Apple: sheet closed by user');
        return false;
      }
      _log('Apple: sheet failed (${error.code.name}): ${error.message}');
      throw const AuthFailure('Couldn’t sign in with Apple. Please try again.');
    } on Exception catch (error, stack) {
      _log('Apple: sheet failed: $error\n$stack');
      throw const AuthFailure('Couldn’t sign in with Apple. Please try again.');
    }

    // Presence only; the values are personal.
    _log(
      'Apple: got credential, token ${credential.identityToken != null}, '
      'email ${credential.email != null}, name ${credential.givenName != null}',
    );
    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const AuthFailure('Couldn’t sign in with Apple. Please try again.');
    }
    // Apple shares the name only on the very first sign-in, and it isn't in
    // the token, so save it ourselves while we have it.
    final name = [
      credential.givenName,
      credential.familyName,
    ].whereType<String>().join(' ').trim();
    // Signing in lands a moment before the name is saved; don't ask for one
    // in between.
    _savingAppleName = name.isNotEmpty;
    try {
      await _run(
        'Apple: Supabase sign in',
        () => auth.signInWithIdToken(
          provider: OAuthProvider.apple,
          idToken: idToken,
          nonce: rawNonce,
        ),
      );
      if (name.isNotEmpty && (displayName ?? '').trim().isEmpty) {
        await _run(
          'Apple: save name',
          () => auth.updateUser(UserAttributes(data: {'display_name': name})),
        );
      }
    } finally {
      _savingAppleName = false;
    }
    return true;
  }

  Future<void> sendPasswordReset(String email) => _run(
    'password reset ${_mask(email)}',
    () => _auth.resetPasswordForEmail(email.trim()),
  );

  /// Checks the code from the reset email. On success the user is signed in,
  /// so [setPassword] can change their password.
  Future<void> verifyResetCode({required String email, required String code}) =>
      _run(
        'reset: check code ${_mask(email)}',
        () => _auth.verifyOTP(
          email: email.trim(),
          token: code.trim(),
          type: OtpType.recovery,
        ),
      );

  Future<void> setPassword(String password) => _run(
    'set password',
    () => _auth.updateUser(UserAttributes(password: password)),
  );

  /// Sets the name friends see (a database trigger copies it to `profiles`).
  Future<void> setDisplayName(String name) => _run(
    'set name',
    () => _auth.updateUser(UserAttributes(data: {'display_name': name.trim()})),
  );

  /// Whether the signed-in user still needs a name, as when Apple didn't share
  /// one.
  bool get needsName =>
      isSignedIn &&
      !_savingAppleName &&
      (displayName == null || displayName!.trim().isEmpty);

  bool _savingAppleName = false;

  Future<void> signOut() => _run('sign out', () => _auth.signOut());

  /// Permanently deletes the account and everything in it (see
  /// `delete_account` in supabase/migrations/), then signs out here.
  Future<void> deleteAccount() async {
    final client = _client;
    if (client == null) {
      throw const AuthFailure('Accounts aren’t available right now.');
    }
    await _run('delete account', () => client.rpc('delete_account'));
    // The server session went with the account; this clears the saved one.
    await signOut();
  }

  GoTrueClient get _auth {
    final client = _client;
    if (client == null) {
      throw const AuthFailure('Accounts aren’t available right now.');
    }
    return client.auth;
  }

  /// Runs a Supabase call, logging start, success and the full error, and
  /// turning failures into [AuthFailure]s.
  Future<T> _run<T>(String what, Future<T> Function() action) async {
    _log('$what: started');
    try {
      final result = await action();
      _log('$what: succeeded');
      return result;
    } on AuthFailure catch (failure) {
      _log('$what: failed: ${failure.message}');
      rethrow;
    } on AuthException catch (error) {
      _log(
        '$what: failed: ${error.runtimeType} code ${error.code}, '
        'status ${error.statusCode}, message "${error.message}"',
      );
      if (error.statusCode == '401') _logKey();
      throw AuthFailure(messageFor(error));
    } on Exception catch (error, stack) {
      _log('$what: failed unexpectedly: $error\n$stack');
      throw const AuthFailure('Something went wrong. Please try again.');
    }
  }

  // debugPrint also reaches the device log in release and TestFlight builds,
  // so never pass it passwords or tokens.
  static void _log(String message) => debugPrint('[Auth] $message');

  /// Which key the requests carried, masked, for "Invalid API key" errors.
  void _logKey() {
    final headers = _client?.auth.headers ?? const {};
    String mask(String? v) => v == null
        ? 'none'
        : '${v.substring(0, v.length.clamp(0, 22))}…'
              '${v.substring((v.length - 4).clamp(0, v.length))} (${v.length} chars)';
    _log(
      'sent apikey ${mask(headers['apikey'])}, '
      'Authorization ${mask(headers['Authorization'])}',
    );
  }

  /// "jeet@example.com" → "j***@example.com": enough to tell accounts apart.
  static String _mask(String email) {
    final address = email.trim();
    final at = address.indexOf('@');
    if (at < 1) return '(invalid email)';
    return '${address[0]}***${address.substring(at)}';
  }

  /// Maps Supabase error codes to plain language. The codes are the strings
  /// listed at supabase.com/docs/guides/auth/debugging/error-codes.
  @visibleForTesting
  static String messageFor(AuthException error) {
    if (error is AuthRetryableFetchException) {
      return 'Couldn’t connect. Check your internet connection and try again.';
    }
    return switch (error.code) {
      'invalid_credentials' => 'That email or password doesn’t match.',
      'user_already_exists' || 'email_exists' =>
        'That email is already registered. Try signing in instead.',
      'email_address_invalid' => 'Please enter a valid email address.',
      'weak_password' => 'Please choose a stronger password.',
      'email_not_confirmed' =>
        'Please confirm your email first — check your inbox for the link.',
      'over_email_send_rate_limit' || 'over_request_rate_limit' =>
        'Too many attempts. Please wait a moment and try again.',
      'signup_disabled' => 'New sign-ups are paused right now.',
      'otp_expired' =>
        'That code is wrong or has expired. Check the latest email, or send '
            'a new code.',
      'same_password' => 'Choose a password different from your old one.',
      _ => 'Something went wrong. Please try again.',
    };
  }
}
