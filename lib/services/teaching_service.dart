import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/my_quote.dart';
import '../models/teaching.dart';
import '../models/tradition.dart';

/// Loads the chosen traditions' teachings and picks the one for each day.
///
/// The selection rule must stay identical to `TeachingStore.swift` in the
/// widget extension, otherwise the app and widgets will disagree. With k
/// traditions chosen, each sorted by id, in `Tradition` order:
///
///   dayNumber = whole days from 2025-01-01 to the local calendar date
///   library   = libraries[dayNumber mod k]          (they take turns daily)
///   index     = floor(dayNumber / k) mod library.length
///
/// With one tradition that's simply dayNumber mod teachings.length. "My
/// quotes" counts as a tradition (if there are any), and a pinned quote
/// replaces the rotation altogether.
///
/// So that different people see different teachings each day, each phone
/// has its own random [seed] (see `WidgetService.shuffleSeed`). It shuffles
/// each library (see [Shuffle]) and shifts the day:
///
///   dayNumber += seed mod 1000
///
/// Seed 0 leaves libraries sorted and days unshifted.
class TeachingService {
  TeachingService(List<Teaching> teachings, {Teaching? pinned, int seed = 0})
    : this._([teachings], pinned: pinned, seed: seed);

  /// Takes turns between [services]' teachings, one each day.
  TeachingService.mix(List<TeachingService> services, {Teaching? pinned})
    : this._([
        for (final service in services) ...service._libraries,
      ], pinned: pinned);

  TeachingService._(
    List<List<Teaching>> libraries, {
    this.pinned,
    this.seed = 0,
  }) : _libraries = List.unmodifiable([
         for (final library in libraries)
           List<Teaching>.unmodifiable(
             Shuffle.library(
               [...library]..sort((a, b) => a.id.compareTo(b.id)),
               seed,
             ),
           ),
       ]) {
    if (_libraries.isEmpty || _libraries.any((l) => l.isEmpty)) {
      throw StateError('Teaching library is empty');
    }
    teachings = List.unmodifiable(_libraries.expand((l) => l));
  }

  static final DateTime epoch = DateTime.utc(2025, 1, 1);

  final List<List<Teaching>> _libraries;

  /// Shown every day instead of the rotation, until unpinned.
  final Teaching? pinned;

  /// This phone's shuffle; 0 for none.
  final int seed;

  /// Every teaching, each tradition's sorted by id.
  late final List<Teaching> teachings;

  /// [traditions]' teachings, taking turns, with [quotes] as "My quotes".
  /// "My quotes" without any quotes yet is skipped, and if that leaves
  /// nothing, Buddhism's are shown. `TeachingStore.swift` does the same.
  static Future<TeachingService> load({
    List<Tradition> traditions = const [Tradition.buddhism],
    MyQuotes quotes = const MyQuotes(),
    int seed = 0,
    AssetBundle? bundle,
  }) async {
    Future<List<Teaching>> book(Tradition tradition) async =>
        TeachingService.fromJsonString(
          await (bundle ?? rootBundle).loadString(
            'assets/teachings/${tradition.id}.json',
          ),
        )._libraries.single;

    final libraries = [
      for (final tradition in Tradition.inOrder(traditions))
        if (tradition.isBook)
          await book(tradition)
        else if (!quotes.isEmpty)
          quotes.teachings,
    ];
    if (libraries.isEmpty) libraries.add(await book(Tradition.buddhism));
    return TeachingService._(
      libraries,
      pinned: quotes.pinned?.toTeaching(pinned: true),
      seed: seed,
    );
  }

  factory TeachingService.fromJsonString(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final items = (json['teachings'] as List)
        .map((item) => Teaching.fromJson(item as Map<String, dynamic>))
        .toList();
    return TeachingService(items);
  }

  /// Whole calendar days between [epoch] and [date]'s local Y/M/D.
  ///
  /// Only the date components are used, re-anchored in UTC, so DST transitions
  /// (23- or 25-hour days) and time zones can't shift the result.
  static int dayNumber(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).difference(epoch).inDays;

  /// The teaching for [date]'s local calendar day (defaults to today).
  Teaching forDate([DateTime? date]) {
    if (pinned case final pinned?) return pinned;
    final local = (date ?? DateTime.now()).toLocal();
    final day = dayNumber(local) + seed % 1000;
    final count = _libraries.length;
    // Dart's % is Euclidean, and subtracting it first makes ~/ round down,
    // so dates before the epoch still map to valid indexes.
    final library = _libraries[day % count];
    final round = (day - day % count) ~/ count;
    return library[round % library.length];
  }
}

/// Shuffles a library the same way on every launch for a given seed, and the
/// same way as `Shuffle` in `TeachingStore.swift`: 32-bit arithmetic only,
/// so both platforms get identical results.
abstract final class Shuffle {
  static const _mask = 0xFFFFFFFF;

  /// [library] (one tradition's, sorted by id) in this phone's order. Each
  /// tradition gets its own order, mixed from [seed] and its name.
  static List<T> library<T extends Teaching>(List<T> library, int seed) {
    if (seed == 0 || library.length < 2) return library;
    return shuffle(library, (seed ^ fnv1a(library.first.tradition)) & _mask);
  }

  /// FNV-1a, 32-bit, over [text]'s UTF-8 bytes.
  static int fnv1a(String text) {
    var hash = 0x811C9DC5;
    for (final byte in utf8.encode(text)) {
      hash = ((hash ^ byte) * 0x01000193) & _mask;
    }
    return hash;
  }

  /// Fisher–Yates, drawing from xorshift32 seeded with [seed].
  static List<T> shuffle<T>(List<T> items, int seed) {
    var state = seed & _mask;
    if (state == 0) state = 0x9E3779B9;
    int next() {
      state ^= (state << 13) & _mask;
      state ^= state >> 17;
      state ^= (state << 5) & _mask;
      return state;
    }

    final out = [...items];
    for (var i = out.length - 1; i > 0; i--) {
      final j = next() % (i + 1);
      final swap = out[i];
      out[i] = out[j];
      out[j] = swap;
    }
    return out;
  }
}
