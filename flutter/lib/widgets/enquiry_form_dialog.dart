import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/shop_settings.dart';
import '../theme/app_theme.dart';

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
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        'Enquiry submitted',
        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
      ),
      content: Text(
        'Your enquiry form is submitted.\n'
        'Our sales team will contact you shortly!\n\n'
        'To get more details, contact the shop:\n'
        'Email: ${settings.storeContactEmail}\n'
        'Phone: ${settings.storeContactPhone}',
        style: const TextStyle(height: 1.45),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
          child: const Text('OK'),
        ),
      ],
    ),
  );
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
    return AlertDialog(
      title: Text(
        'Enquiry form',
        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.productLabel.isEmpty
                    ? 'Share your details and our team will contact you.'
                    : 'Enquiry for ${widget.productLabel}. Share your details and our team will contact you.',
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.black54,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Name *',
                  isDense: true,
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _mobileCtrl,
                decoration: const InputDecoration(
                  labelText: 'Mobile *',
                  isDense: true,
                ),
                keyboardType: TextInputType.phone,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter mobile number'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  isDense: true,
                ),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _cityCtrl,
                decoration: const InputDecoration(
                  labelText: 'City *',
                  isDense: true,
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter city' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  isDense: true,
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
          child: const Text('Submit enquiry'),
        ),
      ],
    );
  }
}
