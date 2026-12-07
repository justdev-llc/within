import 'package:flutter_test/flutter_test.dart';
import 'package:within/models/teaching.dart';
import 'package:within/services/teaching_service.dart';

Teaching _teaching(String id) => Teaching(
  id: id,
  tradition: 'buddhism',
  scripture: 'Test',
  reference: 'Test $id',
  text: 'Text $id',
  shortText: 'Short $id',
  contentType: ContentType.paraphrase,
  language: 'en',
);

void main() {
  group('dayNumber', () {
    test('epoch is day 0', () {
      expect(TeachingService.dayNumber(DateTime(2025, 1, 1)), 0);
    });

    // Anchor values shared with the Swift tests so both platforms agree.
    test('known anchors', () {
      expect(TeachingService.dayNumber(DateTime(2025, 12, 31)), 364);
      expect(TeachingService.dayNumber(DateTime(2026, 1, 1)), 365);
      expect(TeachingService.dayNumber(DateTime(2026, 10, 26)), 663);
      expect(TeachingService.dayNumber(DateTime(2028, 2, 29)), 1154);
      expect(TeachingService.dayNumber(DateTime(2024, 12, 31)), -1);
    });

    test('time of day does not matter', () {
      expect(
        TeachingService.dayNumber(DateTime(2026, 3, 8, 0, 0)),
        TeachingService.dayNumber(DateTime(2026, 3, 8, 23, 59, 59)),
      );
    });

    // Walks every local day for four years, crossing every DST transition and
    // a leap day in whatever time zone the tests run in.
    test('advances by exactly one per local calendar day', () {
      var previous = TeachingService.dayNumber(DateTime(2025, 1, 1));
      for (var i = 1; i < 365 * 4; i++) {
        final day = DateTime(2025, 1, 1 + i, 12);
        final current = TeachingService.dayNumber(day);
        expect(current, previous + 1, reason: 'at $day');
        previous = current;
      }
    });
  });

  group('forDate', () {
    final service = TeachingService([
      _teaching('buddha_003'),
      _teaching('buddha_001'),
      _teaching('buddha_002'),
    ]);

    test('sorts by id regardless of file order', () {
      expect(service.teachings.map((t) => t.id), [
        'buddha_001',
        'buddha_002',
        'buddha_003',
      ]);
    });

    test('rotates daily and wraps around', () {
      expect(service.forDate(DateTime(2025, 1, 1)).id, 'buddha_001');
      expect(service.forDate(DateTime(2025, 1, 2)).id, 'buddha_002');
      expect(service.forDate(DateTime(2025, 1, 3)).id, 'buddha_003');
      expect(service.forDate(DateTime(2025, 1, 4)).id, 'buddha_001');
    });

    test('is stable across repeated calls on the same day', () {
      final morning = service.forDate(DateTime(2026, 6, 1, 6));
      final night = service.forDate(DateTime(2026, 6, 1, 23));
      expect(night.id, morning.id);
    });

    test('dates before the epoch still map to a valid teaching', () {
      expect(service.forDate(DateTime(2024, 12, 31)).id, 'buddha_003');
    });

    test('rejects an empty library', () {
      expect(() => TeachingService([]), throwsStateError);
    });
  });

  group('mix', () {
    // Two libraries of 2 and 3, taking turns: day n uses library n mod 2,
    // at index floor(n / 2) within it.
    final mixed = TeachingService.mix([
      TeachingService([_teaching('a2'), _teaching('a1')]),
      TeachingService([_teaching('b1'), _teaching('b2'), _teaching('b3')]),
    ]);

    String on(int day) =>
        mixed.forDate(DateTime(2025, 1, 1).add(Duration(days: day))).id;

    test('takes turns day by day', () {
      expect(
        [for (var day = 0; day < 8; day++) on(day)],
        [
          'a1', 'b1', 'a2', 'b2', 'a1', 'b3', 'a2', 'b1', //
        ],
      );
    });

    test('before the epoch still takes turns', () {
      // Day -1 is library 1 in round -1; day -2 is library 0 in round -1.
      expect(on(-1), 'b3');
      expect(on(-2), 'a2');
      expect(on(-3), 'b2');
    });

    test('every teaching comes round', () {
      final seen = {for (var day = 0; day < 12; day++) on(day)};
      expect(seen, {'a1', 'a2', 'b1', 'b2', 'b3'});
    });

    test('one library behaves as before', () {
      final single = TeachingService.mix([
        TeachingService([_teaching('x'), _teaching('y'), _teaching('z')]),
      ]);
      expect(single.forDate(DateTime(2025, 1, 2)).id, 'y');
      expect(single.forDate(DateTime(2024, 12, 31)).id, 'z');
    });
  });
}
