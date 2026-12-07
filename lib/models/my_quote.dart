import 'dart:convert';

import 'teaching.dart';
import 'tradition.dart';

/// A quote someone added themselves. Kept only on their phone, with the
/// widget's data (see `WidgetService.saveQuotes`).
class MyQuote {
  const MyQuote({required this.id, required this.text, this.author});

  /// Short enough to fit the small widget and lock screen.
  static const maxLength = 150;
  static const maxAuthorLength = 40;

  /// A new quote. Ids count up with time, so sorting by id (as the daily
  /// rotation does) keeps the order they were added in.
  factory MyQuote.create(String text, {String? author, DateTime? now}) =>
      MyQuote(
        id: 'mine_${(now ?? DateTime.now()).microsecondsSinceEpoch}',
        text: text.trim(),
        author: _clean(author),
      );

  factory MyQuote.fromJson(Map<String, dynamic> json) => MyQuote(
    id: json['id'] as String,
    text: json['text'] as String,
    author: _clean(json['author'] as String?),
  );

  final String id;
  final String text;

  /// Who said it, if they said; null for none.
  final String? author;

  MyQuote edit(String text, {String? author}) =>
      MyQuote(id: id, text: text.trim(), author: _clean(author));

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    if (author != null) 'author': author,
  };

  /// How it shows in the app and widget. Must match `MyQuotes.teaching` in
  /// `TeachingStore.swift`.
  Teaching toTeaching({bool pinned = false}) => Teaching(
    id: id,
    tradition: Tradition.mine.id,
    scripture: Tradition.mine.name,
    reference: author ?? 'My quote',
    text: text,
    shortText: text,
    contentType: ContentType.personal,
    language: 'en',
    attribution: pinned ? 'Pinned by you' : 'Added by you',
  );

  static String? _clean(String? author) {
    final trimmed = author?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Someone's quotes, and the one they've pinned in place of the daily
/// teaching, if any.
class MyQuotes {
  const MyQuotes({this.quotes = const [], this.pinnedId});

  /// Reads what [encode] saved; empty if nothing usable was.
  factory MyQuotes.decode(String? saved) {
    if (saved == null || saved.isEmpty) return const MyQuotes();
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      final quotes = [
        for (final item in json['quotes'] as List? ?? const [])
          MyQuote.fromJson(item as Map<String, dynamic>),
      ];
      return MyQuotes(quotes: quotes, pinnedId: json['pinned'] as String?);
    } on Object {
      return const MyQuotes();
    }
  }

  /// In the order they were added.
  final List<MyQuote> quotes;
  final String? pinnedId;

  bool get isEmpty => quotes.isEmpty;

  MyQuote? get pinned {
    for (final quote in quotes) {
      if (quote.id == pinnedId) return quote;
    }
    return null;
  }

  /// For the daily rotation, in the order they were added.
  List<Teaching> get teachings => [
    for (final quote in quotes) quote.toTeaching(),
  ];

  MyQuotes add(MyQuote quote) =>
      MyQuotes(quotes: [...quotes, quote], pinnedId: pinnedId);

  MyQuotes replace(MyQuote quote) => MyQuotes(
    quotes: [for (final q in quotes) q.id == quote.id ? quote : q],
    pinnedId: pinnedId,
  );

  /// Removing the pinned quote unpins it too.
  MyQuotes remove(MyQuote quote) => MyQuotes(
    quotes: [
      for (final q in quotes)
        if (q.id != quote.id) q,
    ],
    pinnedId: pinnedId == quote.id ? null : pinnedId,
  );

  MyQuotes pin(MyQuote quote) => MyQuotes(quotes: quotes, pinnedId: quote.id);

  MyQuotes unpin() => MyQuotes(quotes: quotes);

  /// The format `TeachingStore.swift` reads.
  String encode() => jsonEncode({
    'quotes': [for (final quote in quotes) quote.toJson()],
    if (pinned != null) 'pinned': pinnedId,
  });
}
