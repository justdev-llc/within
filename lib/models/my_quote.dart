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

/// Someone's quotes, and what they've pinned in place of the daily teaching,
/// if anything: one of these quotes, or a teaching from the libraries.
class MyQuotes {
  const MyQuotes({this.quotes = const [], this.pinnedId, this.pinnedTeaching});

  /// Reads what [encode] saved; empty if nothing usable was.
  factory MyQuotes.decode(String? saved) {
    if (saved == null || saved.isEmpty) return const MyQuotes();
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      final quotes = [
        for (final item in json['quotes'] as List? ?? const [])
          MyQuote.fromJson(item as Map<String, dynamic>),
      ];
      final teaching = json['pinnedTeaching'] as Map<String, dynamic>?;
      return MyQuotes(
        quotes: quotes,
        pinnedId: json['pinned'] as String?,
        pinnedTeaching: teaching == null ? null : Teaching.fromJson(teaching),
      );
    } on Object {
      return const MyQuotes();
    }
  }

  /// In the order they were added.
  final List<MyQuote> quotes;
  final String? pinnedId;

  /// A teaching from the libraries, pinned from the home screen. A copy is
  /// kept, so the widget can show it without looking it up.
  final Teaching? pinnedTeaching;

  /// No quotes of their own (though a teaching may be pinned).
  bool get isEmpty => quotes.isEmpty;

  /// Nothing to remember: no quotes and nothing pinned.
  bool get isBlank => isEmpty && pinnedTeaching == null;

  MyQuote? get pinned {
    for (final quote in quotes) {
      if (quote.id == pinnedId) return quote;
    }
    return null;
  }

  /// What shows every day instead of the rotation, if anything.
  Teaching? get pinnedForDay =>
      pinned?.toTeaching(pinned: true) ?? pinnedTeaching;

  /// For the daily rotation, in the order they were added.
  List<Teaching> get teachings => [
    for (final quote in quotes) quote.toTeaching(),
  ];

  MyQuotes add(MyQuote quote) => MyQuotes(
    quotes: [...quotes, quote],
    pinnedId: pinnedId,
    pinnedTeaching: pinnedTeaching,
  );

  MyQuotes replace(MyQuote quote) => MyQuotes(
    quotes: [for (final q in quotes) q.id == quote.id ? quote : q],
    pinnedId: pinnedId,
    pinnedTeaching: pinnedTeaching,
  );

  /// Removing the pinned quote unpins it too.
  MyQuotes remove(MyQuote quote) => MyQuotes(
    quotes: [
      for (final q in quotes)
        if (q.id != quote.id) q,
    ],
    pinnedId: pinnedId == quote.id ? null : pinnedId,
    pinnedTeaching: pinnedTeaching,
  );

  /// One thing is pinned at a time, so this replaces any pinned teaching.
  MyQuotes pin(MyQuote quote) => MyQuotes(quotes: quotes, pinnedId: quote.id);

  /// Pins [teaching] from the daily rotation; one of their own quotes is
  /// pinned as such.
  MyQuotes pinTeaching(Teaching teaching) {
    for (final quote in quotes) {
      if (quote.id == teaching.id) return pin(quote);
    }
    return MyQuotes(quotes: quotes, pinnedTeaching: teaching);
  }

  MyQuotes unpin() => MyQuotes(quotes: quotes);

  /// The format `TeachingStore.swift` reads.
  String encode() => jsonEncode({
    'quotes': [for (final quote in quotes) quote.toJson()],
    if (pinned != null) 'pinned': pinnedId,
    if (pinned == null && pinnedTeaching != null)
      'pinnedTeaching': pinnedTeaching!.toJson(),
  });
}
