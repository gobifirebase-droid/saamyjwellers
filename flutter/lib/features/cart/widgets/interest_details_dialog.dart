import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/customer_form_chrome.dart';
import 'package:sammy_jewellers/core/widgets/keyboard_aware_dialog_shell.dart';

/// Contact details collected before submitting an offline / enquiry-mode
/// interest for everything in the cart.
class InterestDetails {
  const InterestDetails({
    required this.name,
    required this.mobile,
    required this.city,
    this.email = '',
    this.notes = '',
  });

  final String name;
  final String mobile;
  final String city;
  final String email;
  final String notes;
}

Future<InterestDetails?> showInterestDetailsDialog({
  required BuildContext context,
  String defaultName = '',
  String defaultMobile = '',
}) {
  return showDialog<InterestDetails>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _InterestDetailsDialog(
      defaultName: defaultName,
      defaultMobile: defaultMobile,
    ),
  );
}

class _InterestDetailsDialog extends StatefulWidget {
  const _InterestDetailsDialog({
    this.defaultName = '',
    this.defaultMobile = '',
  });

  final String defaultName;
  final String defaultMobile;

  @override
  State<_InterestDetailsDialog> createState() => _InterestDetailsDialogState();
}

class _InterestDetailsDialogState extends State<_InterestDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.defaultName);
    _mobileCtrl = TextEditingController(text: widget.defaultMobile);
    _emailCtrl = TextEditingController();
    _cityCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      InterestDetails(
        name: _nameCtrl.text.trim(),
        mobile: _mobileCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardAwareDialogShell(
      child: Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CustomerFormHeader(
                  title: 'Your details',
                  subtitle: 'Our sales team will contact you about your cart',
                ),
                const SizedBox(height: 10),
                const CustomerFormBanner(
                  icon: Icons.info_outline,
                  message:
                      'Online ordering is paused. Leave your details and we’ll follow up.',
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  decoration: customerFormDecoration(label: 'Name *'),
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ? 'Enter your name' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _mobileCtrl,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  decoration:
                      customerFormDecoration(label: 'Mobile number *'),
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return 'Enter mobile number';
                    if (t.length < 10) return 'Enter a valid mobile number';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  decoration:
                      customerFormDecoration(label: 'Email (optional)'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _cityCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  decoration: customerFormDecoration(label: 'City *'),
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ? 'Enter city' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _notesCtrl,
                  minLines: 2,
                  maxLines: 2,
                  textInputAction: TextInputAction.done,
                  scrollPadding: const EdgeInsets.only(bottom: 140),
                  onFieldSubmitted: (_) => _submit(),
                  decoration: customerFormDecoration(
                    label: 'Notes (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _submit,
                        child: Text(
                          'Submit',
                          style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
