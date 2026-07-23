import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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
    return AlertDialog(
      title: Text(
        'Your details',
        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Online ordering is currently off. Leave your details and we will contact you about the products in your cart.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.black54,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Enter your name' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile number *',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return 'Enter mobile number';
                  if (t.length < 10) return 'Enter a valid mobile number';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _cityCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'City *',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Enter city' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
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
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Submit'),
        ),
      ],
    );
  }
}
