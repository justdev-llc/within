import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What someone's writing to us about.
enum FeedbackKind {
  /// Ideas, problems, anything.
  feedback('feedback'),

  /// A tradition, book or quotes they'd like added.
  tradition('tradition');

  const FeedbackKind(this.dbValue);

  /// Must match the check on `feedback.kind`.
  final String dbValue;
}

class FeedbackFailure implements Exception {
  const FeedbackFailure(this.message);

  final String message;

  @override
  String toString() => 'FeedbackFailure: $message';
}

/// Sends feedback to the `feedback` table (see
/// `supabase/migrations/20261207000000_feedback.sql`). Only the project
/// owner can read it; it emails them too (see `supabase/FEEDBACK.md`).
class FeedbackService {
  FeedbackService(this._client);

  final SupabaseClient? _client;

  /// Must match the check on `feedback.message`.
  static const maxLength = 2000;

  bool get isAvailable => _client != null;

  Future<void> send(FeedbackKind kind, String message) async {
    final text = message.trim();
    if (text.isEmpty) throw const FeedbackFailure('Write a few words first.');
    if (text.length > maxLength) {
      throw const FeedbackFailure('That’s a bit long. Please shorten it.');
    }
    try {
      await _client!.from('feedback').insert({
        'kind': kind.dbValue,
        'message': text,
      });
    } on PostgrestException catch (error) {
      debugPrint('[Feedback] failed: code ${error.code}');
      throw FeedbackFailure(
        error.message.contains('feedback_limit')
            ? 'You’ve sent a lot today. Please try again tomorrow.'
            : 'Couldn’t send it. Please try again.',
      );
    } on Exception {
      throw const FeedbackFailure(
        'Couldn’t connect. Check your internet connection and try again.',
      );
    }
  }
}
