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
  int onboardedSaves = 0;

  @override
  Future<void> setOnboarded() async => onboardedSaves++;

  @override
  Future<String?> disconnect() async => null;

  @override
  Future<void> refresh() async {}
}

void main() {
  final service = TeachingService.fromJsonString(
    File('assets/teachings/buddhism.json').readAsStringSync(),
  );

  Future<_FakeWidgetService> open(
    WidgetTester tester, {
    required bool showOnboarding,
  }) async {
    // A tall, phone-shaped window (wide enough for the test font, whose
    // letters are all square, to fit the home screen's header).
    tester.view.physicalSize = const Size(1320, 2868);
    tester.view.devicePixelRatio = 1.6;
    addTearDown(tester.view.reset);
    final widgets = _FakeWidgetService();
    await tester.pumpWidget(
      WithinApp(
        teachingService: service,
        widgetService: widgets,
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
        showOnboarding: showOnboarding,
        clock: () => DateTime(2025, 1, 2, 9),
      ),
    );
    return widgets;
  }

  testWidgets('walks through the three welcome screens, then goes on', (
    tester,
  ) async {
    final widgets = await open(tester, showOnboarding: true);

    expect(find.text('Wisdom on your Lock Screen'), findsOneWidget);
    expect(find.text('Add the widget to your phone'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('The books that shaped the world'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Notes from friends'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    expect(widgets.onboardedSaves, 0);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(widgets.onboardedSaves, 1);
    // Without Supabase there's no sign in, so it goes straight home.
    expect(find.text('Add the widget to your phone'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swiping works too, and Skip leaves straight away', (
    tester,
  ) async {
    final widgets = await open(tester, showOnboarding: true);

    await tester.fling(find.byType(PageView), const Offset(-600, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('The books that shaped the world'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(widgets.onboardedSaves, 1);
    expect(find.text('Add the widget to your phone'), findsOneWidget);
  });

  testWidgets('isn’t shown once seen', (tester) async {
    final widgets = await open(tester, showOnboarding: false);
    expect(find.text('Wisdom on your Lock Screen'), findsNothing);
    expect(find.text('Add the widget to your phone'), findsOneWidget);
    expect(widgets.onboardedSaves, 0);
  });

  testWidgets('fits a small phone', (tester) async {
    tester.view.physicalSize = const Size(750, 1334); // iPhone SE
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WithinApp(
        teachingService: service,
        widgetService: _FakeWidgetService(),
        authService: AuthService(null),
        friendsService: FriendsService(null),
        notesService: NotesService(null),
        showOnboarding: true,
      ),
    );
    // Only the welcome screens: home's header is too wide for the test
    // font at this size.
    for (var page = 0; page < 3; page++) {
      expect(tester.takeException(), isNull);
      if (page < 2) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('Get started'), findsOneWidget);
  });
}
