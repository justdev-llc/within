import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/tradition.dart';

/// Picks whose teachings Within shows. Seen once on first launch, and again
/// whenever someone changes it from their account.
class TraditionScreen extends StatefulWidget {
  const TraditionScreen({
    super.key,
    required this.onChosen,
    this.current,
    this.canCancel = false,
  });

  /// Saves the choice. The screen shows a spinner on that tradition until it
  /// completes.
  final Future<void> Function(Tradition tradition) onChosen;

  /// Marked as chosen; null on first launch.
  final Tradition? current;

  /// When changing an earlier choice, offers a way back without changing it.
  final bool canCancel;

  @override
  State<TraditionScreen> createState() => _TraditionScreenState();
}

class _TraditionScreenState extends State<TraditionScreen> {
  Tradition? _saving;

  Future<void> _choose(Tradition tradition) async {
    if (_saving != null) return;
    setState(() => _saving = tradition);
    try {
      await widget.onChosen(tradition);
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 32),
          children: [
            SizedBox(
              height: 44,
              child: widget.canCancel
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(context).pop(),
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
              'A short passage each day, in the app and on your widget. '
              'You can change this anytime from your account.',
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: WithinColors.paper.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 28),
            for (final tradition in Tradition.values) ...[
              _TraditionOption(
                tradition: tradition,
                selected: tradition == widget.current,
                saving: tradition == _saving,
                onTap: () => _choose(tradition),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _TraditionOption extends StatelessWidget {
  const _TraditionOption({
    required this.tradition,
    required this.selected,
    required this.saving,
    required this.onTap,
  });

  final Tradition tradition;
  final bool selected;
  final bool saving;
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
                      tradition.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: WithinColors.paper,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tradition.source,
                      style: const TextStyle(
                        fontSize: 13,
                        color: WithinColors.sage,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '“${tradition.example}”',
                      style: TextStyle(
                        fontFamily: WithinTheme.serif,
                        fontSize: 15,
                        height: 1.4,
                        color: WithinColors.paper.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 22,
                height: 22,
                child: saving
                    ? const CupertinoActivityIndicator()
                    : selected
                    ? const Icon(
                        CupertinoIcons.checkmark_alt,
                        color: WithinColors.sage,
                        size: 22,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
