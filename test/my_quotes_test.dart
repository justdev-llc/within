import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:within/app/within_app.dart';
import 'package:within/models/my_quote.dart';
import 'package:within/models/teaching.dart';
import 'package:within/models/tradition.dart';
import 'package:within/screens/my_quotes_screen.dart';
import 'package:within/services/auth_service.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/teaching_service.dart';
import 'package:within/services/widget_service.dart';

/// Keeps quotes in memory instead of the App Group.
class _FakeWidgetService extends WidgetService {
  final saved = <String, MyQuotes>{};
  List<Tradition>? traditionsSaved;

  @override
  Future<MyQuotes> quotes(String owner) async =>
      saved[owner] ?? const MyQuotes();

  @override
  Future<void> saveQuotes(String owner, MyQuotes quotes) async =>
      saved[owner] = quotes;

  @override
  Future<void> setTraditions(
    List<Tradition> traditions, {
    String? owner,
  }) async => traditionsSaved = traditions;

  @override
  Future<String?> disconnect() async => null;

  @override
  Future<void> refresh() async {}
}

TeachingService _book(Tradition tradition) => TeachingService.fromJsonString(
  File('assets/teachings/${tradition.id}.json').readAsStringSync(),
);

/// As `TeachingService.load`, but reading the files directly.
TeachingService _load(List<Tradition> traditions, MyQuotes quotes) {
  final services = [
    for (final t in Tradition.inOrder(traditions))
      if (t.isBook)
        _book(t)
      else if (!quotes.isEmpty)
        TeachingService(quotes.teachings),
  ];
  return TeachingService.mix(
    services.isEmpty ? [_book(Tradition.buddhism)] : services,
    pinned: quotes.pinnedForDay,
  );
}

final _first = MyQuote.create(
  'Begin anywhere.',
  author: 'John Cage',
  now: DateTime(2026, 1, 1),
);
final _second = MyQuote.create('Keep going.', now: DateTime(2026, 1, 2));

void main() {
  group('MyQuotes', () {
    test('saves and reads back', () {
      final quotes = const MyQuotes().add(_first).add(_second).pin(_second);
      final read = MyQuotes.decode(quotes.encode());

      expect(read.quotes.map((q) => q.text), [
        'Begin anywhere.',
        'Keep going.',
      ]);
      expect(read.quotes.first.author, 'John Cage');
      expect(read.quotes.last.author, isNull);
      expect(read.pinned?.id, _second.id);
    });

    test('reads nothing usable as no quotes', () {
      expect(MyQuotes.decode(null).isEmpty, isTrue);
      expect(MyQuotes.decode('not json').isEmpty, isTrue);
    });

    test('tidies what was typed', () {
      final quote = MyQuote.create('  Be here.  ', author: '   ');
      expect(quote.text, 'Be here.');
      expect(quote.author, isNull);
      expect(quote.edit(' Be. ', author: ' Me ').author, 'Me');
    });

    test('pins a teaching, kept in full for the widget', () {
      final teaching = _book(Tradition.christianity).forDate(DateTime(2026));
      final quotes = const MyQuotes().add(_first).pinTeaching(teaching);
      final read = MyQuotes.decode(quotes.encode());

      expect(read.pinned, isNull);
      expect(read.pinnedTeaching?.id, teaching.id);
      expect(read.pinnedTeaching?.text, teaching.text);
      expect(read.pinnedTeaching?.attribution, teaching.attribution);
      expect(read.pinnedForDay?.reference, teaching.reference);
      expect(read.quotes.single.text, 'Begin anywhere.');
      expect(read.isEmpty, isFalse);
      expect(const MyQuotes().pinTeaching(teaching).isBlank, isFalse);
      expect(const MyQuotes().isBlank, isTrue);
    });

    test('a pinned summary is still credited as one', () {
      const teaching = Teaching(
        id: 'quran_999',
        tradition: 'islam',
        scripture: 'Quran',
        reference: 'Quran 6:96',
        text: 'He is the Cleaver of the Daybreak…',
        shortText: 'He brings the dawn and made the night for rest.',
        contentType: ContentType.translationExcerpt,
        language: 'en',
        attribution: 'Translated by Marmaduke Pickthall',
        shortIsSummary: true,
      );
      final read = MyQuotes.decode(
        const MyQuotes().pinTeaching(teaching).encode(),
      );
      expect(read.pinnedTeaching?.shortIsSummary, isTrue);
      expect(read.pinnedTeaching?.shortReference, 'After Quran 6:96');
    });

        test('one thing is pinned at a time', () {
      final teaching = _book(Tradition.motivation).forDate(DateTime(2026));
      final quotes = const MyQuotes().add(_first).add(_second);

      final pinnedTeaching = quotes.pin(_first).pinTeaching(teaching);
      expect(pinnedTeaching.pinned, isNull);
      expect(pinnedTeaching.pinnedForDay?.id, teaching.id);

      final pinnedQuote = pinnedTeaching.pin(_second);
      expect(pinnedQuote.pinnedForDay?.id, _second.id);
      expect(MyQuotes.decode(pinnedQuote.encode()).pinnedTeaching, isNull);

      // Adding, editing or deleting quotes leaves a pinned teaching be.
      final edited = pinnedTeaching
          .add(MyQuote.create('More.'))
          .replace(_first.edit('Begin.'))
          .remove(_second);
      expect(edited.pinnedTeaching?.id, teaching.id);
      expect(edited.unpin().pinnedForDay, isNull);
    });

    test('pinning one of my quotes from the rotation pins the quote', () {
      final quotes = const MyQuotes().add(_first);
      final pinned = quotes.pinTeaching(_first.toTeaching());
      expect(pinned.pinnedId, _first.id);
      expect(pinned.pinnedTeaching, isNull);
      expect(pinned.pinnedForDay?.attribution, 'Pinned by you');
    });

    test('deleting the pinned quote unpins it', () {
      final quotes = const MyQuotes().add(_first).pin(_first).remove(_first);
      expect(quotes.pinned, isNull);
      expect(quotes.encode(), isNot(contains('pinned')));
    });

    test('ids sort in the order quotes were added', () {
      expect(_first.id.compareTo(_second.id), lessThan(0));
    });

    test('show who said them, or that they are yours', () {
      expect(_first.toTeaching().reference, 'John Cage');
      expect(_second.toTeaching().reference, 'My quote');
      expect(_second.toTeaching(pinned: true).attribution, 'Pinned by you');
    });
  });

  group('teachings', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final quotes = const MyQuotes().add(_first).add(_second);
    DateTime day(int n) => DateTime(2025, 1, 1).add(Duration(days: n));

    test('my quotes take their turn with a tradition', () async {
      final service = await TeachingService.load(
        traditions: [Tradition.mine, Tradition.islam],
        quotes: quotes,
      );
      // Islam comes first, then mine, day by day.
      expect(service.forDate(day(0)).tradition, 'islam');
      expect(service.forDate(day(1)).id, _first.id);
      expect(service.forDate(day(2)).tradition, 'islam');
      expect(service.forDate(day(3)).id, _second.id);
    });

    test('only my quotes, without any yet, shows Buddhism', () async {
      final service = await TeachingService.load(traditions: [Tradition.mine]);
      expect(service.forDate(day(0)).tradition, 'buddhism');
    });

    test('a pinned quote shows every day', () async {
      final service = await TeachingService.load(
        traditions: [Tradition.hinduism],
        quotes: quotes.pin(_first),
      );
      for (final n in [-3, 0, 1, 40]) {
        expect(service.forDate(day(n)).id, _first.id);
      }
      expect(service.forDate().attribution, 'Pinned by you');
    });
  });

  group('screen', () {
    late List<MyQuotes> saves;

    Future<void> open(WidgetTester tester, MyQuotes quotes) async {
      saves = [];
      await tester.pumpWidget(
        MaterialApp(
          home: MyQuotesScreen(
            quotes: quotes,
            onSave: (quotes) async => saves.add(quotes),
          ),
        ),
      );
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    testWidgets('adds a quote', (tester) async {
      await open(tester, const MyQuotes());
      expect(find.text('No quotes yet.'), findsOneWidget);

      await tap(tester, 'Add a quote');
      // Nothing written yet.
      await tap(tester, 'Save');
      expect(find.text('Write a quote.'), findsOneWidget);

      await tester.enterText(
        find.byType(CupertinoTextField).at(0),
        'Breathe in.',
      );
      await tester.enterText(
        find.byType(CupertinoTextField).at(1),
        'Thich Nhat Hanh',
      );
      await tap(tester, 'Save');

      expect(find.text('Breathe in.'), findsOneWidget);
      expect(find.text('Thich Nhat Hanh'), findsOneWidget);
      expect(saves.single.quotes.single.author, 'Thich Nhat Hanh');
    });

    testWidgets('edits a quote', (tester) async {
      await open(tester, const MyQuotes().add(_first));

      await tap(tester, 'Begin anywhere.');
      await tap(tester, 'Edit');
      await tester.enterText(
        find.byType(CupertinoTextField).at(0),
        'Begin now.',
      );
      await tap(tester, 'Save');

      expect(find.text('Begin now.'), findsOneWidget);
      expect(saves.single.quotes.single.id, _first.id);
    });

    testWidgets('pins and unpins', (tester) async {
      await open(tester, const MyQuotes().add(_first));

      await tap(tester, 'Begin anywhere.');
      await tap(tester, 'Pin to show every day');
      expect(find.text('PINNED'), findsOneWidget);
      expect(saves.last.pinnedId, _first.id);

      await tap(tester, 'Begin anywhere.');
      await tap(tester, 'Unpin');
      expect(find.text('PINNED'), findsNothing);
      expect(saves.last.pinnedId, isNull);
    });

    testWidgets('deletes after confirming', (tester) async {
      await open(tester, const MyQuotes().add(_first));

      await tap(tester, 'Begin anywhere.');
      await tap(tester, 'Delete');
      expect(find.text('Delete this quote?'), findsOneWidget);
      await tap(tester, 'Delete');

      expect(find.text('Begin anywhere.'), findsNothing);
      expect(saves.single.isEmpty, isTrue);
    });
  });

  group('app', () {
    final now = DateTime(2026, 12, 6, 9);
    late _FakeWidgetService widgets;

    Future<void> launch(
      WidgetTester tester, {
      required List<Tradition> traditions,
      MyQuotes quotes = const MyQuotes(),
    }) async {
      widgets = _FakeWidgetService()..saved['local'] = quotes;
      await tester.pumpWidget(
        WithinApp(
          teachingService: _load(traditions, quotes),
          traditions: traditions,
          quotes: quotes,
          loadTeachings: (traditions, quotes) async =>
              _load(traditions, quotes),
          widgetService: widgets,
          authService: AuthService(null),
          friendsService: FriendsService(null),
          notesService: NotesService(null),
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows my own quote as the daily teaching', (tester) async {
      await launch(
        tester,
        traditions: [Tradition.mine],
        quotes: const MyQuotes().add(_first),
      );

      expect(find.text('Begin anywhere.'), findsOneWidget);
      expect(find.text('John Cage'), findsOneWidget);
      expect(find.text('Added by you'), findsOneWidget);
    });

    testWidgets('a pinned quote replaces the teaching until unpinned', (
      tester,
    ) async {
      final quotes = const MyQuotes().add(_first).pin(_first);
      await launch(tester, traditions: [Tradition.islam], quotes: quotes);

      expect(find.text('PINNED'), findsOneWidget);
      expect(find.text('Pinned by you'), findsOneWidget);

      await tester.tap(find.text('Unpin'));
      await tester.pumpAndSettle();

      expect(find.text('PINNED'), findsNothing);
      expect(
        find.text(_book(Tradition.islam).forDate(now).text),
        findsOneWidget,
      );
      expect(widgets.saved['local']!.pinnedId, isNull);
    });

    testWidgets('pins the day’s teaching from a tradition until unpinned', (
      tester,
    ) async {
      await launch(tester, traditions: [Tradition.motivation]);
      final today = _book(Tradition.motivation).forDate(now);

      await tester.tap(find.text('Pin to show every day'));
      await tester.pumpAndSettle();

      expect(find.text('PINNED'), findsOneWidget);
      expect(find.text(today.text), findsOneWidget);
      expect(widgets.saved['local']!.pinnedTeaching?.id, today.id);
      // It stays put on other days.
      expect(find.byType(PageView), findsNothing);

      await tester.tap(find.text('Unpin'));
      await tester.pumpAndSettle();
      expect(find.text('PINNED'), findsNothing);
      expect(widgets.saved['local']!.pinnedForDay, isNull);
    });

    testWidgets('pins another day’s teaching', (tester) async {
      // Tall enough that the button sits under a long verse without scrolling.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await launch(tester, traditions: [Tradition.christianity]);
      final yesterday = _book(Tradition.christianity)
          .forDate(now.subtract(const Duration(days: 1)));

      await tester.fling(find.byType(PageView), const Offset(600, 0), 2000);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin to show every day').hitTestable());
      await tester.pumpAndSettle();

      expect(find.text('PINNED'), findsOneWidget);
      expect(widgets.saved['local']!.pinnedTeaching?.id, yesterday.id);
    });
  });
}
