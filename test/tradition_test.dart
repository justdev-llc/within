import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:within/app/within_app.dart';
import 'package:within/models/tradition.dart';
import 'package:within/screens/tradition_screen.dart';
import 'package:within/services/auth_service.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/teaching_service.dart';
import 'package:within/services/widget_service.dart';

/// Remembers the tradition in memory instead of the App Group.
class _FakeWidgetService extends WidgetService {
  Tradition? saved;

  @override
  Future<Tradition?> tradition() async => saved;

  @override
  Future<void> setTradition(Tradition tradition) async => saved = tradition;

  @override
  Future<String?> disconnect() async => null;

  @override
  Future<void> refresh() async {}
}

TeachingService _library(Tradition tradition) => TeachingService.fromJsonString(
  File('assets/teachings/${tradition.id}.json').readAsStringSync(),
);

void main() {
  final now = DateTime(2026, 12, 6, 9);
  late _FakeWidgetService widgets;

  Future<void> launch(WidgetTester tester, {Tradition? tradition}) async {
    widgets = _FakeWidgetService()..saved = tradition;
    await tester.pumpWidget(
      WithinApp(
        teachingService: _library(tradition ?? Tradition.buddhism),
        tradition: tradition,
        loadTeachings: (tradition) async => _library(tradition),
        widgetService: widgets,
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('asks for a tradition on first launch', (tester) async {
    await launch(tester);

    expect(find.text('Choose your teachings'), findsOneWidget);
    for (final tradition in Tradition.values) {
      await tester.scrollUntilVisible(find.text(tradition.source), 100);
      expect(find.text(tradition.name), findsOneWidget);
    }
    // Nothing to cancel back to yet.
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('choosing one shows its teaching and tells the widget', (
    tester,
  ) async {
    await launch(tester);

    await tester.scrollUntilVisible(find.text('Islam'), 100);
    await tester.tap(find.text('Islam'));
    await tester.pumpAndSettle();

    final expected = _library(Tradition.islam).forDate(now);
    expect(find.byType(TraditionScreen), findsNothing);
    expect(find.text(expected.text), findsOneWidget);
    expect(find.text(expected.reference), findsOneWidget);
    expect(find.text('Translated by Marmaduke Pickthall'), findsOneWidget);
    expect(widgets.saved, Tradition.islam);
  });

  testWidgets('skips the question once a tradition is chosen', (tester) async {
    await launch(tester, tradition: Tradition.christianity);

    final expected = _library(Tradition.christianity).forDate(now);
    expect(find.text('Choose your teachings'), findsNothing);
    expect(find.text(expected.text), findsOneWidget);
    expect(find.text('World English Bible'), findsOneWidget);
  });

  test('every tradition loads from the app bundle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final tradition in Tradition.values) {
      final service = await TeachingService.load(tradition: tradition);
      expect(service.teachings.first.tradition, tradition.id);
    }
  });
}
