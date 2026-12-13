/// How faithfully [Teaching.text] follows the source passage.
enum ContentType {
  /// Wording taken from a published translation (record it in `attribution`).
  translationExcerpt('translation_excerpt'),

  /// Our own plain-English rendering that preserves the verse's meaning.
  paraphrase('paraphrase'),

  /// A quote the person added themselves (see `MyQuote`).
  personal('personal'),

  /// Someone's own words, quoted from their work (named in `attribution`).
  quotation('quotation');

  const ContentType(this.jsonValue);

  final String jsonValue;

  static ContentType fromJson(String value) => values.firstWhere(
    (type) => type.jsonValue == value,
    orElse: () => throw FormatException('Unknown contentType: $value'),
  );
}

/// A single teaching from any tradition. Tradition-agnostic by design so the
/// Gita, Quran and Bible libraries can reuse it later.
class Teaching {
  const Teaching({
    required this.id,
    required this.tradition,
    required this.scripture,
    required this.reference,
    required this.text,
    required this.shortText,
    required this.contentType,
    required this.language,
    this.attribution,
    this.shortIsSummary = false,
  });

  factory Teaching.fromJson(Map<String, dynamic> json) => Teaching(
    id: json['id'] as String,
    tradition: json['tradition'] as String,
    scripture: json['scripture'] as String,
    reference: json['reference'] as String,
    text: json['text'] as String,
    shortText: json['shortText'] as String,
    contentType: ContentType.fromJson(json['contentType'] as String),
    language: json['language'] as String,
    attribution: json['attribution'] as String?,
    shortIsSummary: json['shortSummary'] as bool? ?? false,
  );

  final String id;
  final String tradition;
  final String scripture;
  final String reference;

  /// Full text shown in the app and medium widget.
  final String text;

  /// Widget-friendly version for the lock screen and small widget: the
  /// passage's own words, or a summary of it if [shortIsSummary].
  final String shortText;

  /// [shortText] is a summary in plain words, not an excerpt, so it's
  /// credited as "After [reference]" rather than as the passage itself.
  final bool shortIsSummary;

  /// What to credit [shortText] to; must match `shortCaption` in
  /// `WithinWidget.swift`.
  String get shortReference => shortIsSummary ? 'After $reference' : reference;

  final ContentType contentType;
  final String language;

  /// Translator or source edition, when [contentType] is a translation excerpt.
  final String? attribution;

  bool get isParaphrase => contentType == ContentType.paraphrase;

  /// The format [Teaching.fromJson] reads (and the widget's `Teaching`).
  Map<String, dynamic> toJson() => {
    'id': id,
    'tradition': tradition,
    'scripture': scripture,
    'reference': reference,
    'text': text,
    'shortText': shortText,
    'contentType': contentType.jsonValue,
    'language': language,
    if (attribution != null) 'attribution': attribution,
    if (shortIsSummary) 'shortSummary': true,
  };
}
