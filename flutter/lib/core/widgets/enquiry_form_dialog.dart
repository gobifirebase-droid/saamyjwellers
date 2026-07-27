import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/customer_form_chrome.dart';
import 'package:sammy_jewellers/core/widgets/keyboard_aware_dialog_shell.dart';
import 'package:sammy_jewellers/data/models/shop_settings.dart';

class EnquiryDetails {
  const EnquiryDetails({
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

Future<EnquiryDetails?> showEnquiryDetailsDialog({
  required BuildContext context,
  String defaultName = '',
  String defaultMobile = '',
  String productLabel = '',
}) {
  return showDialog<EnquiryDetails>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EnquiryDetailsDialog(
      defaultName: defaultName,
      defaultMobile: defaultMobile,
      productLabel: productLabel,
    ),
  );
}

Future<void> showEnquirySubmittedDialog({
  required BuildContext context,
  required ShopSettings settings,
  String customerName = '',
}) {
  final name = customerName.trim();
  final greeting = name.isEmpty ? 'Dear Customer,' : 'Dear $name,';
  final email = settings.storeContactEmail.trim();
  final phone = settings.storeContactPhone.trim();

  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      backgroundColor: AppColors.cream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: AppColors.headerGradient,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Enquiry submitted',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cinzel(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'We’ll get back to you shortly',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                greeting,
                style: GoogleFonts.cinzel(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: AppColors.deepGold,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Thank you for your enquiry with Saamy Jewellers.\n'
                'We’ve received your details and our sales team will contact you shortly.',
                style: TextStyle(
                  color: Colors.black.withValues(alpha: 0.78),
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              if (email.isNotEmpty || phone.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: BoxDecoration(
                    color: AppColors.ivory,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Need help sooner?',
                        style: GoogleFonts.cinzel(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.deepGold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Feel free to contact the store:',
                        style: TextStyle(
                          color: Colors.black.withValues(alpha: 0.65),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                      if (email.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _ContactLine(
                          icon: Icons.email_outlined,
                          label: email,
                        ),
                      ],
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _ContactLine(
                          icon: Icons.phone_outlined,
                          label: phone,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.deepGold,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'OK',
                  style: GoogleFonts.cinzel(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ContactLine extends StatelessWidget {
  const _ContactLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.deepGold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: Colors.black.withValues(alpha: 0.8),
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _EnquiryDetailsDialog extends StatefulWidget {
  const _EnquiryDetailsDialog({
    this.defaultName = '',
    this.defaultMobile = '',
    this.productLabel = '',
  });

  final String defaultName;
  final String defaultMobile;
  final String productLabel;

  @override
  State<_EnquiryDetailsDialog> createState() => _EnquiryDetailsDialogState();
}

class _EnquiryDetailsDialogState extends State<_EnquiryDetailsDialog> {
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
      EnquiryDetails(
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
    final subtitle = widget.productLabel.isEmpty
        ? 'Share your details and our team will contact you'
        : 'Enquiry for ${widget.productLabel}';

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
                CustomerFormHeader(
                  title: 'Enquiry form',
                  subtitle: subtitle,
                ),
                const SizedBox(height: 10),
                const CustomerFormBanner(
                  icon: Icons.support_agent_outlined,
                  message:
                      'No payment needed now — we’ll call you with details.',
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: customerFormDecoration(label: 'Name *'),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter your name'
                      : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _mobileCtrl,
                  decoration: customerFormDecoration(label: 'Mobile *'),
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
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
                  decoration: customerFormDecoration(label: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _cityCtrl,
                  decoration: customerFormDecoration(label: 'City *'),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter city' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _notesCtrl,
                  decoration: customerFormDecoration(
                    label: 'Notes (optional)',
                    alignLabelWithHint: true,
                  ),
                  minLines: 2,
                  maxLines: 2,
                  textInputAction: TextInputAction.done,
                  scrollPadding: const EdgeInsets.only(bottom: 140),
                  onFieldSubmitted: (_) => _submit(),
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
                      child: FilledButton(
                        onPressed: _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.deepGold,
                          minimumSize: const Size(0, 48),
                        ),
                        child: Text(
                          'Submit enquiry',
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
