import 'package:flutter/cupertino.dart';

import '../app/theme.dart';
import '../services/notes_service.dart';

/// A friend's note, as it appears on the widget, with a menu to remove or
/// report it.
class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, required this.onOptions});

  final Note note;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 20),
      decoration: BoxDecoration(
        color: WithinColors.inkRaised,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'FROM ${note.from.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 12,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w500,
                    color: WithinColors.sage,
                  ),
                ),
              ),
              Semantics(
                label: 'Note options',
                button: true,
                child: CupertinoButton(
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size.square(44),
                  onPressed: onOptions,
                  child: Icon(
                    CupertinoIcons.ellipsis,
                    color: WithinColors.paper.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              note.body,
              style: const TextStyle(
                fontFamily: WithinTheme.serif,
                fontSize: 20,
                height: 1.4,
                color: WithinColors.paper,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
