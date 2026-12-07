import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:within/app/within_app.dart';
import 'package:within/services/auth_service.dart';
import 'package:within/services/friends_service.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/teaching_service.dart';
import 'package:within/services/widget_service.dart';

class _FakeWidgetService extends WidgetService {
  @override
  Future<String?> disconnect() async => null;

  int refreshes = 0;

  @override
  Future<void> refresh() async => refreshes++;
}

void main() {
  final service = TeachingService.fromJsonString(
    File('assets/teachings/buddhism.json').readAsStringSync(),
  );

  testWidgets('shows the teaching for the current date and refreshes widgets', (
    tester,
  ) async {
    final widgets = _FakeWidgetService();
    final now = DateTime(2025, 1, 2, 9);

    await tester.pumpWidget(
      WithinApp(
        teachingService: service,
        widgetService: widgets,
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
        clock: () => now,
      ),
    );

    final expected = service.forDate(now);
    expect(find.text(expected.text), findsOneWidget);
    expect(find.text(expected.reference), findsOneWidget);
    expect(find.text('Paraphrase'), findsOneWidget);
    expect(find.text('THURSDAY, 2 JANUARY'), findsOneWidget);
    expect(widgets.refreshes, 1);
  });

  testWidgets('swipes through the days’ teachings', (tester) async {
    final now = DateTime(2025, 1, 2, 9);
    await tester.pumpWidget(
      WithinApp(
        teachingService: service,
        widgetService: _FakeWidgetService(),
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
        clock: () => now,
      ),
    );
    final today = service.forDate(now);
    final yesterday = service.forDate(DateTime(2025, 1, 1));
    final tomorrow = service.forDate(DateTime(2025, 1, 3));

    // Swipe right for yesterday.
    await tester.fling(find.byType(PageView), const Offset(600, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text(yesterday.text), findsOneWidget);
    expect(find.text('WEDNESDAY, 1 JANUARY'), findsOneWidget);
    expect(find.text('Add the widget to your phone'), findsNothing);

    // Back to today.
    await tester.tap(find.text('Back to today'));
    await tester.pumpAndSettle();
    expect(find.text(today.text), findsOneWidget);
    expect(find.text('Add the widget to your phone'), findsOneWidget);

    // Swipe left for tomorrow.
    await tester.fling(find.byType(PageView), const Offset(-600, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text(tomorrow.text), findsOneWidget);
    expect(find.text('FRIDAY, 3 JANUARY'), findsOneWidget);
  });

  testWidgets('opens widget instructions', (tester) async {
    await tester.pumpWidget(
      WithinApp(
        teachingService: service,
        widgetService: _FakeWidgetService(),
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
      ),
    );

    await tester.tap(find.text('Add the widget to your phone'));
    await tester.pumpAndSettle();

    expect(find.text('LOCK SCREEN'), findsOneWidget);
    expect(find.text('HOME SCREEN'), findsOneWidget);
  });
}
