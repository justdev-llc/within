/// A tradition whose teachings Within can show. Each book has its own
/// library in `assets/teachings/<id>.json`, which the widget extension
/// bundles too; [mine] is the person's own quotes instead.
enum Tradition {
  buddhism(
    id: 'buddhism',
    name: 'Buddhism',
    source: 'The Dhammapada',
    example: 'Hatred is never ended by hatred. By non-hatred alone it ends.',
  ),
  christianity(
    id: 'christianity',
    name: 'Christianity',
    source: 'The Bible',
    example: 'The LORD is my shepherd; I shall lack nothing.',
  ),
  hinduism(
    id: 'hinduism',
    name: 'Hinduism',
    source: 'The Bhagavad Gita',
    example: 'Thy business is with the action only, never with its fruits.',
  ),
  islam(
    id: 'islam',
    name: 'Islam',
    source: 'The Quran',
    example: 'Verily in the remembrance of Allah do hearts find rest!',
  ),

  /// Not a faith: classic, public-domain motivation and practical wisdom.
  motivation(
    id: 'motivation',
    name: 'Motivation',
    source: 'Great thinkers, from Marcus Aurelius to Helen Keller',
    example: 'Nothing great was ever achieved without enthusiasm.',
  ),

  /// The person's own quotes (see `MyQuotes`), taking their turn like a
  /// tradition. Last, so adding it doesn't reorder the others.
  mine(id: 'mine', name: 'My quotes', source: 'Your own words', example: '');

  const Tradition({
    required this.id,
    required this.name,
    required this.source,
    required this.example,
  });

  /// Names the JSON file, and what's saved for the widget.
  final String id;
  final String name;
  final String source;

  /// A taste of its teachings, shown when choosing.
  final String example;

  /// The faiths: what "All traditions" means.
  static const faiths = [buddhism, christianity, hinduism, islam];

  /// Everything with a bundled library in `assets/teachings/`.
  static const books = [...faiths, motivation];

  bool get isBook => this != mine;

  static Tradition? fromId(String? id) {
    for (final tradition in values) {
      if (tradition.id == id) return tradition;
    }
    return null;
  }

  /// Reads a saved choice, e.g. "buddhism,islam" (or just "islam", as saved
  /// before several could be chosen). Null if nothing usable is saved.
  static List<Tradition>? parseList(String? saved) {
    final chosen = {
      for (final id in (saved ?? '').split(',')) ?fromId(id.trim()),
    };
    return chosen.isEmpty ? null : inOrder(chosen);
  }

  /// [traditions] in a fixed order (this enum's), without repeats, so the
  /// app and widget mix them identically.
  static List<Tradition> inOrder(Iterable<Tradition> traditions) {
    final chosen = traditions.toSet();
    return [
      for (final tradition in values)
        if (chosen.contains(tradition)) tradition,
    ];
  }

  /// How a choice is saved for the widget.
  static String saveList(Iterable<Tradition> traditions) =>
      inOrder(traditions).map((t) => t.id).join(',');

  /// "Buddhism", "Buddhism and Islam", "All traditions", or e.g.
  /// "All traditions, Motivation and My quotes".
  static String describe(Iterable<Tradition> traditions) {
    final chosen = inOrder(traditions);
    final allFaiths = faiths.every(chosen.contains);
    final names = [
      if (allFaiths) 'All traditions',
      for (final t in chosen)
        if (!allFaiths || !faiths.contains(t)) t.name,
    ];
    if (names.length <= 1) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  }
}
