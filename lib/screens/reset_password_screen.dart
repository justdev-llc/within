import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../services/auth_service.dart';
import '../widgets/form_page.dart';

/// Finishes a password reset with the code from the reset email. Once the
/// code checks out the user is signed in, so the app moves on to home as soon
/// as this closes.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    required this.authService,
    required this.email,
  });

  final AuthService authService;
  final String email;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  /// Codes work once, so after a password the server rejects (say, the same
  /// as the old one) only the password is sent again.
  bool _verified = false;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final auth = widget.authService;
    try {
      if (!_verified) {
        await auth.verifyResetCode(email: widget.email, code: _code.text);
        _verified = true;
      }
      await auth.setPassword(_password.text);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() => _loading = false);
      return _alert('Couldn’t reset your password', failure.message);
    }
    TextInput.finishAutofillContext();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _resend() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await widget.authService.sendPasswordReset(widget.email);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() => _loading = false);
      return _alert('Couldn’t send a new code', failure.message);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    await _alert('New code sent', 'Check your inbox for the latest email.');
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
    return FormPage(
      onCancel: _loading ? null : () => Navigator.of(context).pop(),
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: FormIntro(
                  title: 'Reset your password',
                  message:
                      'If there’s an account for ${widget.email}, we’ve '
                      'emailed it a code. Enter it below with a new password.',
                ),
              ),
              const SizedBox(height: 16),
              FormFields(
                children: [
                  CupertinoTextFormFieldRow(
                    controller: _code,
                    placeholder: 'Code from the email',
                    enabled: !_loading && !_verified,
                    keyboardType: TextInputType.number,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (value) =>
                        _verified || (value ?? '').trim().length >= 6
                        ? null
                        : 'Enter the code from the email.',
                  ),
                  CupertinoTextFormFieldRow(
                    controller: _password,
                    placeholder: 'New password',
                    enabled: !_loading,
                    obscureText: true,
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    onFieldSubmitted: (_) => _submit(),
                    validator: (value) =>
                        (value ?? '').length < AuthService.minPasswordLength
                        ? 'Use at least ${AuthService.minPasswordLength} '
                              'characters.'
                        : null,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: SubmitButton(
                  label: 'Save new password',
                  loading: _loading,
                  onPressed: _submit,
                ),
              ),
              const SizedBox(height: 8),
              if (!_verified)
                Center(
                  child: CupertinoButton(
                    onPressed: _loading ? null : _resend,
                    child: const Text(
                      'Send a new code',
                      style: TextStyle(fontSize: 15, color: WithinColors.sage),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
