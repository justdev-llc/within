import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'friends_service.dart';

/// A few words from a friend, shown on my widget for 24 hours.
@immutable
class Note {
  const Note({
    required this.id,
    required this.senderId,
    this.senderName,
    required this.body,
    required this.expiresAt,
  });

  factory Note.fromRow(Map<String, dynamic> row) => Note(
    id: row['id'] as String,
    senderId: row['sender_id'] as String,
    senderName: row['sender_name'] as String?,
    body: row['body'] as String,
    expiresAt: DateTime.parse(row['expires_at'] as String),
  );

  final String id;
  final String senderId;
  final String? senderName;
  final String body;
  final DateTime expiresAt;

  String get from => senderName ?? 'A friend';

  /// The shape the widget reads from the App Group, matching `widget_note`.
  Map<String, Object?> toJson() => {
    'id': id,
    'sender_id': senderId,
    'sender_name': senderName,
    'body': body,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };
}

/// Sending, showing, hiding and reporting notes, through the tables and
/// functions in `supabase/migrations/`. Failures surface as [FriendsFailure]s,
/// like the rest of the friends feature.
class NotesService {
  NotesService(this._client);

  final SupabaseClient? _client;

  static const maxLength = 80;

  bool get isAvailable => _client != null;

  Future<void> send({
    required String friendId,
    required String body,
    String? teachingId,
  }) {
    final problem = problemWith(body);
    if (problem != null) return Future.error(FriendsFailure(problem));
    return _run(
      'send note',
      () => _db.from('messages').insert({
        'recipient_id': friendId,
        'body': body.trim(),
        'teaching_id': ?teachingId,
      }),
    );
  }

  /// The note my widget shows right now, if any.
  Future<Note?> current() => _run('load note', () async {
    final rows = await _db.rpc('my_note') as List<dynamic>;
    return rows.isEmpty
        ? null
        : Note.fromRow(rows.first as Map<String, dynamic>);
  });

  /// Takes the note off my widget (and the app).
  Future<void> hide(Note note) => _run(
    'hide note',
    () => _db
        .from('messages')
        .update({'hidden_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', note.id),
  );

  /// Files a report for review; the database records the real sender and a
  /// copy of the text.
  Future<void> report(Note note) => _run(
    'report note',
    () => _db.from('reports').insert({
      'reported_id': note.senderId,
      'message_id': note.id,
      'reason': 'Reported from the app',
    }),
  );

  /// A key that lets the widget read my current note, and nothing else.
  Future<String> createWidgetKey() => _run(
    'create widget key',
    () async => await _db.rpc('create_widget_key') as String,
  );

  Future<void> deleteWidgetKey(String key) => _run(
    'delete widget key',
    () => _db.rpc('delete_widget_key', params: {'widget_key': key}),
  );

  /// Sends this phone's notifications to the signed-in account.
  Future<void> registerPushToken(String token, {required bool sandbox}) => _run(
    'register push token',
    () => _db.rpc(
      'register_push_token',
      params: {'token': token, 'sandbox': sandbox},
    ),
  );

  /// Stops this phone getting the account's notifications.
  Future<void> deletePushToken(String token) => _run(
    'delete push token',
    () => _db.rpc('delete_push_token', params: {'token': token}),
  );

  /// Why [body] can't be sent, or null if it can.
  static String? problemWith(String body) {
    final text = body.trim();
    if (text.isEmpty) return 'Write a few words first.';
    // Counted like Postgres's char_length, which the database checks.
    if (text.runes.length > maxLength) {
      return 'Keep it to $maxLength characters so it fits on the widget.';
    }
    if (isOffensive(text)) {
      return 'That note has words that aren’t allowed. Please reword it.';
    }
    return null;
  }

  // A basic list (App Store guideline 1.2 asks for filtering); reports and
  // blocking catch the rest. Whole words, and exact forms where a prefix is
  // innocent ("shitake", "retardant", "rapeseed", "niggling").
  static final _blocked = RegExp(
    r'\b('
    r'f+u+c+k+\w*|motherf\w*|shit|shits|shitty|shithead\w*|bullshit|'
    r'bitch\w*|cunt\w*|dickhead\w*|cock|cocksucker\w*|pussy|asshole\w*|'
    r'arsehole\w*|bastard\w*|slut\w*|whore\w*|wanker\w*|twat\w*|'
    r'nigga\w*|nigger\w*|faggot\w*|retard|retards|retarded|spic|spics|'
    r'kike\w*|tranny|trannies|'
    r'kys|kill yourself|go die|rape|raped|rapes|raping|rapist\w*'
    r')\b',
    caseSensitive: false,
  );

  /// Undoes simple disguises like "sh1t" and "f.u.c.k" before matching.
  @visibleForTesting
  static bool isOffensive(String text) {
    final plain = text
        .toLowerCase()
        .replaceAllMapped(RegExp(r'[0134578@$]'), (m) => _leet[m[0]]!)
        .replaceAllMapped(RegExp(r'\b(\w)([.\-_*]\w\b)+'), (m) {
          return m[0]!.replaceAll(RegExp(r'[.\-_*]'), '');
        });
    return _blocked.hasMatch(plain);
  }

  static const _leet = {
    '0': 'o',
    '1': 'i',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '7': 't',
    '8': 'b',
    '@': 'a',
    r'$': 's',
  };

  SupabaseClient get _db {
    final client = _client;
    if (client == null) {
      throw const FriendsFailure('Notes aren’t available right now.');
    }
    return client;
  }

  Future<T> _run<T>(String what, Future<T> Function() action) async {
    _log('$what: started');
    try {
      final result = await action();
      _log('$what: succeeded');
      return result;
    } on FriendsFailure catch (failure) {
      _log('$what: failed: ${failure.message}');
      rethrow;
    } on PostgrestException catch (error) {
      _log(
        '$what: failed: code ${error.code}, message "${error.message}", '
        'details ${error.details}',
      );
      throw FriendsFailure(messageFor(error));
    } on Exception catch (error, stack) {
      _log('$what: failed unexpectedly: $error\n$stack');
      throw const FriendsFailure(
        'Couldn’t connect. Check your internet connection and try again.',
      );
    }
  }

  static void _log(String message) => debugPrint('[Notes] $message');

  @visibleForTesting
  static String messageFor(PostgrestException error) => switch (error.message) {
    'too_many_notes' =>
      'You’ve sent this friend lots of notes today. Try again tomorrow.',
    // Row level security: no longer friends (unfriended or blocked).
    _ when error.code == '42501' => 'You can only send notes to friends.',
    _ => FriendsService.messageFor(error),
  };
}
