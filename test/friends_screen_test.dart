import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:within/screens/friends_screen.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';

/// Friends kept in memory, standing in for Supabase.
class _FakeFriendsService extends FriendsService {
  _FakeFriendsService({List<Friend> friends = const [], this.failure})
    : _friends = [...friends],
      super(null);

  List<Friend> _friends;
  FriendsFailure? failure;

  /// Fails only redeeming, as with an expired code.
  FriendsFailure? redeemFailure;
  int invitesCreated = 0;
  final redeemed = <String>[];
  final removed = <String>[];
  final blocked = <String>[];

  @override
  bool get isAvailable => true;

  @override
  Future<List<Friend>> friends() async {
    if (failure != null) throw failure!;
    return [..._friends];
  }

  @override
  Future<String> createInvite() async {
    if (failure != null) throw failure!;
    invitesCreated++;
    return 'K7QXM2PA';
  }

  @override
  Future<Friend> redeemInvite(String code) async {
    redeemed.add(code);
    if ((redeemFailure ?? failure) case final failure?) throw failure;
    const friend = Friend(id: 'b', displayName: 'Bob');
    _friends.add(friend);
    return friend;
  }

  @override
  Future<void> setShowOnWidget(String friendId, bool show) async {
    if (failure != null) throw failure!;
    _friends = [
      for (final f in _friends)
        f.id == friendId ? f.copyWith(showOnWidget: show) : f,
    ];
  }

  @override
  Future<void> setMuted(String friendId, bool muted) async {
    if (failure != null) throw failure!;
    _friends = [
      for (final f in _friends) f.id == friendId ? f.copyWith(muted: muted) : f,
    ];
  }

  @override
  Future<void> removeFriend(String friendId) async {
    removed.add(friendId);
    _friends.removeWhere((f) => f.id == friendId);
  }

  @override
  Future<void> block(String friendId) async {
    blocked.add(friendId);
    _friends.removeWhere((f) => f.id == friendId);
  }
}

void main() {
  final shared = <String>[];

  Future<void> open(WidgetTester tester, FriendsService service) async {
    shared.clear();
    await tester.pumpWidget(
      CupertinoApp(
        home: FriendsScreen(
          friendsService: service,
          notesService: NotesService(null),
          share: (text, origin) async => shared.add(text),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  const alice = Friend(id: 'a', displayName: 'Alice');

  testWidgets('lists friends', (tester) async {
    await open(
      tester,
      _FakeFriendsService(
        friends: const [
          alice,
          Friend(id: 'c', showOnWidget: false),
        ],
      ),
    );

    expect(find.text('Alice'), findsOneWidget);
    // Apple may not share a name.
    expect(find.text('A friend'), findsOneWidget);
    expect(find.text('Hidden from your widget'), findsOneWidget);
  });

  testWidgets('with no friends, suggests sharing an invite', (tester) async {
    await open(tester, _FakeFriendsService());

    expect(find.textContaining('No friends yet'), findsOneWidget);
  });

  testWidgets('a failed load offers to try again', (tester) async {
    final service = _FakeFriendsService(
      failure: const FriendsFailure('Couldn’t connect.'),
    );
    await open(tester, service);
    expect(find.text('Couldn’t connect.'), findsOneWidget);

    service.failure = null;
    await tapAndSettle(tester, 'Try again');
    expect(find.textContaining('No friends yet'), findsOneWidget);
  });

  testWidgets('shares an invite link and code, reusing them', (tester) async {
    final service = _FakeFriendsService();
    await open(tester, service);

    await tapAndSettle(tester, 'Share my invite link');
    await tapAndSettle(tester, 'Share my invite link');

    expect(shared, hasLength(2));
    expect(shared.first, contains('within://invite/K7QXM2PA'));
    expect(shared.first, contains('K7QX-M2PA'));
    expect(service.invitesCreated, 1);
  });

  testWidgets('adds a friend by code', (tester) async {
    final service = _FakeFriendsService();
    await open(tester, service);

    await tester.enterText(find.byType(CupertinoTextField), ' k7qx-m2pa ');
    await tapAndSettle(tester, 'Add');

    expect(service.redeemed.single, 'k7qx-m2pa');
    expect(find.text('You’re friends with Bob'), findsOneWidget);
    await tapAndSettle(tester, 'OK');
    expect(find.text('Bob'), findsOneWidget);
  });

  testWidgets('explains a code that didn’t work', (tester) async {
    await open(
      tester,
      _FakeFriendsService()
        ..redeemFailure = FriendsFailure(
          FriendsService.messageFor(
            const PostgrestException(message: 'invite_invalid'),
          ),
        ),
    );

    await tester.enterText(find.byType(CupertinoTextField), 'ZZZZZZZZ');
    await tapAndSettle(tester, 'Add');

    expect(find.text('Couldn’t add friend'), findsOneWidget);
    expect(find.textContaining('didn’t work'), findsOneWidget);
  });

  testWidgets('hides a friend from the widget', (tester) async {
    await open(tester, _FakeFriendsService(friends: const [alice]));

    await tapAndSettle(tester, 'Alice');
    await tapAndSettle(tester, 'Hide from my widget');

    expect(find.text('Hidden from your widget'), findsOneWidget);
  });

  testWidgets('mutes and unmutes a friend', (tester) async {
    final service = _FakeFriendsService(friends: const [alice]);
    await open(tester, service);

    await tapAndSettle(tester, 'Alice');
    await tapAndSettle(tester, 'Mute notifications');
    expect(find.text('Muted'), findsOneWidget);
    expect((await service.friends()).single.muted, isTrue);

    await tapAndSettle(tester, 'Alice');
    await tapAndSettle(tester, 'Unmute notifications');
    expect(find.text('Muted'), findsNothing);
    expect((await service.friends()).single.muted, isFalse);
  });

  testWidgets('removes a friend after confirming', (tester) async {
    final service = _FakeFriendsService(friends: const [alice]);
    await open(tester, service);

    await tapAndSettle(tester, 'Alice');
    await tapAndSettle(tester, 'Remove friend');
    expect(find.text('Remove Alice?'), findsOneWidget);
    await tapAndSettle(tester, 'Remove');

    expect(service.removed.single, 'a');
    expect(find.text('Alice'), findsNothing);
  });

  testWidgets('blocking can be cancelled', (tester) async {
    final service = _FakeFriendsService(friends: const [alice]);
    await open(tester, service);

    await tapAndSettle(tester, 'Alice');
    await tapAndSettle(tester, 'Block Alice');
    await tapAndSettle(tester, 'Cancel');

    expect(service.blocked, isEmpty);
    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets('blocks a friend after confirming', (tester) async {
    final service = _FakeFriendsService(friends: const [alice]);
    await open(tester, service);

    await tapAndSettle(tester, 'Alice');
    await tapAndSettle(tester, 'Block Alice');
    expect(find.textContaining('They won’t be told'), findsOneWidget);
    await tapAndSettle(tester, 'Block');

    expect(service.blocked.single, 'a');
    expect(find.text('Alice'), findsNothing);
  });

  group('FriendsService', () {
    test('formats codes in two halves', () {
      expect(FriendsService.formatCode('K7QXM2PA'), 'K7QX-M2PA');
      expect(FriendsService.formatCode('ABC'), 'ABC');
    });

    test('invite links round-trip', () {
      final link = FriendsService.inviteLink('K7QXM2PA');
      expect(link.toString(), 'within://invite/K7QXM2PA');
      expect(FriendsService.codeFromLink(link), 'K7QXM2PA');
    });

    test('reads codes from links leniently, ignoring other links', () {
      String? code(String link) => FriendsService.codeFromLink(Uri.parse(link));
      expect(code('within://invite/k7qx-m2pa'), 'K7QXM2PA');
      expect(code('within://invite/K7QXM2PA/'), 'K7QXM2PA');
      expect(code('within://invite/'), isNull);
      expect(code('within://invite/TOOSHORT1'), isNull);
      expect(code('within://friends/K7QXM2PA'), isNull);
      expect(code('https://example.com/invite/K7QXM2PA'), isNull);
    });

    test('maps database error codes to friendly text', () {
      String message(String code) => FriendsService.messageFor(
        PostgrestException(message: code, code: 'P0001'),
      );
      expect(message('invite_invalid'), contains('didn’t work'));
      expect(message('invite_own'), contains('your own code'));
      expect(message('too_many_invites'), contains('unused invites'));
      expect(
        message('something else'),
        'Something went wrong. Please try again.',
      );
    });

    test('without Supabase every call fails gently', () {
      expect(FriendsService(null).friends(), throwsA(isA<FriendsFailure>()));
    });
  });
}
