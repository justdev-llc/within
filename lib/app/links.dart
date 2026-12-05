import 'package:url_launcher/url_launcher.dart';

/// Web pages the app links to. The Within pages are in `docs/`, published
/// with GitHub Pages.
abstract final class WithinLinks {
  static final terms = Uri.parse('https://justdev-llc.github.io/within/terms/');
  static final privacy = Uri.parse(
    'https://justdev-llc.github.io/within/privacy/',
  );

  /// Free, worldwide directory of crisis lines, shown next to Report.
  static final helplines = Uri.parse('https://findahelpline.com');
}

/// Opens [link] in a browser sheet inside the app. Screens take this as a
/// parameter so tests can swap it out.
typedef OpenLink = Future<void> Function(Uri link);

Future<void> openInBrowser(Uri link) async {
  await launchUrl(link, mode: LaunchMode.inAppBrowserView);
}
