import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:within/app/links.dart';
import 'package:within/models/my_quote.dart';
import 'package:within/models/tradition.dart';
import 'package:within/screens/compose_note_sheet.dart';
import 'package:within/screens/friends_screen.dart';
import 'package:within/screens/home_screen.dart';
import 'package:within/services/auth_service.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/push_service.dart';
import 'package:within/services/teaching_service.dart';
import 'package:within/services/widget_service.dart';
import 'package:within/widgets/note_card.dart';

class _FakeAuthService extends AuthService {
  _FakeAuthService() : super(null);

  bool signedOut = false;

  @override
  bool get isAvailable => true;

  @override
  bool get isSignedIn => true;

  @override
  String? get userId => 'me';

  @override
  Future<void> signOut() async => signedOut = true;

  bool deleted = false;
  AuthFailure? deleteFailure;

  @override
  Future<void> deleteAccount() async {
    if (deleteFailure != null) throw deleteFailure!;
    deleted = true;
  }
}

class _FakeNotesService extends NotesService {
  _FakeNotesService({this.note}) : super(null);

  Note? note;
  int keysCreated = 0;
  final deletedKeys = <String>[];
  final hidden = <String>[];
  final reported = <String>[];
  final sent = <(String friendId, String body, String? teachingId)>[];

  @override
  bool get isAvailable => true;

  @override
  Future<Note?> current() async => note;

  @override
  Future<String> createWidgetKey() async => 'key-${++keysCreated}';

  @override
  Future<void> deleteWidgetKey(String key) async => deletedKeys.add(key);

  @override
  Future<void> hide(Note note) async {
    hidden.add(note.id);
    if (this.note?.id == note.id) this.note = null;
  }

  @override
  Future<void> report(Note note) async => reported.add(note.id);

  final pushTokens = <String>{};

  @override
  Future<void> registerPushToken(String token, {required bool sandbox}) async =>
      pushTokens.add(token);

  @override
  Future<void> deletePushToken(String token) async => pushTokens.remove(token);

  @override
  Future<void> send({
    required String friendId,
    required String body,
    String? teachingId,
  }) async => sent.add((friendId, body, teachingId));
}

class _FakeFriendsService extends FriendsService {
  _FakeFriendsService() : super(null);

  final blocked = <String>[];

  @override
  bool get isAvailable => true;

  @override
  Future<List<Friend>> friends() async => const [
    Friend(id: 'a', displayName: 'Alice'),
  ];

  @override
  Future<void> block(String friendId) async => blocked.add(friendId);
}

/// Keeps what the app hands the widget in memory instead of the App Group.
class _FakeWidgetService extends WidgetService {
  @override
  Future<MyQuotes> quotes(String owner) async => const MyQuotes();

  @override
  Future<void> saveQuotes(String owner, MyQuotes quotes) async {}

  @override
  Future<void> forgetAccount(String owner) async {}

  String? key;
  String? userId;
  final shownNotes = <Note?>[];

  @override
  Future<void> refresh() async {}

  @override
  Future<String?> widgetKeyFor(String userId) async =>
      this.userId == userId ? key : null;

  @override
  Future<void> connect({
    required String userId,
    required String widgetKey,
  }) async {
    this.userId = userId;
    key = widgetKey;
  }

  @override
  Future<String?> disconnect() async {
    final old = key;
    key = userId = null;
    return old;
  }

  @override
  Future<void> showNote(Note? note) async => shownNotes.add(note);
}

/// Stands in for iOS: allowing notifications hands over a token.
class _FakePushService extends PushService {
  _FakePushService() : super(channel: const MethodChannel('test/push'));

  final _tokenStream = StreamController<PushToken>.broadcast();
  final _noteStream = StreamController<void>.broadcast();
  int registrations = 0;

  @override
  Stream<PushToken> get tokens => _tokenStream.stream;

  @override
  Stream<void> get notes => _noteStream.stream;

  @override
  Future<bool> register() async {
    registrations++;
    token = const PushToken('abc123', sandbox: true);
    _tokenStream.add(token!);
    return true;
  }

  void noteArrives() => _noteStream.add(null);
}

final _bobsNote = Note(
  id: 'n1',
  senderId: 'b',
  senderName: 'Bob',
  body: 'Thinking of you today.',
  expiresAt: DateTime.utc(2099),
);

void main() {
  final teachings = TeachingService.fromJsonString(
    File('assets/teachings/buddhism.json').readAsStringSync(),
  );

  late _FakeAuthService auth;
  late _FakeNotesService notes;
  late _FakeFriendsService friends;
  late _FakeWidgetService widgets;
  late List<Uri> opened;
  late List<List<Tradition>> switched;
  late _FakePushService push;

  Future<void> openHome(WidgetTester tester, {Note? note}) async {
    auth = _FakeAuthService();
    notes = _FakeNotesService(note: note);
    friends = _FakeFriendsService();
    widgets = _FakeWidgetService();
    opened = [];
    switched = [];
    push = _FakePushService();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          teachingService: teachings,
          widgetService: widgets,
          authService: auth,
          friendsService: friends,
          notesService: notes,
          openLink: (link) async => opened.add(link),
          onChangeTraditions: (traditions) async => switched.add(traditions),
          pushService: push,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> openNoteOptions(WidgetTester tester) async {
    await tester.tap(find.byIcon(CupertinoIcons.ellipsis));
    await tester.pumpAndSettle();
  }

  group('home', () {
    testWidgets('shows a friend’s note and hands it to the widget', (
      tester,
    ) async {
      await openHome(tester, note: _bobsNote);

      expect(find.text('FROM BOB'), findsOneWidget);
      expect(find.text('Thinking of you today.'), findsOneWidget);
      // The widget gets its own key, so it can fetch notes on its own.
      expect(widgets.key, 'key-1');
      expect(widgets.userId, 'me');
      expect(widgets.shownNotes.last?.id, 'n1');
    });

    testWidgets('reuses the widget’s key', (tester) async {
      await openHome(tester);
      expect(notes.keysCreated, 1);

      // As when coming back to the app.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(notes.keysCreated, 1);
    });

    testWidgets('without a note shows just the teaching', (tester) async {
      await openHome(tester);

      expect(find.byIcon(CupertinoIcons.ellipsis), findsNothing);
      expect(widgets.shownNotes.last, isNull);
    });

    testWidgets('removes a note from the widget', (tester) async {
      await openHome(tester, note: _bobsNote);

      await openNoteOptions(tester);
      await tapAndSettle(tester, 'Remove from my widget');

      expect(notes.hidden.single, 'n1');
      expect(find.text('Thinking of you today.'), findsNothing);
      expect(widgets.shownNotes.last, isNull);
    });

    testWidgets('reports a note, which also removes it', (tester) async {
      await openHome(tester, note: _bobsNote);

      await openNoteOptions(tester);
      await tapAndSettle(tester, 'Report');
      expect(find.text('Report this note?'), findsOneWidget);
      await tapAndSettle(tester, 'Report');

      expect(notes.reported.single, 'n1');
      expect(notes.hidden.single, 'n1');
      expect(friends.blocked, isEmpty);
      expect(find.text('Thanks for telling us'), findsOneWidget);
    });

    testWidgets('reports and blocks the sender', (tester) async {
      await openHome(tester, note: _bobsNote);

      await openNoteOptions(tester);
      await tapAndSettle(tester, 'Report');
      await tapAndSettle(tester, 'Report and block Bob');

      expect(notes.reported.single, 'n1');
      expect(friends.blocked.single, 'b');
      expect(
        find.textContaining('Bob can’t send you anything'),
        findsOneWidget,
      );
    });

    testWidgets('cancelling a report does nothing', (tester) async {
      await openHome(tester, note: _bobsNote);

      await openNoteOptions(tester);
      await tapAndSettle(tester, 'Report');
      await tapAndSettle(tester, 'Cancel');

      expect(notes.reported, isEmpty);
      expect(find.text('Thinking of you today.'), findsOneWidget);
    });

    testWidgets('offers a helpline', (tester) async {
      await openHome(tester, note: _bobsNote);

      await openNoteOptions(tester);
      await tapAndSettle(tester, 'Need to talk to someone?');

      expect(opened.single, WithinLinks.helplines);
    });

    testWidgets('signing out disconnects the widget and revokes its key', (
      tester,
    ) async {
      await openHome(tester, note: _bobsNote);

      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sign out');

      expect(widgets.key, isNull);
      expect(notes.deletedKeys.single, 'key-1');
      expect(auth.signedOut, isTrue);
    });
  });

  group('notifications', () {
    testWidgets('registers this phone for notes', (tester) async {
      await openHome(tester);

      expect(push.registrations, 1);
      expect(notes.pushTokens, {'abc123'});
    });

    testWidgets('a note that arrives shows straight away', (tester) async {
      await openHome(tester);
      expect(find.byType(NoteCard), findsNothing);

      notes.note = _bobsNote;
      push.noteArrives();
      await tester.pumpAndSettle();

      expect(find.text('Thinking of you today.'), findsOneWidget);
      expect(widgets.shownNotes.last, _bobsNote);
    });

    testWidgets('signing out stops this phone’s notifications', (tester) async {
      await openHome(tester);

      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Sign out');

      expect(notes.pushTokens, isEmpty);
    });
  });

  group('account', () {
    Future<void> openAccount(WidgetTester tester) async {
      await tester.tap(find.byIcon(CupertinoIcons.person_crop_circle));
      await tester.pumpAndSettle();
    }

    testWidgets('links to the terms and privacy policy', (tester) async {
      await openHome(tester);

      await openAccount(tester);
      await tapAndSettle(tester, 'Terms of Use');
      await openAccount(tester);
      await tapAndSettle(tester, 'Privacy Policy');

      expect(opened, [WithinLinks.terms, WithinLinks.privacy]);
    });

    testWidgets('changes whose teachings to show', (tester) async {
      await openHome(tester);

      await openAccount(tester);
      await tapAndSettle(tester, 'Teachings: Buddhism');
      expect(find.text('Choose your teachings'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Hinduism'), 100);
      await tapAndSettle(tester, 'Hinduism');
      // Nothing is saved until Save.
      expect(switched, isEmpty);
      await tapAndSettle(tester, 'Save');

      expect(switched, [
        [Tradition.buddhism, Tradition.hinduism],
      ]);
      expect(find.text('Choose your teachings'), findsNothing);
    });

    testWidgets('changing teachings can be cancelled', (tester) async {
      await openHome(tester);

      await openAccount(tester);
      await tapAndSettle(tester, 'Teachings: Buddhism');
      await tapAndSettle(tester, 'Cancel');

      expect(switched, isEmpty);
      expect(find.text('Choose your teachings'), findsNothing);
    });

    testWidgets('deletes the account after confirming', (tester) async {
      await openHome(tester, note: _bobsNote);

      await openAccount(tester);
      await tapAndSettle(tester, 'Delete account');
      expect(find.text('Delete your account?'), findsOneWidget);
      await tapAndSettle(tester, 'Delete');

      expect(auth.deleted, isTrue);
      expect(widgets.key, isNull);
    });

    testWidgets('deleting can be cancelled', (tester) async {
      await openHome(tester);

      await openAccount(tester);
      await tapAndSettle(tester, 'Delete account');
      await tapAndSettle(tester, 'Cancel');

      expect(auth.deleted, isFalse);
      expect(widgets.key, 'key-1');
    });

    testWidgets('explains a failed deletion', (tester) async {
      await openHome(tester);
      auth.deleteFailure = const AuthFailure('Something went wrong.');

      await openAccount(tester);
      await tapAndSettle(tester, 'Delete account');
      await tapAndSettle(tester, 'Delete');

      expect(find.text('Couldn’t delete your account'), findsOneWidget);
    });
  });

  group('sending', () {
    // The friend-code box on the Friends screen is still underneath.
    final noteField = find.descendant(
      of: find.byType(ComposeNoteSheet),
      matching: find.byType(CupertinoTextField),
    );

    Future<void> openCompose(WidgetTester tester) async {
      notes = _FakeNotesService();
      await tester.pumpWidget(
        CupertinoApp(
          home: FriendsScreen(
            friendsService: _FakeFriendsService(),
            notesService: notes,
            todaysTeaching: teachings.forDate(DateTime(2025, 1, 2)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Alice');
      await tapAndSettle(tester, 'Send a note');
    }

    testWidgets('sends a note to a friend', (tester) async {
      await openCompose(tester);
      expect(find.text('Note to Alice'), findsOneWidget);

      await tester.enterText(noteField, 'You’ve got this.');
      await tester.pump();
      expect(find.text('16/80'), findsOneWidget);
      await tapAndSettle(tester, 'Send');

      expect(notes.sent.single, ('a', 'You’ve got this.', null));
      expect(find.text('Sent to Alice'), findsOneWidget);
    });

    testWidgets('shares today’s teaching', (tester) async {
      await openCompose(tester);
      final teaching = teachings.forDate(DateTime(2025, 1, 2));

      await tapAndSettle(tester, teaching.shortText);
      await tapAndSettle(tester, 'Send');

      expect(notes.sent.single, ('a', teaching.shortText, teaching.id));
    });

    testWidgets('editing the teaching sends it as my own words', (
      tester,
    ) async {
      await openCompose(tester);
      final teaching = teachings.forDate(DateTime(2025, 1, 2));

      await tapAndSettle(tester, teaching.shortText);
      await tester.enterText(noteField, 'Mine now.');
      await tapAndSettle(tester, 'Send');

      expect(notes.sent.single, ('a', 'Mine now.', null));
    });

    testWidgets('won’t send offensive words', (tester) async {
      await openCompose(tester);

      await tester.enterText(noteField, 'you b1tch');
      await tester.pump();
      await tapAndSettle(tester, 'Send');

      expect(find.text('Can’t send this note'), findsOneWidget);
      expect(notes.sent, isEmpty);
    });

    testWidgets('won’t send more than 80 characters', (tester) async {
      await openCompose(tester);

      await tester.enterText(noteField, 'x' * 81);
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      expect(find.text('81/80'), findsOneWidget);
      expect(notes.sent, isEmpty);
    });

    testWidgets('can be cancelled', (tester) async {
      await openCompose(tester);

      await tester.enterText(noteField, 'Never mind');
      await tapAndSettle(tester, 'Cancel');

      expect(notes.sent, isEmpty);
      expect(find.text('Note to Alice'), findsNothing);
    });
  });

  group('NotesService', () {
    test('checks length and blank notes', () {
      expect(NotesService.problemWith('   '), isNotNull);
      expect(NotesService.problemWith('x' * 80), isNull);
      expect(NotesService.problemWith('x' * 81), isNotNull);
      expect(NotesService.problemWith('  ${'x' * 80}  '), isNull);
    });

    test('filters offensive words, including simple disguises', () {
      for (final text in [
        'fuck off',
        'You are a Bitch',
        'sh1t day',
        'f.u.c.k this',
        'go die',
        'kys',
      ]) {
        expect(NotesService.isOffensive(text), isTrue, reason: text);
      }
    });

    test('leaves ordinary words alone', () {
      for (final text in [
        'Thinking of you today.',
        'Good luck in class!',
        'Greetings from Scunthorpe',
        'Shitake mushrooms for dinner?',
        'Dickens is my favourite',
        'Breathe. 1, 2, 3.',
      ]) {
        expect(NotesService.isOffensive(text), isFalse, reason: text);
      }
    });

    test('maps database errors to friendly text', () {
      String message(String text, [String? code]) => NotesService.messageFor(
        PostgrestException(message: text, code: code),
      );
      expect(message('too_many_notes'), contains('Try again tomorrow'));
      expect(
        message('new row violates row-level security policy', '42501'),
        'You can only send notes to friends.',
      );
    });

    test('notes round-trip through the widget’s JSON', () {
      final copy = Note.fromRow(_bobsNote.toJson().cast<String, dynamic>());
      expect(copy.id, _bobsNote.id);
      expect(copy.from, 'Bob');
      expect(copy.body, _bobsNote.body);
      expect(copy.expiresAt, _bobsNote.expiresAt);
    });
  });
}
