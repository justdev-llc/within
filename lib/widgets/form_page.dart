import 'package:flutter/cupertino.dart';

import '../app/theme.dart';

/// The frame shared by the log in, reset password and name screens: the
/// content centred on the page, scrolling when the keyboard takes the space.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.child, this.onCancel});

  final Widget child;

  /// Adds a Cancel button at the top.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: WithinColors.ink,
      // There's no Material ancestor here, so give plain Text a real style
      // (otherwise Flutter's yellow-underline fallback shows).
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (onCancel != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    onPressed: onCancel,
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: WithinColors.sage),
                    ),
                  ),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 48).clamp(
                          0,
                          double.infinity,
                        ),
                      ),
                      child: Center(child: child),
                    ),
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

/// A form's heading and explanation.
class FormIntro extends StatelessWidget {
  const FormIntro({
    super.key,
    required this.title,
    required this.message,
    this.showLogo = false,
  });

  final String title;
  final String message;
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (showLogo) ...[
          // The logo's background is the same ink as the page, so it blends in.
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset('assets/images/logo.png', width: 72, height: 72),
          ),
          const SizedBox(height: 20),
        ],
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: WithinTheme.serif,
            fontSize: 28,
            color: WithinColors.paper,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            height: 1.4,
            color: WithinColors.paper.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}

/// Grouped text fields, in the app's colours.
class FormFields extends StatelessWidget {
  const FormFields({super.key, required this.children, this.footer});

  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return CupertinoFormSection.insetGrouped(
      backgroundColor: WithinColors.ink,
      decoration: BoxDecoration(
        color: WithinColors.inkRaised,
        borderRadius: BorderRadius.circular(10),
      ),
      footer: footer == null
          ? null
          : Text(
              footer!,
              style: TextStyle(
                fontSize: 13,
                color: WithinColors.paper.withValues(alpha: 0.45),
              ),
            ),
      children: children,
    );
  }
}

/// The main button on a form, showing a spinner while [loading].
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton.filled(
      color: WithinColors.sage,
      disabledColor: WithinColors.sage.withValues(alpha: 0.5),
      onPressed: loading ? null : onPressed,
      child: loading
          ? const CupertinoActivityIndicator(color: WithinColors.ink)
          : Text(
              label,
              style: const TextStyle(
                color: WithinColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
    );
  }
}
