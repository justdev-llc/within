import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/links.dart';
import '../app/theme.dart';
import '../models/my_quote.dart';
import '../models/teaching.dart';
import '../models/tradition.dart';
import '../services/auth_service.dart';
import '../services/feedback_service.dart';
import '../services/friends_service.dart';
import '../services/notes_service.dart';
import '../services/push_service.dart';
import '../services/teaching_service.dart';
import '../services/widget_service.dart';
import '../widgets/note_card.dart';
import '../widgets/teaching_card.dart';
import '../widgets/widget_instructions.dart';
import 'feedback_screen.dart';
import 'friends_screen.dart';
import 'my_quotes_screen.dart';
import 'tradition_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.teachingService,
    required this.widgetService,
    required this.authService,
    required this.friendsService,
    required this.notesService,
    this.traditions = const [Tradition.buddhism],
    this.onChangeTraditions,
    this.quotes = const MyQuotes(),
    this.onSaveQuotes,
    this.pushService,
    this.feedbackService,
    this.clock = DateTime.now,
    this.openLink = openInBrowser,
  });

  /// [traditions]' teachings.
  final TeachingService teachingService;
  final List<Tradition> traditions;

  /// Switches to other traditions' teachings.
  final Future<void> Function(List<Tradition> traditions)? onChangeTraditions;

  /// Their own quotes, and how to save changes to them.
  final MyQuotes quotes;
  final Future<void> Function(MyQuotes quotes)? onSaveQuotes;

  /// Notifies about new notes as they're sent; null leaves the widget to
  /// check every 15 minutes.
  final PushService? pushService;

  /// Where "Send feedback" goes; null hides it.
  final FeedbackService? feedbackService;
  final WidgetService widgetService;
  final AuthService authService;
  final FriendsService friendsService;
  final NotesService notesService;

  /// Injectable for tests.
  final OpenLink openLink;

  /// Injectable for tests.
  final DateTime Function() clock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late DateTime _today;
  late Teaching _teaching;
  Timer? _midnightTimer;

  /// Teachings swipe day by day, a year either way; the page in the middle
  /// is today.
  static const _daysEachWay = 365;
  // Not kept: after a pinned quote is unpinned, the pages come back on today.
  final _pages = PageController(initialPage: _daysEachWay, keepPage: false);
  int _page = _daysEachWay;
  bool get _onToday => _page == _daysEachWay;

  DateTime _dayFor(int page) =>
      DateTime(_today.year, _today.month, _today.day + page - _daysEachWay);

  /// The note on my widget right now, from a friend.
  Note? _note;

  StreamSubscription<PushToken>? _pushTokens;
  StreamSubscription<void>? _pushNotes;

  bool get _notesOn =>
      widget.notesService.isAvailable && widget.authService.isSignedIn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _showToday();
    widget.widgetService.refresh();
    _syncNote();
    _setUpPush();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Switched traditions: show today's teaching from them.
    if (widget.teachingService != oldWidget.teachingService) _showToday();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    _pages.dispose();
    _pushTokens?.cancel();
    _pushNotes?.cancel();
    super.dispose();
  }

  /// Coming back to the app may mean a new day or a new time zone, so update
  /// the screen and ask WidgetKit to rebuild its timeline.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(_showToday);
      widget.widgetService.refresh();
      _syncNote();
    }
  }

  /// Loads the current note and hands it to the widget, first giving the
  /// widget its own key so it can keep fetching notes while the app is
  /// closed.
  Future<void> _syncNote() async {
    final userId = widget.authService.userId;
    if (!_notesOn || userId == null) return;
    final widgets = widget.widgetService;
    try {
      if (await widgets.widgetKeyFor(userId) == null) {
        final key = await widget.notesService.createWidgetKey();
        await widgets.connect(userId: userId, widgetKey: key);
      }
      final note = await widget.notesService.current();
      if (!mounted) return;
      setState(() => _note = note);
      await widgets.showNote(note);
    } on FriendsFailure {
      // Offline or similar: keep what's showing; the widget fetches on its own.
    }
  }

  /// Asks to notify about new notes (iOS only asks the first time), and keeps
  /// this phone's address up to date on the server.
  Future<void> _setUpPush() async {
    final push = widget.pushService;
    if (push == null || !_notesOn) return;
    _pushNotes = push.notes.listen((_) => _syncNote());
    _pushTokens = push.tokens.listen(_savePushToken);
    if (push.token case final token?) await _savePushToken(token);
    await push.register();
  }

  Future<void> _savePushToken(PushToken token) async {
    try {
      await widget.notesService.registerPushToken(
        token.token,
        sandbox: token.sandbox,
      );
    } on FriendsFailure {
      // Tried again next launch; notes still reach the widget meanwhile.
    }
  }

  void _showToday() {
    final now = widget.clock();
    final newDay =
        !_started ||
        now.day != _today.day ||
        now.month != _today.month ||
        now.year != _today.year;
    _started = true;
    _today = now;
    _teaching = widget.teachingService.forDate(now);
    // A new day, or new teachings: back to today's.
    if (newDay || widget.teachingService != _shownTeachings) _backToToday();
    _shownTeachings = widget.teachingService;

    // Roll over while the app is open at midnight. DateTime normalises day + 1
    // across month/year ends and lands on local midnight even across DST.
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (mounted) setState(_showToday);
    });
  }

  bool _started = false;
  TeachingService? _shownTeachings;

  void _backToToday({bool animate = false}) {
    _page = _daysEachWay;
    if (!_pages.hasClients) return;
    if (animate) {
      _pages.animateToPage(
        _daysEachWay,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pages.jumpToPage(_daysEachWay);
    }
  }

  Future<void> _openFriends() async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => FriendsScreen(
          friendsService: widget.friendsService,
          notesService: widget.notesService,
          todaysTeaching: _teaching,
        ),
      ),
    );
    // Hiding or blocking a friend there can change which note shows.
    _syncNote();
  }

  Future<void> _changeTraditions(
    Future<void> Function(List<Tradition>) onChangeTraditions,
  ) {
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeContext) => TraditionScreen(
          current: widget.traditions,
          canCancel: true,
          feedbackService: widget.feedbackService,
          onChosen: (traditions) async {
            await onChangeTraditions(traditions);
            if (routeContext.mounted) Navigator.of(routeContext).pop();
          },
        ),
      ),
    );
  }

  Future<void> _openQuotes(Future<void> Function(MyQuotes) onSave) {
    final onChangeTraditions = widget.onChangeTraditions;
    final traditions = widget.traditions;
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => MyQuotesScreen(
          quotes: widget.quotes,
          onSave: onSave,
          inRotation: traditions.contains(Tradition.mine),
          onAddToRotation: onChangeTraditions == null
              ? null
              : () => onChangeTraditions([...traditions, Tradition.mine]),
        ),
      ),
    );
  }

  Future<void> _openFeedback(FeedbackService feedback) {
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FeedbackScreen(feedbackService: feedback),
      ),
    );
  }

  Future<void> _showNoteOptions(Note note) {
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text('From ${note.from}'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              _hideNote(note);
            },
            child: const Text('Remove from my widget'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _reportNote(note);
            },
            child: const Text('Report'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              widget.openLink(WithinLinks.helplines);
            },
            child: const Text('Need to talk to someone?'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _hideNote(Note note) async {
    try {
      await widget.notesService.hide(note);
    } on FriendsFailure catch (failure) {
      if (mounted) _alert('Couldn’t remove the note', failure.message);
      return;
    }
    // Another friend's earlier note may take its place.
    await _syncNote();
  }

  Future<void> _reportNote(Note note) async {
    final choice = await showCupertinoDialog<String>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Report this note?'),
        content: Text(
          'We’ll review it within 24 hours and take action if it breaks our '
          'rules. It’ll also come off your widget. ${note.from} won’t be told.',
        ),
        actions: [
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop('report'),
            child: const Text('Report'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop('block'),
            child: Text('Report and block ${note.from}'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (choice == null) return;

    try {
      await widget.notesService.report(note);
      await widget.notesService.hide(note);
      if (choice == 'block') await widget.friendsService.block(note.senderId);
    } on FriendsFailure catch (failure) {
      if (mounted) _alert('Couldn’t send the report', failure.message);
      return;
    }
    await _syncNote();
    if (mounted) {
      _alert(
        'Thanks for telling us',
        choice == 'block'
            ? 'We’ll look into it. ${note.from} can’t send you anything now.'
            : 'We’ll look into it within 24 hours.',
      );
    }
  }

  Future<void> _showAccount() {
    final auth = widget.authService;
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(auth.displayName ?? 'Your account'),
        message: auth.email == null ? null : Text(auth.email!),
        actions: [
          if (widget.onChangeTraditions case final onChange?)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.of(context).pop();
                _changeTraditions(onChange);
              },
              child: Text(
                'Teachings: ${Tradition.describe(widget.traditions)}',
              ),
            ),
          if (widget.onSaveQuotes case final onSave?)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.of(context).pop();
                _openQuotes(onSave);
              },
              child: const Text('My quotes'),
            ),
          if (widget.feedbackService case final feedback?
              when feedback.isAvailable)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.of(context).pop();
                _openFeedback(feedback);
              },
              child: const Text('Send feedback'),
            ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              widget.openLink(WithinLinks.terms);
            },
            child: const Text('Terms of Use'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              widget.openLink(WithinLinks.privacy);
            },
            child: const Text('Privacy Policy'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _signOut();
            },
            child: const Text('Sign out'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _deleteAccount();
            },
            child: const Text('Delete account'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  /// Stops the widget showing this account's notes, and revokes its key while
  /// we're still signed in to do so.
  Future<void> _disconnectWidget() async {
    final key = await widget.widgetService.disconnect();
    if (key == null) return;
    try {
      await widget.notesService.deleteWidgetKey(key);
    } on FriendsFailure {
      // Old keys are dropped anyway once newer ones are made.
    }
  }

  Future<void> _signOut() async {
    await _disconnectWidget();
    // Stop this phone getting the account's notifications.
    if (widget.pushService?.token case final token?) {
      try {
        await widget.notesService.deletePushToken(token.token);
      } on FriendsFailure {
        // The next person to sign in here takes the token over anyway.
      }
    }
    // The app swaps to the log in screen once this lands.
    try {
      await widget.authService.signOut();
    } on AuthFailure catch (failure) {
      if (mounted) _alert('Couldn’t sign out', failure.message);
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your account, your friends list and every '
          'note you’ve sent or received. It can’t be undone.',
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    // Deleting the account revokes the widget's key too.
    await widget.widgetService.disconnect();
    // And what's kept on this phone for them: their quotes and choices.
    if (widget.authService.userId case final userId?) {
      await widget.widgetService.forgetAccount(userId);
    }
    // Like signing out, the app swaps to the log in screen once this lands.
    try {
      await widget.authService.deleteAccount();
    } on AuthFailure catch (failure) {
      if (mounted) _alert('Couldn’t delete your account', failure.message);
    }
  }

  void _alert(String title, String message) {
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Accounts need Supabase; without it the app is teachings only.
    final accounts = widget.authService.isAvailable;
    const gutter = EdgeInsets.symmetric(horizontal: 28);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Padding(
              padding: gutter,
              child: _Header(
                onFriends: accounts ? _openFriends : null,
                onAccount: accounts ? _showAccount : null,
              ),
            ),
            if (_note case final note?)
              Padding(
                padding: gutter.copyWith(top: 24),
                child: NoteCard(
                  note: note,
                  onOptions: () => _showNoteOptions(note),
                ),
              ),
            // A pinned quote shows every day, so there's nothing to swipe.
            if (widget.teachingService.pinned case final pinned?)
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: gutter.copyWith(top: 32, bottom: 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _dayLabel('PINNED'),
                        const SizedBox(height: 20),
                        TeachingCard(teaching: pinned),
                        if (widget.onSaveQuotes case final onSave?) ...[
                          const SizedBox(height: 12),
                          CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: () => onSave(widget.quotes.unpin()),
                            child: const Text(
                              'Unpin',
                              style: TextStyle(
                                fontSize: 15,
                                color: WithinColors.sage,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              )
            // Swipe through the days' teachings; the widget always shows
            // today's.
            else
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: _daysEachWay * 2 + 1,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (context, page) {
                    final day = _dayFor(page);
                    final teaching = widget.teachingService.forDate(day);
                    return Center(
                      child: SingleChildScrollView(
                        padding: gutter.copyWith(top: 32, bottom: 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _dayLabel(_formatDate(day)),
                            const SizedBox(height: 20),
                            TeachingCard(teaching: teaching),
                            // Keep this one on the app and widget every day.
                            if (widget.onSaveQuotes case final onSave?) ...[
                              const SizedBox(height: 12),
                              CupertinoButton(
                                padding: EdgeInsets.zero,
                                onPressed: () =>
                                    onSave(widget.quotes.pinTeaching(teaching)),
                                child: const Text(
                                  'Pin to show every day',
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: WithinColors.sage,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            Padding(
              padding: gutter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _onToday || widget.teachingService.pinned != null
                    ? _AddWidgetButton(
                        key: const ValueKey('widget'),
                        onPressed: () => WidgetInstructions.show(context),
                      )
                    : _AddWidgetButton(
                        key: const ValueKey('today'),
                        label: 'Back to today',
                        onPressed: () =>
                            setState(() => _backToToday(animate: true)),
                      ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  static Widget _dayLabel(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 13,
      letterSpacing: 1.2,
      color: WithinColors.paper.withValues(alpha: 0.45),
    ),
  );

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _formatDate(DateTime date) =>
      '${_weekdays[date.weekday - 1]}, ${date.day} ${_months[date.month - 1]}'
          .toUpperCase();
}

class _Header extends StatelessWidget {
  const _Header({this.onFriends, this.onAccount});

  final VoidCallback? onFriends;
  final VoidCallback? onAccount;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String label, VoidCallback onPressed) =>
        Semantics(
          label: label,
          button: true,
          child: CupertinoButton(
            padding: const EdgeInsets.all(8),
            minimumSize: const Size.square(44),
            onPressed: onPressed,
            child: Icon(icon, color: WithinColors.sage, size: 26),
          ),
        );

    return Row(
      children: [
        // The logo's background is the same ink as the scaffold, so it blends in.
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.asset('assets/images/logo.png', width: 36, height: 36),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Within',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
                color: WithinColors.paper,
              ),
            ),
            Text(
              'Timeless wisdom, every day.',
              style: TextStyle(fontSize: 12, color: WithinColors.sage),
            ),
          ],
        ),
        const Spacer(),
        if (onFriends != null)
          button(CupertinoIcons.person_2, 'Friends', onFriends!),
        if (onAccount != null)
          button(CupertinoIcons.person_crop_circle, 'Account', onAccount!),
      ],
    );
  }
}

class _AddWidgetButton extends StatelessWidget {
  const _AddWidgetButton({
    super.key,
    required this.onPressed,
    this.label = 'Add the widget to your phone',
  });

  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: WithinColors.paper,
          backgroundColor: WithinColors.inkRaised,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
