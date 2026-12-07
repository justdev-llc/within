import 'package:flutter/cupertino.dart';

import '../app/theme.dart';
import '../services/feedback_service.dart';
import '../widgets/form_page.dart';

/// Sends feedback, or asks for a tradition or quotes to be added. Only the
/// Within team reads it.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({
    super.key,
    required this.feedbackService,
    this.kind = FeedbackKind.feedback,
  });

  final FeedbackService feedbackService;

  /// Which tab to start on.
  final FeedbackKind kind;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _formKey = GlobalKey<FormState>();
  final _message = TextEditingController();
  late FeedbackKind _kind = widget.kind;
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      await widget.feedbackService.send(_kind, _message.text);
    } on FeedbackFailure catch (failure) {
      if (!mounted) return;
      setState(() => _sending = false);
      await _alert('Couldn’t send', failure.message);
      return;
    }
    if (!mounted) return;
    setState(() => _sending = false);
    await _alert(
      'Thank you',
      _kind == FeedbackKind.tradition
          ? 'We read every request. If we add it, it’ll arrive in an update.'
          : 'We read everything you send.',
    );
    if (mounted) Navigator.of(context).pop();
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
    final request = _kind == FeedbackKind.tradition;
    return FormPage(
      onCancel: _sending ? null : () => Navigator.of(context).pop(),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: FormIntro(
                title: 'Send feedback',
                message:
                    'Ideas, problems, or a tradition or quotes you’d like '
                    'us to add. Only the Within team reads these.',
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: CupertinoSlidingSegmentedControl<FeedbackKind>(
                groupValue: _kind,
                backgroundColor: WithinColors.inkRaised,
                thumbColor: WithinColors.sage.withValues(alpha: 0.35),
                onValueChanged: (kind) {
                  if (kind != null && !_sending) setState(() => _kind = kind);
                },
                children: const {
                  FeedbackKind.feedback: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Feedback',
                      style: TextStyle(color: WithinColors.paper),
                    ),
                  ),
                  FeedbackKind.tradition: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Request quotes',
                      style: TextStyle(color: WithinColors.paper),
                    ),
                  ),
                },
              ),
            ),
            const SizedBox(height: 8),
            FormFields(
              footer: request
                  ? 'Tell us the tradition, book or person, and where the '
                        'quotes come from if you know.'
                  : null,
              children: [
                CupertinoTextFormFieldRow(
                  controller: _message,
                  placeholder: request
                      ? 'e.g. Sikhism: the Guru Granth Sahib'
                      : 'What’s on your mind?',
                  enabled: !_sending,
                  autofocus: true,
                  minLines: 5,
                  maxLines: 10,
                  maxLength: FeedbackService.maxLength,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Write a few words first.'
                      : null,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: SubmitButton(
                label: 'Send',
                loading: _sending,
                onPressed: _send,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
