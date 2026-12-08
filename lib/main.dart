import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/within_app.dart';
import 'env/env.dart';
import 'models/my_quote.dart';
import 'models/tradition.dart';
import 'services/auth_service.dart';
import 'services/feedback_service.dart';
import 'services/friends_service.dart';
import 'services/notes_service.dart';
import 'services/push_service.dart';
import 'services/teaching_service.dart';
import 'services/widget_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

  // A build without keys skips Supabase and goes straight to the teachings,
  // so the app still runs before .env is set up.
  SupabaseClient? supabase;
  if (Env.supabaseUrl.isNotEmpty && Env.supabaseKey.isNotEmpty) {
    final instance = await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabaseKey,
    );
    supabase = instance.client;
  } else {
    debugPrint(
      'Supabase keys missing; add them to .env and run '
      'dart run build_runner build',
    );
  }

  // The widget fetches friends' notes itself with these.
  final widgetService = WidgetService(
    supabaseUrl: Env.supabaseUrl,
    supabaseKey: Env.supabaseKey,
  );
  await widgetService.initialize();

  // Null until chosen; the app asks right after signing in. Until then
  // Buddhism's are loaded, as the widget shows those too.
  final traditions = await widgetService.traditions();
  final authService = AuthService(supabase);
  // Their own quotes, kept on this phone for each account.
  final quotes = authService.isAvailable && !authService.isSignedIn
      ? const MyQuotes()
      : await widgetService.quotes(authService.userId ?? 'local');
  // Welcome screens, only for someone new: not for anyone already signed in
  // or who has chosen teachings (they used the app before these existed).
  final isNew = traditions == null && !authService.isSignedIn;
  final showOnboarding = isNew && !await widgetService.onboarded();
  if (!isNew) await widgetService.setOnboarded();
  // So this phone's teachings come in its own order, not everyone's.
  final seed = await widgetService.shuffleSeed();
  final teachingService = await TeachingService.load(
    traditions: traditions ?? const [Tradition.buddhism],
    quotes: quotes,
    seed: seed,
  );

  runApp(
    WithinApp(
      teachingService: teachingService,
      traditions: traditions,
      quotes: quotes,
      loadTeachings: (traditions, quotes) => TeachingService.load(
        traditions: traditions,
        quotes: quotes,
        seed: seed,
      ),
      widgetService: widgetService,
      authService: authService,
      friendsService: FriendsService(supabase),
      notesService: NotesService(supabase),
      pushService: PushService(),
      feedbackService: FeedbackService(supabase),
      showOnboarding: showOnboarding,
      links: AppLinks().uriLinkStream,
    ),
  );
}
