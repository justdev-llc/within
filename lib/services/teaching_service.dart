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
class TeachingService {
  TeachingService(List<Teaching> teachings, {Teaching? pinned})
    : this._([teachings], pinned: pinned);

  /// Takes turns between [services]' teachings, one each day.
  TeachingService.mix(List<TeachingService> services, {Teaching? pinned})
    : this._([
        for (final service in services) ...service._libraries,
      ], pinned: pinned);

  TeachingService._(List<List<Teaching>> libraries, {this.pinned})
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

  /// Shown every day instead of the rotation, until unpinned.
  final Teaching? pinned;

  /// Every teaching, each tradition's sorted by id.
  late final List<Teaching> teachings;

  /// [traditions]' teachings, taking turns, with [quotes] as "My quotes".
  /// "My quotes" without any quotes yet is skipped, and if that leaves
  /// nothing, Buddhism's are shown. `TeachingStore.swift` does the same.
  static Future<TeachingService> load({
    List<Tradition> traditions = const [Tradition.buddhism],
    MyQuotes quotes = const MyQuotes(),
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
    final day = dayNumber(local);
    final count = _libraries.length;
    // Dart's % is Euclidean, and subtracting it first makes ~/ round down,
    // so dates before the epoch still map to valid indexes.
    final library = _libraries[day % count];
    final round = (day - day % count) ~/ count;
    return library[round % library.length];
  }
}
