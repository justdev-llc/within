import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:within/app/links.dart';
import 'package:within/app/within_app.dart';
import 'package:within/models/my_quote.dart';
import 'package:within/models/tradition.dart';
import 'package:within/screens/auth_screen.dart';
import 'package:within/screens/friends_screen.dart';
import 'package:within/screens/home_screen.dart';
import 'package:within/screens/name_screen.dart';
import 'package:within/screens/reset_password_screen.dart';
import 'package:within/screens/tradition_screen.dart';
import 'package:within/services/auth_service.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/teaching_service.dart';
import 'package:within/services/widget_service.dart';

class _FakeWidgetService extends WidgetService {
  @override
  Future<MyQuotes> quotes(String owner) async => const MyQuotes();

  @override
  Future<void> saveQuotes(String owner, MyQuotes quotes) async {}

  @override
  Future<void> forgetAccount(String owner) async {}

  @override
  Future<String?> disconnect() async => null;

  /// Each account's choice, as remembered on the phone.
  final chosen = <String, List<Tradition>>{};

  @override
  Future<void> setTraditions(
    List<Tradition> traditions, {
    String? owner,
  }) async {
    if (owner != null) chosen[owner] = traditions;
  }

  @override
  Future<List<Tradition>?> savedTraditions(String owner) async => chosen[owner];

  int forgotten = 0;

  @override
  Future<void> forgetTraditions() async => forgotten++;

  @override
  Future<void> refresh() async {}
}

/// A configured AuthService without a real Supabase client. Signing in flips
/// [isSignedIn] and announces it, as Supabase does.
class _FakeAuthService extends AuthService {
  _FakeAuthService({
    this.signedIn = false,
    this.failure,
    this.outcome = SignUpOutcome.signedIn,
  }) : super(null);

  bool signedIn;
  final AuthFailure? failure;
  final SignUpOutcome outcome;
  final _changes = StreamController<AuthState>.broadcast();
  final signUps = <String>[];
  final logIns = <String>[];
  final resets = <String>[];

  @override
  bool get isAvailable => true;

  @override
  bool get isSignedIn => signedIn;

  /// Whose account signs in.
  String user = 'sam';

  @override
  String? get userId => signedIn ? user : null;

  @override
  Stream<AuthState> get authChanges => _changes.stream;

  void _signIn() {
    signedIn = true;
    _changes.add(AuthState(AuthChangeEvent.signedIn, null));
  }

  @override
  Future<SignUpOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    signUps.add(email);
    if (failure != null) throw failure!;
    if (outcome == SignUpOutcome.signedIn) _signIn();
    return outcome;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    logIns.add(email);
    if (failure != null) throw failure!;
    _signIn();
  }

  @override
  Future<void> sendPasswordReset(String email) async => resets.add(email);

  /// The name friends see; null is an Apple account that didn't share one.
  String? name = 'Sam';

  @override
  String? get displayName => name;

  @override
  Future<void> setDisplayName(String name) async {
    this.name = name;
    _changes.add(AuthState(AuthChangeEvent.userUpdated, null));
  }

  /// The code the reset email "contained".
  String resetCode = '123456';
  final newPasswords = <String>[];

  @override
  Future<void> verifyResetCode({
    required String email,
    required String code,
  }) async {
    if (code != resetCode) {
      throw const AuthFailure('That code is wrong or has expired.');
    }
    _signIn();
  }

  @override
  Future<void> setPassword(String password) async => newPasswords.add(password);

  @override
  Future<void> signOut() async {
    signedIn = false;
    _changes.add(AuthState(AuthChangeEvent.signedOut, null));
  }

  /// What the Apple sheet does: true signs in, false is the user closing it.
  bool appleResult = true;
  int appleAttempts = 0;

  @override
  Future<bool> signInWithApple() async {
    appleAttempts++;
    if (failure != null) throw failure!;
    if (appleResult) _signIn();
    return appleResult;
  }
}

/// Just enough of FriendsService to accept invites from links.
class _FakeFriendsService extends FriendsService {
  _FakeFriendsService() : super(null);

  final redeemed = <String>[];
  FriendsFailure? failure;

  @override
  bool get isAvailable => true;

  @override
  Future<Friend> redeemInvite(String code) async {
    redeemed.add(code);
    if (failure != null) throw failure!;
    return const Friend(id: 'b', displayName: 'Bob');
  }
}

void main() {
  final teachings = TeachingService.fromJsonString(
    File('assets/teachings/buddhism.json').readAsStringSync(),
  );

  Future<void> launch(
    WidgetTester tester,
    AuthService auth, {
    FriendsService? friends,
    Stream<Uri> links = const Stream.empty(),
    List<Tradition>? traditions = const [Tradition.buddhism],
    _FakeWidgetService? widgets,
  }) async {
    await tester.pumpWidget(
      WithinApp(
        teachingService: teachings,
        traditions: traditions,
        loadTeachings: (_, _) async => teachings,
        widgetService: widgets ?? _FakeWidgetService(),
        authService: auth,
        friendsService: friends ?? FriendsService(null),
        notesService: NotesService(null),
        links: links,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fillIn(WidgetTester tester, List<String> values) async {
    final fields = find.byType(CupertinoTextField);
    for (var i = 0; i < values.length; i++) {
      await tester.enterText(fields.at(i), values[i]);
    }
  }

  Future<void> tapAndSettle(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  group('launch', () {
    testWidgets('signed out opens on log in, with no way to skip', (
      tester,
    ) async {
      await launch(tester, _FakeAuthService());

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.text('Welcome to Within'), findsOneWidget);
      expect(find.text('Not now'), findsNothing);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets('links to the terms and privacy policy', (tester) async {
      final opened = <Uri>[];
      await tester.pumpWidget(
        CupertinoApp(
          home: AuthScreen(
            authService: _FakeAuthService(),
            openLink: (link) async => opened.add(link),
          ),
        ),
      );

      expect(find.textContaining('By continuing, you agree'), findsOneWidget);
      await tapAndSettle(tester, 'Terms of Use');
      await tapAndSettle(tester, 'Privacy Policy');

      expect(opened, [WithinLinks.terms, WithinLinks.privacy]);
    });

    testWidgets('a saved session goes straight home', (tester) async {
      await launch(tester, _FakeAuthService(signedIn: true));

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(AuthScreen), findsNothing);
    });

    testWidgets('without Supabase configured goes straight home', (
      tester,
    ) async {
      await launch(tester, AuthService(null));

      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  group('log in', () {
    testWidgets('goes home on success', (tester) async {
      final auth = _FakeAuthService();
      await launch(tester, auth);

      await fillIn(tester, ['jeet@example.com', 'short']);
      await tapAndSettle(tester, 'Log in');

      // Existing passwords aren't held to the new-password length rule.
      expect(auth.logIns.single, 'jeet@example.com');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('requires email and password', (tester) async {
      final auth = _FakeAuthService();
      await launch(tester, auth);

      await tapAndSettle(tester, 'Log in');

      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(auth.logIns, isEmpty);
    });

    testWidgets('shows a failure as an alert and stays', (tester) async {
      final auth = _FakeAuthService(
        failure: const AuthFailure('That email or password doesn’t match.'),
      );
      await launch(tester, auth);

      await fillIn(tester, ['jeet@example.com', 'wrong password']);
      await tapAndSettle(tester, 'Log in');

      expect(find.text('Couldn’t log in'), findsOneWidget);
      expect(
        find.text('That email or password doesn’t match.'),
        findsOneWidget,
      );
      await tapAndSettle(tester, 'OK');
      expect(find.byType(AuthScreen), findsOneWidget);
    });
  });

  group('continue with Apple', () {
    testWidgets('goes home on success', (tester) async {
      final auth = _FakeAuthService();
      await launch(tester, auth);

      await tapAndSettle(tester, 'Continue with Apple');

      expect(auth.appleAttempts, 1);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('a new account chooses its teachings after signing in', (
      tester,
    ) async {
      await launch(tester, _FakeAuthService(), traditions: null);
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(TraditionScreen), findsNothing);

      await tapAndSettle(tester, 'Continue with Apple');
      expect(find.byType(TraditionScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);

      await tapAndSettle(tester, 'Buddhism');
      await tapAndSettle(tester, 'Continue');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('closing the Apple sheet quietly stays', (tester) async {
      final auth = _FakeAuthService()..appleResult = false;
      await launch(tester, auth);

      await tapAndSettle(tester, 'Continue with Apple');

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
    });

    testWidgets('shows a failure as an alert', (tester) async {
      final auth = _FakeAuthService(
        failure: const AuthFailure('Couldn’t sign in with Apple.'),
      );
      await launch(tester, auth);

      await tapAndSettle(tester, 'Continue with Apple');

      expect(find.text('Couldn’t sign in with Apple'), findsOneWidget);
    });

    testWidgets('is offered on sign up too', (tester) async {
      await launch(tester, _FakeAuthService());
      await tapAndSettle(tester, 'Don’t have an account? Sign up');

      expect(find.text('Continue with Apple'), findsOneWidget);
    });
  });

  group('forgot password', () {
    testWidgets('asks for an email first', (tester) async {
      final auth = _FakeAuthService();
      await launch(tester, auth);

      await tapAndSettle(tester, 'Forgot password?');

      expect(find.textContaining('Enter your email above'), findsOneWidget);
      expect(auth.resets, isEmpty);
    });

    testWidgets('sends the reset email', (tester) async {
      final auth = _FakeAuthService();
      await launch(tester, auth);

      await fillIn(tester, ['jeet@example.com']);
      await tapAndSettle(tester, 'Forgot password?');

      expect(auth.resets.single, 'jeet@example.com');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
    });

    Future<void> openReset(WidgetTester tester, _FakeAuthService auth) async {
      await launch(tester, auth);
      await fillIn(tester, ['jeet@example.com']);
      await tapAndSettle(tester, 'Forgot password?');
    }

    testWidgets('a code and new password sign in', (tester) async {
      final auth = _FakeAuthService();
      await openReset(tester, auth);

      await fillIn(tester, ['123456', 'new password']);
      await tapAndSettle(tester, 'Save new password');

      expect(auth.newPasswords, ['new password']);
      expect(find.byType(ResetPasswordScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('explains a wrong code', (tester) async {
      final auth = _FakeAuthService();
      await openReset(tester, auth);

      await fillIn(tester, ['999999', 'new password']);
      await tapAndSettle(tester, 'Save new password');

      expect(find.text('Couldn’t reset your password'), findsOneWidget);
      expect(auth.newPasswords, isEmpty);
    });

    testWidgets('checks the new password’s length', (tester) async {
      final auth = _FakeAuthService();
      await openReset(tester, auth);

      await fillIn(tester, ['123456', 'short']);
      await tapAndSettle(tester, 'Save new password');

      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(auth.newPasswords, isEmpty);
    });

    testWidgets('can send a new code', (tester) async {
      final auth = _FakeAuthService();
      await openReset(tester, auth);

      await tapAndSettle(tester, 'Send a new code');

      expect(auth.resets, ['jeet@example.com', 'jeet@example.com']);
      expect(find.text('New code sent'), findsOneWidget);
    });

    testWidgets('can be cancelled', (tester) async {
      final auth = _FakeAuthService();
      await openReset(tester, auth);

      await tapAndSettle(tester, 'Cancel');

      expect(find.byType(ResetPasswordScreen), findsNothing);
      expect(find.text('Welcome to Within'), findsOneWidget);
    });
  });

  group('name', () {
    testWidgets('asks for one when Apple didn’t share it', (tester) async {
      final auth = _FakeAuthService()..name = null;
      await launch(tester, auth);

      await tapAndSettle(tester, 'Continue with Apple');
      expect(find.byType(NameScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);

      await tester.enterText(find.byType(CupertinoTextField), 'Sam');
      await tapAndSettle(tester, 'Continue');

      expect(auth.name, 'Sam');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('won’t take a blank name', (tester) async {
      final auth = _FakeAuthService(signedIn: true)..name = null;
      await launch(tester, auth);

      await tester.enterText(find.byType(CupertinoTextField), '   ');
      await tapAndSettle(tester, 'Continue');

      expect(find.text('Enter your name.'), findsOneWidget);
      expect(auth.name, isNull);
    });

    testWidgets('can sign out instead', (tester) async {
      final auth = _FakeAuthService(signedIn: true)..name = null;
      await launch(tester, auth);

      await tapAndSettle(tester, 'Not you? Sign out');

      expect(find.byType(AuthScreen), findsOneWidget);
    });

    testWidgets('isn’t asked when the account has one', (tester) async {
      await launch(tester, _FakeAuthService(signedIn: true));

      expect(find.byType(NameScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  group('sign up', () {
    Future<void> openSignUp(WidgetTester tester, AuthService auth) async {
      await launch(tester, auth);
      await tapAndSettle(tester, 'Don’t have an account? Sign up');
    }

    testWidgets('switches in place, keeping the email', (tester) async {
      await launch(tester, _FakeAuthService());

      await fillIn(tester, ['jeet@example.com']);
      await tapAndSettle(tester, 'Don’t have an account? Sign up');

      expect(find.text('Create your account'), findsOneWidget);
      expect(find.byType(CupertinoTextField), findsNWidgets(3));
      expect(find.text('jeet@example.com'), findsOneWidget);
      expect(find.text('Forgot password?'), findsNothing);

      await tapAndSettle(tester, 'Already have an account? Log in');
      expect(find.text('Welcome to Within'), findsOneWidget);
    });

    testWidgets('validates before calling the service', (tester) async {
      final auth = _FakeAuthService();
      await openSignUp(tester, auth);

      await fillIn(tester, ['  ', 'nope', 'short']);
      await tapAndSettle(tester, 'Create account');

      expect(find.text('Enter your name.'), findsOneWidget);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(auth.signUps, isEmpty);
    });

    testWidgets('goes home on success', (tester) async {
      final auth = _FakeAuthService();
      await openSignUp(tester, auth);

      await fillIn(tester, ['Jeet', 'jeet@example.com', 'correct horse']);
      await tapAndSettle(tester, 'Create account');

      expect(auth.signUps.single, 'jeet@example.com');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('with email confirmation, returns to log in', (tester) async {
      final auth = _FakeAuthService(outcome: SignUpOutcome.confirmEmail);
      await openSignUp(tester, auth);

      await fillIn(tester, ['Jeet', 'jeet@example.com', 'correct horse']);
      await tapAndSettle(tester, 'Create account');

      expect(find.text('Check your inbox'), findsOneWidget);
      await tapAndSettle(tester, 'OK');
      expect(find.text('Welcome to Within'), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });
  });

  group('sign out', () {
    testWidgets('from the account button returns to log in', (tester) async {
      await launch(tester, _FakeAuthService(signedIn: true));

      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sign out');

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets('the next person to sign in chooses their teachings', (
      tester,
    ) async {
      final auth = _FakeAuthService(signedIn: true);
      await launch(tester, auth);

      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sign out');
      auth.user = 'alex';
      await tapAndSettle(tester, 'Continue with Apple');

      expect(find.byType(TraditionScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets('signing back in brings back my teachings', (tester) async {
      final widgets = _FakeWidgetService();
      await launch(
        tester,
        _FakeAuthService(signedIn: true),
        traditions: [Tradition.islam],
        widgets: widgets,
      );
      // Remembered for this account at launch.
      expect(widgets.chosen['sam'], [Tradition.islam]);

      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sign out');
      await tapAndSettle(tester, 'Continue with Apple');

      expect(find.byType(TraditionScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.widget<HomeScreen>(find.byType(HomeScreen)).traditions, [
        Tradition.islam,
      ]);
    });

    testWidgets('each account gets back its own teachings', (tester) async {
      final auth = _FakeAuthService(signedIn: true);
      final widgets = _FakeWidgetService()
        ..chosen['alex'] = [Tradition.hinduism];
      await launch(
        tester,
        auth,
        traditions: [Tradition.islam],
        widgets: widgets,
      );

      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sign out');
      auth.user = 'alex';
      await tapAndSettle(tester, 'Continue with Apple');

      expect(tester.widget<HomeScreen>(find.byType(HomeScreen)).traditions, [
        Tradition.hinduism,
      ]);
    });

    testWidgets('closes screens opened over home', (tester) async {
      final auth = _FakeAuthService(signedIn: true);
      await launch(tester, auth);

      await tester.tap(find.byIcon(CupertinoIcons.person_2));
      await tester.pumpAndSettle();
      expect(find.byType(FriendsScreen), findsOneWidget);

      // As when a session expires while the app is open.
      await auth.signOut();
      await tester.pumpAndSettle();

      expect(find.byType(FriendsScreen), findsNothing);
      expect(find.byType(AuthScreen), findsOneWidget);
    });

    testWidgets('without Supabase there are no account buttons', (
      tester,
    ) async {
      await launch(tester, AuthService(null));

      expect(find.byIcon(CupertinoIcons.person_2), findsNothing);
      expect(find.byIcon(CupertinoIcons.person_crop_circle), findsNothing);
    });
  });

  group('invite links', () {
    testWidgets('wait until the user logs in', (tester) async {
      final auth = _FakeAuthService();
      final friends = _FakeFriendsService();
      final links = StreamController<Uri>();
      await launch(tester, auth, friends: friends, links: links.stream);

      links.add(FriendsService.inviteLink('K7QXM2PA'));
      await tester.pumpAndSettle();
      expect(friends.redeemed, isEmpty);

      await fillIn(tester, ['jeet@example.com', 'password']);
      await tapAndSettle(tester, 'Log in');

      expect(friends.redeemed.single, 'K7QXM2PA');
      expect(find.text('You’re friends with Bob'), findsOneWidget);
    });

    testWidgets('add the friend when logged in', (tester) async {
      final friends = _FakeFriendsService();
      final links = StreamController<Uri>();
      await launch(
        tester,
        _FakeAuthService(signedIn: true),
        friends: friends,
        links: links.stream,
      );

      links.add(Uri.parse('within://invite/k7qx-m2pa'));
      await tester.pumpAndSettle();

      expect(friends.redeemed.single, 'K7QXM2PA');
      expect(find.text('You’re friends with Bob'), findsOneWidget);
      await tapAndSettle(tester, 'OK');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('explain an invite that didn’t work', (tester) async {
      final friends = _FakeFriendsService()
        ..failure = const FriendsFailure('That code didn’t work.');
      final links = StreamController<Uri>();
      await launch(
        tester,
        _FakeAuthService(signedIn: true),
        friends: friends,
        links: links.stream,
      );

      links.add(FriendsService.inviteLink('K7QXM2PA'));
      await tester.pumpAndSettle();

      expect(find.text('Couldn’t add friend'), findsOneWidget);
      expect(find.text('That code didn’t work.'), findsOneWidget);
    });

    testWidgets('ignore other links', (tester) async {
      final friends = _FakeFriendsService();
      final links = StreamController<Uri>();
      await launch(
        tester,
        _FakeAuthService(signedIn: true),
        friends: friends,
        links: links.stream,
      );

      links.add(Uri.parse('within://somewhere-else'));
      await tester.pumpAndSettle();

      expect(friends.redeemed, isEmpty);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
    });
  });
}
