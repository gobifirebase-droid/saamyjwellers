import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/customer_form_chrome.dart';
import 'package:sammy_jewellers/core/widgets/keyboard_aware_dialog_shell.dart';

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
                  title: 'Delivery details',
                  subtitle: 'We’ll prepare your order for store pickup',
                ),
                const SizedBox(height: 10),
                const CustomerFormBanner(
                  icon: Icons.storefront_outlined,
                  message:
                      'Pay at store — settle when you visit. No online payment.',
                ),
                const SizedBox(height: 12),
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
                  controller: _addressCtrl,
                  minLines: 2,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  scrollPadding: const EdgeInsets.only(bottom: 140),
                  decoration: customerFormDecoration(
                    label: 'Delivery address *',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter address';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _cityCtrl,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        scrollPadding: const EdgeInsets.only(bottom: 120),
                        decoration: customerFormDecoration(label: 'City *'),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Enter city';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _pincodeCtrl,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        scrollPadding: const EdgeInsets.only(bottom: 120),
                        onFieldSubmitted: (_) => _submit(),
                        decoration:
                            customerFormDecoration(label: 'Pincode *'),
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.isEmpty) return 'Required';
                          if (!RegExp(r'^\d{6}$').hasMatch(t)) {
                            return '6 digits';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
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
                          'Place order',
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
