import 'dart:convert';

import 'package:flutter/services.dart';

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
/// With one tradition that's simply dayNumber mod teachings.length.
class TeachingService {
  TeachingService(List<Teaching> teachings) : this._([teachings]);

  /// Takes turns between [services]' teachings, one each day.
  TeachingService.mix(List<TeachingService> services)
    : this._([for (final service in services) ...service._libraries]);

  TeachingService._(List<List<Teaching>> libraries)
    : _libraries = List.unmodifiable([
        for (final library in libraries)
          List<Teaching>.unmodifiable(
            [...library]..sort((a, b) => a.id.compareTo(b.id)),
          ),
      ]) {
    if (_libraries.isEmpty || _libraries.any((l) => l.isEmpty)) {
      throw StateError('Teaching library is empty');
    }
    teachings = List.unmodifiable(_libraries.expand((l) => l));
  }

  static final DateTime epoch = DateTime.utc(2025, 1, 1);

  final List<List<Teaching>> _libraries;

  /// Every teaching, each tradition's sorted by id.
  late final List<Teaching> teachings;

  static Future<TeachingService> load({
    List<Tradition> traditions = const [Tradition.buddhism],
    AssetBundle? bundle,
  }) async {
    final chosen = Tradition.inOrder(traditions);
    return TeachingService.mix([
      for (final tradition in chosen.isEmpty ? [Tradition.buddhism] : chosen)
        TeachingService.fromJsonString(
          await (bundle ?? rootBundle).loadString(
            'assets/teachings/${tradition.id}.json',
          ),
        ),
    ]);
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
    final local = (date ?? DateTime.now()).toLocal();
    final day = dayNumber(local);
    final count = _libraries.length;
    // Dart's % is Euclidean, and subtracting it first makes ~/ round down,
    // so dates before the epoch still map to valid indexes.
    final library = _libraries[day % count];
    final round = (day - day % count) ~/ count;
    return library[round % library.length];
  }
}
