import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../models/my_quote.dart';
import '../models/tradition.dart';
import 'notes_service.dart';

/// Talks to the native home/lock screen widgets.
///
/// The iOS widget computes each day's teaching itself from its own copy of the
/// JSON. Notes from friends it fetches itself too (see `NoteFetcher.swift`),
/// using the connection details saved here, so they reach the widget without
/// the app running. The app also hands over the note it last saw, which the
/// widget shows if it can't reach Supabase.
class WidgetService {
  WidgetService({this.supabaseUrl = '', this.supabaseKey = ''});

  /// What the widget uses to call `widget_note`. The publishable key is
  /// already public (it ships in the app); the widget key is the secret.
  final String supabaseUrl;
  final String supabaseKey;

  /// Must match the App Group in both targets' `.entitlements` files.
  static const appGroupId = 'group.com.justdev.within';

  /// Must match `WithinWidget.kind` in `WithinWidget.swift`.
  static const iOSWidgetKind = 'WithinWidget';

  // App Group keys; must match `NoteFetcher.swift`.
  static const _urlKey = 'supabaseUrl';
  static const _apiKey = 'supabaseKey';
  static const _widgetKey = 'widgetKey';
  static const _userKey = 'widgetUserId';
  static const _noteKey = 'note';

  /// Must match `TeachingTimelineProvider.swift`.
  static const _traditionKey = 'tradition';

  /// The signed-in person's quotes, which the widget reads; must match
  /// `TeachingTimelineProvider.swift`. Each person's are also kept under
  /// `myQuotes:<owner>`, so signing out hides them without losing them.
  static const _quotesKey = 'myQuotes';
  static String _quotesKeyFor(String owner) => '$_quotesKey:$owner';

  Future<void> initialize() async {
    try {
      await HomeWidget.setAppGroupId(appGroupId);
    } on Exception {
      // Widgets are a bonus; the app must work even if the plugin is unavailable.
    }
  }

  Future<void> refresh() async {
    try {
      await HomeWidget.updateWidget(iOSName: iOSWidgetKind);
    } on Exception {
      // Best effort: WidgetKit will still roll over on its own timeline.
    }
  }

  /// The traditions chosen on this phone, or null if none have been yet.
  /// They're kept with the widget's data so the app and widget always agree.
  Future<List<Tradition>?> traditions() async {
    try {
      return Tradition.parseList(
        await HomeWidget.getWidgetData<String>(_traditionKey),
      );
    } on Exception {
      return null;
    }
  }

  /// Switches the app and widget to [traditions]' teachings.
  Future<void> setTraditions(List<Tradition> traditions) =>
      _save({_traditionKey: Tradition.saveList(traditions)});

  /// Forgets the choice when someone signs out, so whoever signs in next is
  /// asked, and takes their quotes off the widget. The widget goes back to
  /// Buddhism's teachings meanwhile.
  Future<void> forgetTraditions() =>
      _save({_traditionKey: null, _quotesKey: null});

  /// [owner]'s quotes: an account id, or 'local' without accounts.
  Future<MyQuotes> quotes(String owner) async {
    try {
      return MyQuotes.decode(
        await HomeWidget.getWidgetData<String>(_quotesKeyFor(owner)),
      );
    } on Exception {
      return const MyQuotes();
    }
  }

  /// Keeps [quotes] for [owner] and shows them on the widget.
  Future<void> saveQuotes(String owner, MyQuotes quotes) {
    final saved = quotes.encode();
    return _save({_quotesKeyFor(owner): saved, _quotesKey: saved});
  }

  /// Deletes [owner]'s quotes for good, as when they delete their account.
  Future<void> deleteQuotes(String owner) =>
      _save({_quotesKeyFor(owner): null, _quotesKey: null});

  /// The widget key saved for [userId], or null if the widget isn't set up
  /// for them (never connected, or someone else was signed in).
  Future<String?> widgetKeyFor(String userId) async {
    try {
      if (await HomeWidget.getWidgetData<String>(_userKey) != userId) {
        return null;
      }
      return await HomeWidget.getWidgetData<String>(_widgetKey);
    } on Exception {
      return null;
    }
  }

  /// Lets the widget fetch [userId]'s notes on its own.
  Future<void> connect({
    required String userId,
    required String widgetKey,
  }) async {
    await _save({
      _urlKey: supabaseUrl,
      _apiKey: supabaseKey,
      _widgetKey: widgetKey,
      _userKey: userId,
      _noteKey: null,
    });
  }

  /// Stops the widget showing notes, returning the key it had so it can be
  /// revoked too.
  Future<String?> disconnect() async {
    String? key;
    try {
      key = await HomeWidget.getWidgetData<String>(_widgetKey);
    } on Exception {
      // Nothing saved, or no plugin.
    }
    await _save({_widgetKey: null, _userKey: null, _noteKey: null});
    return key;
  }

  /// Hands the widget the note the app just loaded, so it updates now rather
  /// than at its next fetch.
  Future<void> showNote(Note? note) =>
      _save({_noteKey: note == null ? null : jsonEncode(note.toJson())});

  Future<void> _save(Map<String, String?> values) async {
    try {
      for (final MapEntry(:key, :value) in values.entries) {
        // Saving null removes the key.
        await HomeWidget.saveWidgetData<String>(key, value);
      }
    } on Exception {
      // Best effort, as above.
    }
    await refresh();
  }
}
