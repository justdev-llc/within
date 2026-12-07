import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/tradition.dart';
import '../services/feedback_service.dart';
import 'feedback_screen.dart';
import '../widgets/form_page.dart';

/// Picks whose teachings Within shows: one tradition, several, or all of
/// them, which then take turns day by day. Seen right after signing in, and
/// again whenever someone changes it from their account.
class TraditionScreen extends StatefulWidget {
  const TraditionScreen({
    super.key,
    required this.onChosen,
    this.current,
    this.canCancel = false,
    this.quoteCount = 0,
    this.feedbackService,
  });

  /// Offers a way to ask for a tradition that isn't here; null hides it.
  final FeedbackService? feedbackService;

  /// How many quotes of their own they've added, to show by "My quotes".
  final int quoteCount;

  /// Saves the choice, in `Tradition` order. The button shows a spinner
  /// until it completes.
  final Future<void> Function(List<Tradition> traditions) onChosen;

  /// Ticked to start with; null on first launch.
  final List<Tradition>? current;

  /// When changing an earlier choice, offers a way back without changing it.
  final bool canCancel;

  @override
  State<TraditionScreen> createState() => _TraditionScreenState();
}

class _TraditionScreenState extends State<TraditionScreen> {
  late final Set<Tradition> _chosen = {...?widget.current};
  bool _saving = false;

  bool get _all => Tradition.faiths.every(_chosen.contains);

  void _toggle(Tradition tradition) {
    if (_saving) return;
    setState(() {
      if (!_chosen.remove(tradition)) _chosen.add(tradition);
    });
  }

  void _toggleAll() {
    if (_saving) return;
    setState(() {
      if (_all) {
        _chosen.removeAll(Tradition.faiths);
      } else {
        _chosen.addAll(Tradition.faiths);
      }
    });
  }

  Future<void> _save() async {
    if (_saving || _chosen.isEmpty) return;
    setState(() => _saving = true);
    try {
      await widget.onChosen(Tradition.inOrder(_chosen));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
                children: [
                  SizedBox(
                    height: 44,
                    child: widget.canCancel
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(color: WithinColors.sage),
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Choose your teachings',
                    style: TextStyle(
                      fontFamily: WithinTheme.serif,
                      fontSize: 30,
                      color: WithinColors.paper,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Pick one or more. With more than one, each day’s '
                    'teaching comes from the next in turn. You can change '
                    'this anytime from your account.',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: WithinColors.paper.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 28),
                  _Option(
                    title: 'All traditions',
                    subtitle: 'A different one each day',
                    selected: _all,
                    onTap: _toggleAll,
                  ),
                  const SizedBox(height: 12),
                  for (final tradition in Tradition.faiths) ...[
                    _Option(
                      title: tradition.name,
                      subtitle: tradition.source,
                      example: tradition.example,
                      selected: _chosen.contains(tradition),
                      onTap: () => _toggle(tradition),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 12),
                  _Option(
                    title: Tradition.motivation.name,
                    subtitle: Tradition.motivation.source,
                    example: Tradition.motivation.example,
                    selected: _chosen.contains(Tradition.motivation),
                    onTap: () => _toggle(Tradition.motivation),
                  ),
                  const SizedBox(height: 12),
                  _Option(
                    title: Tradition.mine.name,
                    subtitle: switch (widget.quoteCount) {
                      0 =>
                        'Your own words or favourite lines. Add them '
                            'from your account.',
                      1 => '1 quote of your own',
                      final count => '$count quotes of your own',
                    },
                    selected: _chosen.contains(Tradition.mine),
                    onTap: () => _toggle(Tradition.mine),
                  ),
                  if (widget.feedbackService case final feedback?
                      when feedback.isAvailable) ...[
                    const SizedBox(height: 16),
                    Center(
                      child: CupertinoButton(
                        onPressed: () => Navigator.of(context).push(
                          CupertinoPageRoute<void>(
                            fullscreenDialog: true,
                            builder: (_) => FeedbackScreen(
                              feedbackService: feedback,
                              kind: FeedbackKind.tradition,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Don’t see yours? Ask us to add it',
                          style: TextStyle(
                            fontSize: 15,
                            color: WithinColors.sage,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
              child: SubmitButton(
                label: _chosen.isEmpty
                    ? 'Choose at least one'
                    : widget.canCancel
                    ? 'Save'
                    : 'Continue',
                loading: _saving,
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.example,
  });

  final String title;
  final String subtitle;
  final String? example;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: WithinColors.inkRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? WithinColors.sage : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: WithinColors.paper,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: WithinColors.sage,
                      ),
                    ),
                    if (example != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        '“$example”',
                        style: TextStyle(
                          fontFamily: WithinTheme.serif,
                          fontSize: 15,
                          height: 1.4,
                          color: WithinColors.paper.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected
                    ? CupertinoIcons.checkmark_circle_fill
                    : CupertinoIcons.circle,
                color: selected
                    ? WithinColors.sage
                    : WithinColors.paper.withValues(alpha: 0.3),
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
