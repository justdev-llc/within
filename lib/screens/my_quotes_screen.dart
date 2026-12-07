import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/my_quote.dart';
import '../widgets/form_page.dart';

/// Someone's own quotes: add, edit, delete, and pin one to show every day.
/// They're kept only on this phone.
class MyQuotesScreen extends StatefulWidget {
  const MyQuotesScreen({
    super.key,
    required this.quotes,
    required this.onSave,
    this.inRotation = false,
    this.onAddToRotation,
  });

  final MyQuotes quotes;
  final Future<void> Function(MyQuotes quotes) onSave;

  /// Whether "My quotes" is among their chosen teachings.
  final bool inRotation;

  /// Ticks "My quotes" in their teachings; null hides the offer.
  final Future<void> Function()? onAddToRotation;

  @override
  State<MyQuotesScreen> createState() => _MyQuotesScreenState();
}

class _MyQuotesScreenState extends State<MyQuotesScreen> {
  late MyQuotes _quotes = widget.quotes;
  late bool _inRotation = widget.inRotation;
  bool _adding = false;

  Future<void> _save(MyQuotes quotes) async {
    await widget.onSave(quotes);
    if (mounted) setState(() => _quotes = quotes);
  }

  Future<void> _addToRotation() async {
    final add = widget.onAddToRotation;
    if (add == null || _adding) return;
    setState(() => _adding = true);
    try {
      await add();
      if (mounted) setState(() => _inRotation = true);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _edit([MyQuote? quote]) {
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeContext) => QuoteEditorScreen(
          quote: quote,
          onSave: (text, author) async {
            await _save(
              quote == null
                  ? _quotes.add(MyQuote.create(text, author: author))
                  : _quotes.replace(quote.edit(text, author: author)),
            );
            if (routeContext.mounted) Navigator.of(routeContext).pop();
          },
        ),
      ),
    );
  }

  Future<void> _showOptions(MyQuote quote) {
    final pinned = _quotes.pinnedId == quote.id;
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              _save(pinned ? _quotes.unpin() : _quotes.pin(quote));
            },
            child: Text(pinned ? 'Unpin' : 'Pin to show every day'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(context).pop();
              _edit(quote);
            },
            child: const Text('Edit'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              _delete(quote);
            },
            child: const Text('Delete'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _delete(MyQuote quote) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Delete this quote?'),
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
    if (confirmed == true) await _save(_quotes.remove(quote));
  }

  @override
  Widget build(BuildContext context) {
    final dim = WithinColors.paper.withValues(alpha: 0.6);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Done',
                        style: TextStyle(color: WithinColors.sage),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'My quotes',
                    style: TextStyle(
                      fontFamily: WithinTheme.serif,
                      fontSize: 30,
                      color: WithinColors.paper,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Your own words or favourite lines. Mix them into your '
                    'daily teachings, or pin one to show every day. They’re '
                    'kept only on this phone.',
                    style: TextStyle(fontSize: 15, height: 1.4, color: dim),
                  ),
                  if (!_inRotation &&
                      !_quotes.isEmpty &&
                      widget.onAddToRotation != null) ...[
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: _adding ? null : _addToRotation,
                        child: const Text(
                          'Mix them into my daily teachings',
                          style: TextStyle(
                            fontSize: 15,
                            color: WithinColors.sage,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (_quotes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        'No quotes yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: dim),
                      ),
                    ),
                  for (final quote in _quotes.quotes.reversed) ...[
                    _QuoteCard(
                      quote: quote,
                      pinned: quote.id == _quotes.pinnedId,
                      onTap: () => _showOptions(quote),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
              child: SubmitButton(
                label: 'Add a quote',
                loading: false,
                onPressed: _edit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({
    required this.quote,
    required this.pinned,
    required this.onTap,
  });

  final MyQuote quote;
  final bool pinned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: WithinColors.inkRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: pinned ? WithinColors.sage : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (pinned) ...[
                const Text(
                  'PINNED',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                    color: WithinColors.sage,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                quote.text,
                style: const TextStyle(
                  fontFamily: WithinTheme.serif,
                  fontSize: 17,
                  height: 1.4,
                  color: WithinColors.paper,
                ),
              ),
              if (quote.author case final author?) ...[
                const SizedBox(height: 10),
                Text(
                  author,
                  style: const TextStyle(
                    fontSize: 13,
                    color: WithinColors.sage,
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

/// Adds a quote, or edits [quote].
class QuoteEditorScreen extends StatefulWidget {
  const QuoteEditorScreen({super.key, this.quote, required this.onSave});

  final MyQuote? quote;
  final Future<void> Function(String text, String? author) onSave;

  @override
  State<QuoteEditorScreen> createState() => _QuoteEditorScreenState();
}

class _QuoteEditorScreenState extends State<QuoteEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _text = TextEditingController(text: widget.quote?.text);
  late final _author = TextEditingController(text: widget.quote?.author);
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    _author.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(_text.text, _author.text);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      onCancel: _saving ? null : () => Navigator.of(context).pop(),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: FormIntro(
                title: widget.quote == null ? 'Add a quote' : 'Edit quote',
                message: 'Short ones fit the widget best.',
              ),
            ),
            const SizedBox(height: 16),
            FormFields(
              children: [
                CupertinoTextFormFieldRow(
                  controller: _text,
                  placeholder: 'The quote',
                  enabled: !_saving,
                  autofocus: widget.quote == null,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: MyQuote.maxLength,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Write a quote.' : null,
                ),
                CupertinoTextFormFieldRow(
                  controller: _author,
                  placeholder: 'Who said it? (optional)',
                  enabled: !_saving,
                  maxLength: MyQuote.maxAuthorLength,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: SubmitButton(
                label: 'Save',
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
