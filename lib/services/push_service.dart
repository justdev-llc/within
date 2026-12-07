import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// This phone's address for push notifications.
class PushToken {
  const PushToken(this.token, {required this.sandbox});

  final String token;

  /// From a build run in Xcode, which uses Apple's sandbox servers.
  final bool sandbox;
}

/// Push notifications for new notes, through `AppDelegate.swift`. The server
/// side is `supabase/functions/note-push`.
class PushService {
  PushService({MethodChannel channel = const MethodChannel('within/push')})
    // ignore: prefer_initializing_formals
    : _channel = channel {
    _channel.setMethodCallHandler(_handle);
  }

  final MethodChannel _channel;
  final _tokens = StreamController<PushToken>.broadcast();
  final _notes = StreamController<void>.broadcast();

  /// The latest token, once iOS has handed one over.
  PushToken? token;

  /// This phone's token, each time iOS hands it over (after [register]).
  Stream<PushToken> get tokens => _tokens.stream;

  /// A note arrived while the app was running.
  Stream<void> get notes => _notes.stream;

  /// Asks permission the first time, then requests the token. Returns whether
  /// notifications are allowed.
  Future<bool> register() async {
    try {
      return await _channel.invokeMethod<bool>('register') ?? false;
    } on Exception catch (error) {
      // No plugin (tests, other platforms): notes still arrive, just later.
      debugPrint('[Push] register failed: $error');
      return false;
    }
  }

  Future<void> _handle(MethodCall call) async {
    switch (call.method) {
      case 'token':
        final args = Map<String, Object?>.from(call.arguments as Map);
        final token = PushToken(
          args['token']! as String,
          sandbox: args['sandbox'] as bool? ?? false,
        );
        this.token = token;
        _tokens.add(token);
      case 'note':
        _notes.add(null);
    }
  }
}
