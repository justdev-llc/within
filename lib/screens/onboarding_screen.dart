import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../widgets/form_page.dart';

/// Three welcome screens shown the first time the app opens, before signing
/// in. The pictures are drawn here, in the widget's own styles, rather than
/// being screenshots, so they stay sharp and match the real thing.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  /// Called by "Get started" and "Skip".
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  static const _content = [
    (
      title: 'Wisdom on your Lock Screen',
      body: 'A new teaching every morning, without opening an app.',
      label: 'A Lock Screen showing a teaching from Within under the clock.',
      picture: _LockScreen(
        text: 'Nothing can bring you peace but yourself.',
        caption: 'Ralph Waldo Emerson',
        wallpaper: _dusk,
      ),
    ),
    (
      title: 'The books that shaped the world',
      body:
          'The Bible, the Quran, the Gita, the Dhammapada and the great '
          'thinkers. You choose.',
      label: 'A Home Screen with two Within widgets.',
      picture: _HomeScreen(),
    ),
    (
      title: 'Notes from friends',
      body: 'Send a few words that show up right on their widget.',
      label: 'A Lock Screen showing a note from a friend.',
      picture: _LockScreen(
        text: '“Proud of you. Big day tomorrow!”',
        caption: 'From Maya',
        wallpaper: _dawn,
      ),
    ),
  ];

  bool get _isLast => _page == _content.length - 1;

  void _next() {
    if (_isLast) {
      widget.onDone();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: AnimatedOpacity(
                opacity: _isLast ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  onPressed: _isLast ? null : widget.onDone,
                  child: const Text(
                    'Skip',
                    style: TextStyle(fontSize: 16, color: WithinColors.sage),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (page) => setState(() => _page = page),
                children: [
                  for (final page in _content)
                    _Page(
                      title: page.title,
                      body: page.body,
                      label: page.label,
                      picture: page.picture,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _Dots(count: _content.length, current: _page),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
              child: SizedBox(
                width: double.infinity,
                child: SubmitButton(
                  label: _isLast ? 'Get started' : 'Next',
                  loading: false,
                  onPressed: _next,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.body,
    required this.label,
    required this.picture,
  });

  final String title;
  final String body;
  final String label;
  final Widget picture;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Expanded(
            child: Semantics(
              image: true,
              label: label,
              child: ExcludeSemantics(child: _Phone(child: picture)),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: WithinTheme.serif,
              fontSize: 26,
              height: 1.2,
              color: WithinColors.paper,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              height: 1.4,
              color: WithinColors.sage,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Page ${current + 1} of $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == current ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == current
                    ? WithinColors.sage
                    : WithinColors.sage.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

// MARK: Pictures

/// Warm, for the Lock Screen.
const _dusk = [Color(0xFF2B1E1C), Color(0xFF6E3B2A), Color(0xFFC07A4E)];

/// Cooler, so the friends' page reads as a different moment.
const _dawn = [Color(0xFF1E2427), Color(0xFF4A5A55), Color(0xFFA8B5A2)];

/// A phone drawn at a fixed size and scaled to fit the space.
class _Phone extends StatelessWidget {
  const _Phone({required this.child});

  final Widget child;

  static const _width = 250.0;
  static const _height = 520.0;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      child: Container(
        width: _width,
        height: _height,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: const Color(0xFF0E0D0D),
          borderRadius: BorderRadius.circular(44),
          border: Border.all(color: const Color(0xFF3A3636), width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 30,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(37), child: child),
      ),
    );
  }
}

class _Wallpaper extends StatelessWidget {
  const _Wallpaper({required this.colors, required this.child});

  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: DecoratedBox(
        // A soft glow, so it reads as a photo-like wallpaper, not a fill.
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.6, 0.35),
            radius: 0.8,
            colors: [
              colors.last.withValues(alpha: 0.55),
              colors.last.withValues(alpha: 0),
            ],
          ),
        ),
        child: SizedBox.expand(child: child),
      ),
    );
  }
}

/// The Lock Screen with the rectangular widget under the clock.
class _LockScreen extends StatelessWidget {
  const _LockScreen({
    required this.text,
    required this.caption,
    required this.wallpaper,
  });

  final String text;
  final String caption;
  final List<Color> wallpaper;

  @override
  Widget build(BuildContext context) {
    return _Wallpaper(
      colors: wallpaper,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 46, 22, 0),
        child: Column(
          children: [
            Text(
              'Tuesday 8 December',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: WithinColors.paper.withValues(alpha: 0.85),
              ),
            ),
            Text(
              '9:41',
              style: TextStyle(
                fontSize: 76,
                height: 1.05,
                fontWeight: FontWeight.w600,
                letterSpacing: -2,
                color: WithinColors.paper.withValues(alpha: 0.92),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: WithinTheme.serif,
                      fontSize: 14,
                      height: 1.3,
                      color: WithinColors.paper,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    caption,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: WithinColors.paper.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _LockButton(Icons.flashlight_on_outlined),
                _LockButton(Icons.photo_camera_outlined),
              ],
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                width: 100,
                height: 4,
                decoration: BoxDecoration(
                  color: WithinColors.paper.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The flashlight and camera buttons at the foot of the Lock Screen.
class _LockButton extends StatelessWidget {
  const _LockButton(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 19, color: WithinColors.paper),
    );
  }
}

/// The Home Screen with the medium and small widgets among some apps.
class _HomeScreen extends StatelessWidget {
  const _HomeScreen();

  @override
  Widget build(BuildContext context) {
    return _Wallpaper(
      colors: const [Color(0xFF2A2326), Color(0xFF5B3A33), Color(0xFF9C6A4C)],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 18),
              child: Text(
                '9:41',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: WithinColors.paper.withValues(alpha: 0.95),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const _WidgetCard(
              height: 112,
              header: true,
              text:
                  'Thy business is with the action only, never with its '
                  'fruits.',
              caption: 'Bhagavad Gita 2:47',
            ),
            const SizedBox(height: 14),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _WidgetCard(
                    height: 103,
                    text: 'Be still, and know that I am God.',
                    caption: 'Psalm 46:10',
                    textSize: 11.5,
                    padding: 10,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(child: _AppGrid(rows: 2)),
              ],
            ),
            const SizedBox(height: 14),
            const _AppGrid(rows: 1, columns: 4),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const _AppGrid(rows: 1, columns: 4),
            ),
          ],
        ),
      ),
    );
  }
}

/// A Home Screen widget, drawn like `WithinWidget.swift`'s.
class _WidgetCard extends StatelessWidget {
  const _WidgetCard({
    required this.height,
    required this.text,
    required this.caption,
    this.header = false,
    this.textSize = 14,
    this.padding = 12,
  });

  final double height;
  final String text;
  final String caption;
  final bool header;
  final double textSize;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: WithinColors.ink,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _Mark(),
              if (header) ...[
                const SizedBox(width: 5),
                const Text(
                  'Within',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 1.2,
                    color: WithinColors.sage,
                  ),
                ),
              ],
            ],
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                maxLines: 4,
                style: TextStyle(
                  fontFamily: WithinTheme.serif,
                  fontSize: textSize,
                  height: 1.25,
                  color: WithinColors.paper,
                ),
              ),
            ),
          ),
          Text(
            caption,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              color: WithinColors.sage,
            ),
          ),
        ],
      ),
    );
  }
}

/// The widget's mark: a ring with a dot.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: WithinColors.sage, width: 1.2),
      ),
      child: Container(
        width: 3.5,
        height: 3.5,
        decoration: const BoxDecoration(
          color: WithinColors.sage,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Blank app icons, so the widgets sit on something that reads as a Home
/// Screen without showing anyone else's apps.
class _AppGrid extends StatelessWidget {
  const _AppGrid({required this.rows, this.columns = 2});

  final int rows;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var r = 0; r < rows; r++)
          Padding(
            padding: EdgeInsets.only(top: r == 0 ? 0 : 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var c = 0; c < columns; c++)
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
