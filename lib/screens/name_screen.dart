import 'package:flutter/cupertino.dart';

import '../app/theme.dart';
import '../services/auth_service.dart';
import '../widgets/form_page.dart';

/// Asks for the name friends will see, for accounts that don't have one yet:
/// Apple only shares a name if the person allows it, and only the first time.
class NameScreen extends StatefulWidget {
  const NameScreen({super.key, required this.authService});

  final AuthService authService;

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      // The app moves on once the account has its name.
      await widget.authService.setDisplayName(_name.text);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() => _loading = false);
      await showCupertinoDialog<void>(
        context: context,
        builder: (context) => CupertinoAlertDialog(
          title: const Text('Couldn’t save your name'),
          content: Text(failure.message),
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
  }

  Future<void> _signOut() async {
    if (_loading) return;
    try {
      await widget.authService.signOut();
    } on AuthFailure {
      // Signing out locally can't really fail; nothing useful to show.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: FormIntro(
                showLogo: true,
                title: 'What should friends call you?',
                message: 'This is the name friends see on your notes.',
              ),
            ),
            const SizedBox(height: 16),
            FormFields(
              children: [
                CupertinoTextFormFieldRow(
                  controller: _name,
                  placeholder: 'Name',
                  enabled: !_loading,
                  autofocus: true,
                  maxLength: 30,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.name],
                  onFieldSubmitted: (_) => _save(),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter your name.' : null,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: SubmitButton(
                label: 'Continue',
                loading: _loading,
                onPressed: _save,
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: CupertinoButton(
                onPressed: _loading ? null : _signOut,
                child: const Text(
                  'Not you? Sign out',
                  style: TextStyle(fontSize: 15, color: WithinColors.sage),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
