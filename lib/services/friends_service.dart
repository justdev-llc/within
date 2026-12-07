import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A user-facing friends error. [message] is safe to show on screen as-is.
class FriendsFailure implements Exception {
  const FriendsFailure(this.message);

  final String message;

  @override
  String toString() => 'FriendsFailure: $message';
}

/// Someone I'm friends with, and my settings for them.
@immutable
class Friend {
  const Friend({
    required this.id,
    this.displayName,
    this.showOnWidget = true,
    this.muted = false,
  });

  factory Friend.fromRow(Map<String, dynamic> row) => Friend(
    id: row['friend_id'] as String,
    displayName:
        (row['friend'] as Map<String, dynamic>?)?['display_name'] as String?,
    showOnWidget: row['show_on_widget'] as bool? ?? true,
    muted: row['muted'] as bool? ?? false,
  );

  final String id;

  /// Null when they signed in with Apple and Apple didn't share a name.
  final String? displayName;

  /// Whether their messages may replace the teaching on my widget.
  final bool showOnWidget;

  /// No notifications for their notes.
  final bool muted;

  String get name => displayName ?? 'A friend';

  Friend copyWith({bool? showOnWidget, bool? muted}) => Friend(
    id: id,
    displayName: displayName,
    showOnWidget: showOnWidget ?? this.showOnWidget,
    muted: muted ?? this.muted,
  );
}

/// The only place the app talks to the friends tables and functions in
/// `supabase/migrations/20261111000000_friends.sql`. The database enforces
/// who can do what; this just calls it and turns errors into
/// [FriendsFailure] messages.
class FriendsService {
  FriendsService(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  /// Oldest friends first.
  Future<List<Friend>> friends() => _run('load friends', () async {
    final rows = await _db
        .from('friendships')
        // friendships has two keys to profiles; name the friend's one.
        .select(
          'friend_id, show_on_widget, muted, '
          'friend:profiles!friendships_friend_id_fkey(display_name)',
        )
        .order('created_at');
    return rows.map(Friend.fromRow).toList();
  });

  /// A new single-use code, valid for 7 days.
  Future<String> createInvite() => _run(
    'create invite',
    () async => await _db.rpc('create_invite') as String,
  );

  /// Accepts a friend's code; returns the new friend.
  Future<Friend> redeemInvite(String code) => _run('redeem invite', () async {
    final rows = await _db.rpc(
      'redeem_invite',
      params: {'invite_code': code},
    ) as List<dynamic>;
    final row = rows.single as Map<String, dynamic>;
    return Friend(
      id: row['friend_id'] as String,
      displayName: row['display_name'] as String?,
    );
  });

  Future<void> setShowOnWidget(String friendId, bool show) => _run(
    'show on widget $show',
    // Row level security limits this to my own row for them.
    () => _db
        .from('friendships')
        .update({'show_on_widget': show})
        .eq('friend_id', friendId),
  );

  Future<void> setMuted(String friendId, bool muted) => _run(
    'muted $muted',
    // Row level security limits this to my own row for them.
    () => _db
        .from('friendships')
        .update({'muted': muted})
        .eq('friend_id', friendId),
  );

  /// Ends the friendship for both of us.
  Future<void> removeFriend(String friendId) => _run(
    'remove friend',
    () => _db.rpc('remove_friend', params: {'friend': friendId}),
  );

  /// Ends the friendship and stops them re-adding me with a code.
  Future<void> block(String friendId) =>
      _run('block', () => _db.from('blocks').insert({'blocked_id': friendId}));

  /// "K7QXM2PA" → "K7QX-M2PA", easier to read aloud.
  static String formatCode(String code) =>
      code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

  /// within://invite/K7QXM2PA, which opens the app and adds me. The scheme is
  /// registered in ios/Runner/Info.plist.
  static Uri inviteLink(String code) =>
      Uri(scheme: 'within', host: 'invite', path: '/$code');

  /// The code in an invite link, or null for any other link.
  static String? codeFromLink(Uri link) {
    if (link.scheme != 'within' || link.host != 'invite') return null;
    final segments = link.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length != 1) return null;
    // Codes are 8 letters and digits; tolerate dashes and lower case.
    final code = segments.single.toUpperCase().replaceAll(
      RegExp('[^A-Z0-9]'),
      '',
    );
    return code.length == 8 ? code : null;
  }

  /// What the share sheet sends. The code is spelled out too, because some
  /// apps (WhatsApp, often Messages) don't make within:// links tappable.
  static String inviteMessage(String code) =>
      'I’d love for us to be friends on Within 🪷\n'
      '\n'
      'It puts a daily teaching on your Home and Lock Screen, and friends can '
      'send each other a few kind words that show up there instead.\n'
      '\n'
      'Tap to add me:\n'
      '${inviteLink(code)}\n'
      '\n'
      'If the link doesn’t open, go to Friends in Within and enter my code: '
      '${formatCode(code)}\n'
      '(It works once, for 7 days.)';

  SupabaseClient get _db {
    final client = _client;
    if (client == null) {
      throw const FriendsFailure('Friends aren’t available right now.');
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

  static void _log(String message) => debugPrint('[Friends] $message');

  /// The database functions raise these codes as the error message.
  static String messageFor(PostgrestException error) => switch (error.message) {
    'invite_invalid' =>
      'That code didn’t work. It may have expired or been used already — '
          'ask your friend for a new one.',
    'invite_own' => 'That’s your own code. Send it to a friend instead.',
    'too_many_invites' =>
      'You have lots of unused invites. Wait for friends to use them, or '
          'try again in a few days.',
    'not_signed_in' => 'Please log in again.',
    _ => 'Something went wrong. Please try again.',
  };
}
