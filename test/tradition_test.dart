import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:within/app/within_app.dart';
import 'package:within/models/my_quote.dart';
import 'package:within/models/tradition.dart';
import 'package:within/screens/tradition_screen.dart';
import 'package:within/services/auth_service.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/teaching_service.dart';
import 'package:within/services/widget_service.dart';

/// Remembers the traditions in memory instead of the App Group.
class _FakeWidgetService extends WidgetService {
  @override
  Future<MyQuotes> quotes(String owner) async => const MyQuotes();

  @override
  Future<void> saveQuotes(String owner, MyQuotes quotes) async {}

  @override
  Future<void> forgetAccount(String owner) async {}

  List<Tradition>? saved;

  @override
  Future<List<Tradition>?> traditions() async => saved;

  @override
  Future<void> setTraditions(
    List<Tradition> traditions, {
    String? owner,
  }) async => saved = traditions;

  @override
  Future<String?> disconnect() async => null;

  @override
  Future<void> refresh() async {}
}

TeachingService _library(Tradition tradition) => TeachingService.fromJsonString(
  File('assets/teachings/${tradition.id}.json').readAsStringSync(),
);

TeachingService _mix(List<Tradition> traditions) =>
    TeachingService.mix([for (final t in traditions) _library(t)]);

/// As `TeachingService.load`, but reading the files directly.
TeachingService _load(List<Tradition> traditions, MyQuotes quotes) =>
    TeachingService.mix([
      for (final t in Tradition.inOrder(traditions))
        if (t.isBook)
          _library(t)
        else if (!quotes.isEmpty)
          TeachingService(quotes.teachings),
    ], pinned: quotes.pinned?.toTeaching(pinned: true));

void main() {
  final now = DateTime(2026, 12, 6, 9);
  late _FakeWidgetService widgets;

  Future<void> launch(
    WidgetTester tester, {
    List<Tradition>? traditions,
  }) async {
    widgets = _FakeWidgetService()..saved = traditions;
    await tester.pumpWidget(
      WithinApp(
        teachingService: _mix(traditions ?? const [Tradition.buddhism]),
        traditions: traditions,
        loadTeachings: (traditions, quotes) async => _load(traditions, quotes),
        widgetService: widgets,
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls whichever way [text] is, then taps it.
  Future<void> tap(WidgetTester tester, String text) async {
    final option = find.text(text);
    if (option.evaluate().isEmpty) {
      // Back to the top, then down until it's there.
      await tester.fling(find.byType(ListView), const Offset(0, 3000), 3000);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(option, 100);
    } else {
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('asks for traditions on first launch', (tester) async {
    await launch(tester);

    expect(find.text('Choose your teachings'), findsOneWidget);
    expect(find.text('All traditions'), findsOneWidget);
    for (final tradition in Tradition.books) {
      await tester.scrollUntilVisible(find.text(tradition.source), 100);
      expect(find.text(tradition.name), findsOneWidget);
    }
    // Nothing to cancel back to yet, and nothing chosen.
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('Choose at least one'), findsOneWidget);
  });

  testWidgets('needs at least one before continuing', (tester) async {
    await launch(tester);

    await tester.tap(find.text('Choose at least one'));
    await tester.pumpAndSettle();
    expect(find.byType(TraditionScreen), findsOneWidget);
    expect(widgets.saved, isNull);

    // Ticking and unticking leaves nothing chosen again.
    await tap(tester, 'Islam');
    await tap(tester, 'Islam');
    expect(find.text('Choose at least one'), findsOneWidget);
  });

  testWidgets('choosing one shows its teaching and tells the widget', (
    tester,
  ) async {
    await launch(tester);

    await tap(tester, 'Islam');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final expected = _library(Tradition.islam).forDate(now);
    expect(find.byType(TraditionScreen), findsNothing);
    expect(find.text(expected.text), findsOneWidget);
    expect(find.text(expected.reference), findsOneWidget);
    expect(find.text('Translated by Marmaduke Pickthall'), findsOneWidget);
    expect(widgets.saved, [Tradition.islam]);
  });

  testWidgets('choosing several takes turns between them', (tester) async {
    await launch(tester);

    await tap(tester, 'Islam');
    await tap(tester, 'Buddhism');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Saved in a fixed order, whatever order they were ticked in.
    expect(widgets.saved, [Tradition.buddhism, Tradition.islam]);
    final expected = _mix([Tradition.buddhism, Tradition.islam]).forDate(now);
    expect(find.text(expected.text), findsOneWidget);
  });

  testWidgets('all traditions ticks every one', (tester) async {
    await launch(tester);

    await tap(tester, 'All traditions');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(widgets.saved, Tradition.faiths);
    expect(find.text(_mix(Tradition.faiths).forDate(now).text), findsOneWidget);
  });

  testWidgets('motivation can be chosen alongside a faith', (tester) async {
    await launch(tester);

    await tap(tester, 'Hinduism');
    await tap(tester, 'Motivation');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(widgets.saved, [Tradition.hinduism, Tradition.motivation]);
    final expected = _mix([Tradition.hinduism, Tradition.motivation])
        .forDate(now);
    expect(find.text(expected.text), findsOneWidget);
  });

  testWidgets('all traditions leaves motivation as it was', (tester) async {
    await launch(tester);

    await tap(tester, 'All traditions');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(widgets.saved, isNot(contains(Tradition.motivation)));
  });

  testWidgets('all traditions unticks every one when all are ticked', (
    tester,
  ) async {
    await launch(tester);

    await tap(tester, 'All traditions');
    await tap(tester, 'All traditions');

    expect(find.text('Choose at least one'), findsOneWidget);
  });

  testWidgets('skips the question once traditions are chosen', (tester) async {
    await launch(tester, traditions: [Tradition.christianity]);

    final expected = _library(Tradition.christianity).forDate(now);
    expect(find.text('Choose your teachings'), findsNothing);
    expect(find.text(expected.text), findsOneWidget);
    expect(find.text('World English Bible'), findsOneWidget);
  });

  test('every tradition loads from the app bundle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final tradition in Tradition.books) {
      final service = await TeachingService.load(traditions: [tradition]);
      expect(service.teachings.first.tradition, tradition.id);
    }
    final all = await TeachingService.load(traditions: Tradition.books);
    expect(
      all.teachings.map((t) => t.tradition).toSet(),
      Tradition.books.map((t) => t.id).toSet(),
    );
  });

  group('saved lists', () {
    test('read old single choices and new lists', () {
      expect(Tradition.parseList('islam'), [Tradition.islam]);
      expect(Tradition.parseList('islam, buddhism,nope'), [
        Tradition.buddhism,
        Tradition.islam,
      ]);
      expect(Tradition.parseList(null), isNull);
      expect(Tradition.parseList('nope'), isNull);
    });

    test('round-trip in a fixed order', () {
      final saved = Tradition.saveList([Tradition.islam, Tradition.hinduism]);
      expect(saved, 'hinduism,islam');
      expect(Tradition.parseList(saved), [Tradition.hinduism, Tradition.islam]);
    });

    test('describe the choice', () {
      expect(Tradition.describe([Tradition.islam]), 'Islam');
      expect(
        Tradition.describe([Tradition.islam, Tradition.buddhism]),
        'Buddhism and Islam',
      );
      expect(
        Tradition.describe([
          Tradition.buddhism,
          Tradition.christianity,
          Tradition.islam,
        ]),
        'Buddhism, Christianity and Islam',
      );
      expect(Tradition.describe(Tradition.faiths), 'All traditions');
      expect(
        Tradition.describe([...Tradition.faiths, Tradition.motivation]),
        'All traditions and Motivation',
      );
      expect(
        Tradition.describe(Tradition.values),
        'All traditions, Motivation and My quotes',
      );
      expect(
        Tradition.describe([Tradition.mine, Tradition.islam]),
        'Islam and My quotes',
      );
    });
  });
}
