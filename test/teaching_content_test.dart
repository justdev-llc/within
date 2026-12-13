import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:within/models/teaching.dart';
import 'package:within/models/tradition.dart';
import 'package:within/services/notes_service.dart';
import 'package:within/services/teaching_service.dart';

/// Guards the bundled libraries: every entry must be well-formed and fit
/// widgets.
void main() {
  // Roughly three lines in the lock screen's accessoryRectangular widget.
  const maxShortTextLength = 80;

  // Summaries leave room for their "After <reference>" caption.
  const maxSummaryLength = 60;

  const idPrefixes = {
    Tradition.buddhism: 'buddha',
    Tradition.christianity: 'bible',
    Tradition.hinduism: 'gita',
    Tradition.islam: 'quran',
    Tradition.motivation: 'motivation',
  };

  for (final tradition in Tradition.books) {
    group(tradition.name, () {
      final service = TeachingService.fromJsonString(
        File('assets/teachings/${tradition.id}.json').readAsStringSync(),
      );

      // Most of a year before any repeat (the Gita has fewer verses that
      // stand alone, so it stops short).
      test('has most of a year of teachings', () {
        expect(service.teachings.length, greaterThanOrEqualTo(250));
      });

      test('ids are unique and zero-padded so sorting is stable', () {
        final ids = service.teachings.map((t) => t.id).toList();
        expect(ids.toSet().length, ids.length);
        for (final id in ids) {
          expect(id, matches(RegExp('^${idPrefixes[tradition]}_\\d{3}\$')));
        }
      });

      test('its example is one of its teachings', () {
        expect(
          service.teachings.map((t) => t.shortText),
          contains(tradition.example),
        );
      });

      for (final teaching in service.teachings) {
        test('${teaching.id} is well-formed', () {
          expect(teaching.tradition, tradition.id);
          expect(teaching.reference, isNotEmpty);
          expect(teaching.text, isNotEmpty);
          expect(teaching.text.length, lessThanOrEqualTo(280));
          expect(
            teaching.shortText.length,
            lessThanOrEqualTo(maxShortTextLength),
            reason: '"${teaching.shortText}"',
          );
          if (teaching.shortIsSummary) {
            // Short enough that its "After …" caption always fits beside it
            // on the lock screen, and plainly worded, not a cut excerpt.
            expect(
              teaching.shortText.length,
              lessThanOrEqualTo(maxSummaryLength),
              reason: '"${teaching.shortText}"',
            );
            expect(teaching.shortText, isNot(contains('…')));
            expect(teaching.shortText, isNot(contains('"')));
            expect(teaching.shortReference, 'After ${teaching.reference}');
          }
          // Today's teaching can be sent to a friend as a note.
          expect(
            NotesService.problemWith(teaching.shortText),
            isNull,
            reason: '"${teaching.shortText}"',
          );
          if (teaching.contentType == ContentType.translationExcerpt) {
            expect(
              teaching.attribution,
              isNotNull,
              reason: 'translation excerpts must name their translation',
            );
          }
        });
      }
    });
  }
}
