import 'package:flutter_test/flutter_test.dart';
import 'package:within/models/tradition.dart';
import 'package:within/services/teaching_service.dart';

/// Each phone shuffles its teachings with its own seed. The widget does the
/// same in Swift, so these expected values were produced by running
/// `TeachingStore.swift` on the bundled libraries: if either side changes,
/// they'd disagree, and this fails.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final days = [
    DateTime(2026, 12, 6, 12),
    DateTime(2026, 12, 7, 12),
    DateTime(2026, 12, 8, 12),
    DateTime(2024, 12, 30, 12),
    DateTime(2027, 6, 1, 12),
  ];

  Future<List<String>> ids(List<Tradition> traditions, int seed) async {
    final service = await TeachingService.load(
      traditions: traditions,
      seed: seed,
    );
    return [for (final day in days) service.forDate(day).id];
  }

  group('matches the widget', () {
    test('hash and shuffle', () {
      expect(Shuffle.fnv1a('islam'), 3651705145);
      expect(Shuffle.fnv1a('buddhism'), 2900206143);
      expect(Shuffle.shuffle(List.generate(10, (i) => i), 12345), [
        1, 8, 2, 4, 7, 6, 5, 9, 3, 0, //
      ]);
    });

    test('no seed keeps the plain order', () async {
      expect(await ids([Tradition.islam], 0), [
        'quran_340',
        'quran_341',
        'quran_342',
        'quran_364',
        'quran_152',
      ]);
    });

    test('one tradition, shuffled', () async {
      expect(await ids([Tradition.islam], 12345), [
        'quran_322',
        'quran_268',
        'quran_351',
        'quran_029',
        'quran_217',
      ]);
    });

    test('all traditions, shuffled', () async {
      expect(await ids(Tradition.faiths, 4000000000), [
        'buddha_053',
        'bible_318',
        'gita_265',
        'gita_269',
        'bible_037',
      ]);
    });

    test('motivation mixed with a tradition, shuffled', () async {
      expect(await ids([Tradition.motivation, Tradition.christianity], 2468), [
        'bible_044',
        'motivation_153',
        'bible_087',
        'bible_352',
        'motivation_262',
      ]);
    });

    test('two traditions, shuffled', () async {
      expect(await ids([Tradition.hinduism, Tradition.christianity], 777), [
        'gita_205',
        'bible_333',
        'gita_184',
        'gita_209',
        'bible_139',
      ]);
    });
  });

  test('different phones see different teachings today', () async {
    final today = DateTime(2026, 12, 6, 12);
    final seen = {
      for (final seed in [11, 22, 33, 44, 55, 66, 77, 88])
        (await TeachingService.load(
          traditions: [Tradition.christianity],
          seed: seed,
        )).forDate(today).id,
    };
    expect(seen.length, greaterThan(5));
  });

  test('a shuffled year still shows every teaching once', () async {
    final service = await TeachingService.load(
      traditions: [Tradition.islam],
      seed: 987654321,
    );
    final count = service.teachings.length;
    final start = DateTime(2026, 1, 1, 12);
    final seen = {
      for (var i = 0; i < count; i++)
        service.forDate(start.add(Duration(days: i))).id,
    };
    expect(seen.length, count);
  });
}
