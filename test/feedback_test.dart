import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:within/screens/feedback_screen.dart';
import 'package:within/screens/tradition_screen.dart';
import 'package:within/services/feedback_service.dart';

class _FakeFeedbackService extends FeedbackService {
  _FakeFeedbackService({this.failure}) : super(null);

  final FeedbackFailure? failure;
  final sent = <(FeedbackKind, String)>[];

  @override
  bool get isAvailable => true;

  @override
  Future<void> send(FeedbackKind kind, String message) async {
    if (failure != null) throw failure!;
    sent.add((kind, message));
  }
}

void main() {
  late _FakeFeedbackService feedback;

  /// Opens the screen from a button, so closing it can be checked.
  Future<void> open(
    WidgetTester tester, {
    FeedbackFailure? failure,
    FeedbackKind kind = FeedbackKind.feedback,
  }) async {
    feedback = _FakeFeedbackService(failure: failure);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) =>
                    FeedbackScreen(feedbackService: feedback, kind: kind),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('sends feedback and says thanks', (tester) async {
    await open(tester);

    await tester.enterText(find.byType(CupertinoTextField), ' Love it! ');
    await tap(tester, 'Send');

    expect(feedback.sent, [(FeedbackKind.feedback, ' Love it! ')]);
    expect(find.text('Thank you'), findsOneWidget);
    await tap(tester, 'OK');
    expect(find.byType(FeedbackScreen), findsNothing);
  });

  testWidgets('asks for a tradition or quotes', (tester) async {
    await open(tester);

    await tap(tester, 'Request quotes');
    expect(find.textContaining('Tell us the tradition'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), 'Sikhism');
    await tap(tester, 'Send');

    expect(feedback.sent.single.$1, FeedbackKind.tradition);
    expect(find.textContaining('If we add it'), findsOneWidget);
  });

  testWidgets('needs a few words', (tester) async {
    await open(tester);

    await tap(tester, 'Send');

    expect(find.text('Write a few words first.'), findsOneWidget);
    expect(feedback.sent, isEmpty);
  });

  testWidgets('explains a failure and keeps what was written', (tester) async {
    await open(
      tester,
      failure: const FeedbackFailure('Couldn’t send it. Please try again.'),
    );

    await tester.enterText(find.byType(CupertinoTextField), 'Hello');
    await tap(tester, 'Send');

    expect(find.text('Couldn’t send it. Please try again.'), findsOneWidget);
    await tap(tester, 'OK');
    expect(find.byType(FeedbackScreen), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('the teachings picker links to a request', (tester) async {
    feedback = _FakeFeedbackService();
    await tester.pumpWidget(
      MaterialApp(
        home: TraditionScreen(
          onChosen: (_) async {},
          feedbackService: feedback,
        ),
      ),
    );

    const link = 'Don’t see yours? Ask us to add it';
    await tester.scrollUntilVisible(find.text(link), 200);
    await tester.ensureVisible(find.text(link));
    await tester.pumpAndSettle();
    await tap(tester, link);

    expect(find.byType(FeedbackScreen), findsOneWidget);
    expect(find.textContaining('Tell us the tradition'), findsOneWidget);
  });

  testWidgets('no link without a way to send it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: TraditionScreen(onChosen: (_) async {})),
    );
    await tester.scrollUntilVisible(find.text('My quotes'), 200);

    expect(find.textContaining('Don’t see yours?'), findsNothing);
  });
}
