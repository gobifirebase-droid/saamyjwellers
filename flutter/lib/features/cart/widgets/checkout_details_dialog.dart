import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';

/// Delivery details collected before placing an online (pay-at-store) order.
class CheckoutDetails {
  const CheckoutDetails({
    required this.address,
    required this.mobile,
    required this.city,
    required this.pincode,
  });

  final String address;
  final String mobile;
  final String city;
  final String pincode;
}

Future<CheckoutDetails?> showCheckoutDetailsDialog({
  required BuildContext context,
  required String defaultMobile,
}) {
  return showDialog<CheckoutDetails>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _CheckoutDetailsDialog(defaultMobile: defaultMobile),
  );
}

class _CheckoutDetailsDialog extends StatefulWidget {
  const _CheckoutDetailsDialog({required this.defaultMobile});

  final String defaultMobile;

  @override
  State<_CheckoutDetailsDialog> createState() => _CheckoutDetailsDialogState();
}

class _CheckoutDetailsDialogState extends State<_CheckoutDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _pincodeCtrl;

  @override
  void initState() {
    super.initState();
    _mobileCtrl = TextEditingController(text: widget.defaultMobile);
    _addressCtrl = TextEditingController();
    _cityCtrl = TextEditingController();
    _pincodeCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _pincodeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      CheckoutDetails(
        address: _addressCtrl.text.trim(),
        mobile: _mobileCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Delivery details',
        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softGoldBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.storefront_outlined,
                      color: AppColors.deepGold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Payment: Pay at store\n'
                        'No online payment — settle when you visit.',
                        style: GoogleFonts.cinzel(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.charcoal,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressCtrl,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Delivery / contact address *',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter address';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'City *',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter city';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pincodeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Pincode *',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return 'Enter pincode';
                  if (!RegExp(r'^\d{6}$').hasMatch(t)) {
                    return 'Enter a valid 6-digit pincode';
                  }
                  return null;
                },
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
          child: const Text('Place order'),
        ),
      ],
    );
  }
}
