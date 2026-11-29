import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/teaching.dart';
import '../services/auth_service.dart';
import '../services/friends_service.dart';
import '../services/teaching_service.dart';
import '../services/widget_service.dart';
import '../widgets/teaching_card.dart';
import '../widgets/widget_instructions.dart';
import 'friends_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.teachingService,
    required this.widgetService,
    required this.authService,
    required this.friendsService,
    this.clock = DateTime.now,
  });

  final TeachingService teachingService;
  final WidgetService widgetService;
  final AuthService authService;
  final FriendsService friendsService;

  /// Injectable for tests.
  final DateTime Function() clock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late DateTime _today;
  late Teaching _teaching;
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _showToday();
    widget.widgetService.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  /// Coming back to the app may mean a new day or a new time zone, so update
  /// the screen and ask WidgetKit to rebuild its timeline.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(_showToday);
      widget.widgetService.refresh();
    }
  }

  void _showToday() {
    final now = widget.clock();
    _today = now;
    _teaching = widget.teachingService.forDate(now);

    // Roll over while the app is open at midnight. DateTime normalises day + 1
    // across month/year ends and lands on local midnight even across DST.
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (mounted) setState(_showToday);
    });
  }

  void _openFriends() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => FriendsScreen(friendsService: widget.friendsService),
      ),
    );
  }

  Future<void> _showAccount() {
    final auth = widget.authService;
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(auth.displayName ?? 'Your account'),
        message: auth.email == null ? null : Text(auth.email!),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.of(context).pop();
              // The app swaps to the log in screen once this lands.
              try {
                await auth.signOut();
              } on AuthFailure catch (failure) {
                if (mounted) _alert('Couldn’t sign out', failure.message);
              }
            },
            child: const Text('Sign out'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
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
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              _Header(
                onFriends: accounts ? _openFriends : null,
                onAccount: accounts ? _showAccount : null,
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formatDate(_today),
                          style: TextStyle(
                            fontSize: 13,
                            letterSpacing: 1.2,
                            color: WithinColors.paper.withValues(alpha: 0.45),
                          ),
                        ),
                        const SizedBox(height: 20),
                        TeachingCard(teaching: _teaching),
                      ],
                    ),
                  ),
                ),
              ),
              _AddWidgetButton(
                onPressed: () => WidgetInstructions.show(context),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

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
  const _AddWidgetButton({required this.onPressed});

  final VoidCallback onPressed;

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
        child: const Text(
          'Add the widget to your phone',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
