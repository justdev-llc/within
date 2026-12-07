import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import '../screens/auth_screen.dart';
import '../models/tradition.dart';
import '../screens/home_screen.dart';
import '../screens/name_screen.dart';
import '../screens/tradition_screen.dart';
import '../services/auth_service.dart';
import '../services/friends_service.dart';
import '../services/notes_service.dart';
import '../services/push_service.dart';
import '../services/teaching_service.dart';
import '../services/widget_service.dart';
import 'theme.dart';

class WithinApp extends StatefulWidget {
  const WithinApp({
    super.key,
    required this.teachingService,
    required this.widgetService,
    required this.authService,
    required this.friendsService,
    required this.notesService,
    this.traditions = const [Tradition.buddhism],
    this.loadTeachings = _loadTeachings,
    this.pushService,
    this.links = const Stream.empty(),
    this.clock = DateTime.now,
  });

  /// The teachings of [traditions], loaded at launch.
  final TeachingService teachingService;

  /// The traditions chosen on this phone, or null if none have been yet, in
  /// which case it's asked for right after signing in. Signing out forgets
  /// it, so each person who signs in here chooses their own.
  final List<Tradition>? traditions;

  final PushService? pushService;

  /// Loads other traditions' teachings when someone switches.
  final Future<TeachingService> Function(List<Tradition> traditions)
  loadTeachings;

  final WidgetService widgetService;
  final AuthService authService;
  final FriendsService friendsService;
  final NotesService notesService;

  /// Links that opened the app, including the one it launched with.
  final Stream<Uri> links;
  final DateTime Function() clock;

  @override
  State<WithinApp> createState() => _WithinAppState();

  static Future<TeachingService> _loadTeachings(List<Tradition> traditions) =>
      TeachingService.load(traditions: traditions);
}

class _WithinAppState extends State<WithinApp> {
  // Held once so rebuilds don't resubscribe.
  late final _authChanges = widget.authService.authChanges;

  // Without Supabase (no keys in .env) there is nothing to sign in to, so go
  // straight home rather than strand the user on the auth screen.
  bool get _needsAuth =>
      widget.authService.isAvailable && !widget.authService.isSignedIn;

  final _navigator = GlobalKey<NavigatorState>();
  late final StreamSubscription<AuthState> _authSubscription;
  late final StreamSubscription<Uri> _linkSubscription;

  /// From an invite link, waiting for the user to log in.
  String? _pendingInvite;

  late List<Tradition>? _traditions = widget.traditions;
  late TeachingService _teachings = widget.teachingService;

  /// Switches the app and widget to [traditions]' teachings.
  Future<void> _chooseTraditions(List<Tradition> traditions) async {
    final teachings = await widget.loadTeachings(traditions);
    await widget.widgetService.setTraditions(traditions);
    if (!mounted) return;
    setState(() {
      _traditions = traditions;
      _teachings = teachings;
    });
  }

  @override
  void initState() {
    super.initState();
    _authSubscription = _authChanges.listen((_) {
      if (_needsAuth) {
        // Signing out (or the session ending) swaps home for the log in
        // screen, but screens pushed over home, like Friends, would stay on
        // top of it.
        _navigator.currentState?.popUntil((r) => r.isFirst);
        // And the widget would keep showing the last account's notes.
        widget.widgetService.disconnect();
        // Whoever signs in next chooses their own teachings.
        if (_traditions != null) {
          widget.widgetService.forgetTraditions();
          setState(() => _traditions = null);
        }
      } else {
        _acceptPendingInvite();
      }
    });
    _linkSubscription = widget.links.listen(_openLink);
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    _linkSubscription.cancel();
    super.dispose();
  }

  void _openLink(Uri link) {
    final code = FriendsService.codeFromLink(link);
    if (code == null) return;
    _pendingInvite = code;
    _acceptPendingInvite();
  }

  /// Accepts the invite now if someone's logged in; otherwise it waits for
  /// the next sign in.
  Future<void> _acceptPendingInvite() async {
    final code = _pendingInvite;
    if (code == null ||
        !widget.friendsService.isAvailable ||
        !widget.authService.isSignedIn) {
      return;
    }
    _pendingInvite = null;

    String title;
    String message;
    try {
      final friend = await widget.friendsService.redeemInvite(code);
      title = 'You’re friends with ${friend.name}';
      message = 'You can now send each other a few words for your widgets.';
    } on FriendsFailure catch (failure) {
      title = 'Couldn’t add friend';
      message = failure.message;
    }

    // A link that launched the app can land before the first frame.
    await WidgetsBinding.instance.endOfFrame;
    final context = _navigator.currentState?.overlay?.context;
    if (context == null || !context.mounted) return;
    await showCupertinoDialog<void>(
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
    return MaterialApp(
      title: 'Within',
      debugShowCheckedModeBanner: false,
      theme: WithinTheme.dark,
      navigatorKey: _navigator,
      // Rebuilds on sign in and sign out, swapping screens.
      home: StreamBuilder(
        stream: _authChanges,
        builder: (context, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          // The default layout centres children loosely, which shrinks the
          // screens to their content; make them fill the window instead.
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: switch (_traditions) {
            _ when _needsAuth => AuthScreen(
              key: const ValueKey('auth'),
              authService: widget.authService,
            ),
            // Apple didn't share a name, so ask for the one friends see.
            _ when widget.authService.needsName => NameScreen(
              key: const ValueKey('name'),
              authService: widget.authService,
            ),
            // Just signed up (or in, on a new phone): choose whose teachings
            // to show before going home.
            null => TraditionScreen(
              key: const ValueKey('tradition'),
              onChosen: _chooseTraditions,
            ),
            final List<Tradition> traditions => HomeScreen(
              key: const ValueKey('home'),
              teachingService: _teachings,
              traditions: traditions,
              onChangeTraditions: _chooseTraditions,
              pushService: widget.pushService,
              widgetService: widget.widgetService,
              authService: widget.authService,
              friendsService: widget.friendsService,
              notesService: widget.notesService,
              clock: widget.clock,
            ),
          },
        ),
      ),
    );
  }
}
