/// A tradition whose teachings Within can show. Each has its own library in
/// `assets/teachings/<id>.json`, which the widget extension bundles too.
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
  );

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

  /// "Buddhism", "Buddhism and Islam", or "All traditions".
  static String describe(Iterable<Tradition> traditions) {
    final chosen = inOrder(traditions);
    if (chosen.length == values.length) return 'All traditions';
    final names = chosen.map((t) => t.name).toList();
    if (names.length <= 1) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  }
}
