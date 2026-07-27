import 'package:flutter/material.dart';

/// Lifts a dialog above the keyboard and caps height to the visible area.
/// Pair with a [SingleChildScrollView] (shrinkWrap) inside the dialog so
/// tall forms can scroll when the keyboard is open (portrait or landscape).
class KeyboardAwareDialogShell extends StatelessWidget {
  const KeyboardAwareDialogShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    // Never exceed the space above the keyboard (do not clamp up to a
    // minimum larger than [available] — that overflows in landscape).
    final available = media.size.height -
        bottomInset -
        media.padding.top -
        media.padding.bottom -
        16;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: MediaQuery.removeViewInsets(
        removeBottom: true,
        context: context,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 420,
              maxHeight: available.clamp(1.0, media.size.height),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
