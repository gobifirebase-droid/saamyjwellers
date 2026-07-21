import 'package:flutter/material.dart';

import '../../models/shop_settings.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_page_scaffold.dart';

/// Admin: online mode + store contact / enquiry email settings.
class AdminShopSettingsScreen extends StatefulWidget {
  const AdminShopSettingsScreen({super.key});

  @override
  State<AdminShopSettingsScreen> createState() =>
      _AdminShopSettingsScreenState();
}

class _AdminShopSettingsScreenState extends State<AdminShopSettingsScreen> {
  final _service = ProductService();
  final _notifyEmailCtrl = TextEditingController();
  final _contactEmailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _onlineMode = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notifyEmailCtrl.dispose();
    _contactEmailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await _service.getShopSettings();
      if (!mounted) return;
      setState(() {
        _onlineMode = s.onlineMode;
        _notifyEmailCtrl.text = s.enquiryNotifyEmail;
        _contactEmailCtrl.text = s.storeContactEmail;
        _phoneCtrl.text = s.storeContactPhone;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load settings: $e')),
      );
    }
  }

  Future<void> _save() async {
    final notify = _notifyEmailCtrl.text.trim();
    final contact = _contactEmailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (notify.isEmpty || !notify.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid enquiry / order email')),
      );
      return;
    }
    if (contact.isEmpty || !contact.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid store contact email')),
      );
      return;
    }
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter store contact phone')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await _service.saveShopSettings(
        ShopSettings(
          onlineMode: _onlineMode,
          enquiryNotifyEmail: notify,
          storeContactEmail: contact,
          storeContactPhone: phone,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shop settings saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Shop settings',
      actions: [
        TextButton(
          onPressed: _saving || _loading ? null : _save,
          child: Text(
            'Save',
            style: TextStyle(
              color: Colors.white.withValues(alpha: _saving ? 0.5 : 1),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: AppColors.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Online mode',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        _onlineMode
                            ? 'ON — customers can Add / Buy / place orders'
                            : 'OFF — product cards show Enquire only',
                      ),
                      value: _onlineMode,
                      activeThumbColor: AppColors.deepGold,
                      onChanged: _saving
                          ? null
                          : (v) => setState(() => _onlineMode = v),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Contact & email',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Used for enquiry / order emails and customer-facing contact details.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _notifyEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email for enquiry / order confirmation',
                          hintText: ShopSettings.defaultEnquiryNotifyEmail,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _contactEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email for store contact',
                          hintText: ShopSettings.defaultStoreContactEmail,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone to contact store',
                          hintText: ShopSettings.defaultStoreContactPhone,
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepGold,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save settings'),
                ),
                const SizedBox(height: 12),
                Text(
                  _onlineMode
                      ? 'Customers can place orders from the cart. Order emails go to the enquiry/order email above.'
                      : 'Customers see only Enquire on product cards. After submit they are shown store contact email and phone.',
                  style: const TextStyle(
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
              ],
            ),
    );
  }
}
