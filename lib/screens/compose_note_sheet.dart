import 'package:flutter/cupertino.dart';

import '../app/theme.dart';
import '../models/teaching.dart';
import '../services/friends_service.dart';
import '../services/notes_service.dart';

/// Writes a note to [friend]. Returns true once it's sent.
Future<bool> showComposeNote(
  BuildContext context, {
  required Friend friend,
  required NotesService notesService,
  Teaching? todaysTeaching,
}) async {
  final sent = await showCupertinoSheet<bool>(
    context: context,
    scrollableBuilder: (context, controller) => ComposeNoteSheet(
      friend: friend,
      notesService: notesService,
      todaysTeaching: todaysTeaching,
      scrollController: controller,
    ),
  );
  return sent ?? false;
}

class ComposeNoteSheet extends StatefulWidget {
  const ComposeNoteSheet({
    super.key,
    required this.friend,
    required this.notesService,
    this.todaysTeaching,
    this.scrollController,
  });

  final Friend friend;
  final NotesService notesService;
  final Teaching? todaysTeaching;
  final ScrollController? scrollController;

  @override
  State<ComposeNoteSheet> createState() => _ComposeNoteSheetState();
}

class _ComposeNoteSheetState extends State<ComposeNoteSheet> {
  final _body = TextEditingController();
  bool _sending = false;

  /// Set while the text is today's teaching, so the note keeps a reference.
  String? _teachingId;

  @override
  void initState() {
    super.initState();
    _body.addListener(() {
      // Editing the teaching makes it the sender's own words.
      final teaching = widget.todaysTeaching;
      if (_teachingId != null && _body.text != teaching?.shortText) {
        _teachingId = null;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  int get _length => _body.text.trim().runes.length;

  bool get _canSend =>
      !_sending && _length > 0 && _length <= NotesService.maxLength;

  void _useTeaching(Teaching teaching) {
    _body.text = teaching.shortText;
    _teachingId = teaching.id;
  }

  Future<void> _send() async {
    if (!_canSend) return;
    final problem = NotesService.problemWith(_body.text);
    if (problem != null) return _alert('Can’t send this note', problem);

    setState(() => _sending = true);
    try {
      await widget.notesService.send(
        friendId: widget.friend.id,
        body: _body.text,
        teachingId: _teachingId,
      );
    } on FriendsFailure catch (failure) {
      if (!mounted) return;
      setState(() => _sending = false);
      return _alert('Couldn’t send note', failure.message);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _alert(String title, String message) {
    return showCupertinoDialog<void>(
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
    final teaching = widget.todaysTeaching;
    final quiet = TextStyle(
      fontSize: 13,
      height: 1.4,
      color: WithinColors.paper.withValues(alpha: 0.45),
    );
    final over = _length > NotesService.maxLength;

    return CupertinoPageScaffold(
      backgroundColor: WithinColors.ink,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: WithinColors.ink,
        border: null,
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _sending ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        middle: Text('Note to ${widget.friend.name}'),
        trailing: _sending
            ? const CupertinoActivityIndicator()
            : CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: _canSend ? _send : null,
                child: const Text(
                  'Send',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
      ),
      // No Material ancestor here either; see AuthScreen.
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle,
        child: SafeArea(
          child: ListView(
            controller: widget.scrollController,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Container(
                decoration: BoxDecoration(
                  color: WithinColors.inkRaised,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CupertinoTextField(
                  controller: _body,
                  enabled: !_sending,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 4,
                  placeholder: 'A few kind words…',
                  textCapitalization: TextCapitalization.sentences,
                  decoration: null,
                  padding: const EdgeInsets.all(16),
                  style: const TextStyle(
                    fontFamily: WithinTheme.serif,
                    fontSize: 19,
                    height: 1.35,
                    color: WithinColors.paper,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Shows on ${widget.friend.name}’s widget for 24 hours.',
                      style: quiet,
                    ),
                  ),
                  Text(
                    '$_length/${NotesService.maxLength}',
                    style: quiet.copyWith(
                      color: over ? CupertinoColors.systemRed : null,
                    ),
                  ),
                ],
              ),
              if (teaching != null) ...[
                const SizedBox(height: 24),
                Text('OR SHARE TODAY’S TEACHING', style: quiet),
                const SizedBox(height: 8),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: _sending ? null : () => _useTeaching(teaching),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: WithinColors.sage.withValues(alpha: 0.4),
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          teaching.shortText,
                          style: const TextStyle(
                            fontFamily: WithinTheme.serif,
                            fontSize: 16,
                            height: 1.35,
                            color: WithinColors.paper,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          teaching.shortReference,
                          style: const TextStyle(
                            fontSize: 12,
                            color: WithinColors.sage,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
