import 'package:flutter/material.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';
import 'package:sammy_jewellers/data/models/shop_settings.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';

/// Admin: online mode + EmailJS notify + customer-facing contact.
class AdminShopSettingsScreen extends StatefulWidget {
  const AdminShopSettingsScreen({super.key});

  @override
  State<AdminShopSettingsScreen> createState() => _AdminShopSettingsScreenState();
}

class _AdminShopSettingsScreenState extends State<AdminShopSettingsScreen> {
  final _repo = ShopSettingsRepository();
  final _enquiryEmailCtrl = TextEditingController();
  final _orderEmailCtrl = TextEditingController();
  final _contactEmailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailJsServiceCtrl = TextEditingController();
  final _emailJsTemplateCtrl = TextEditingController();
  final _emailJsPublicKeyCtrl = TextEditingController();
  final _emailJsPrivateKeyCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _onlineMode = true;
  bool _allowProductBuyOverride = false;
  bool _obscurePrivateKey = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _enquiryEmailCtrl.dispose();
    _orderEmailCtrl.dispose();
    _contactEmailCtrl.dispose();
    _phoneCtrl.dispose();
    _emailJsServiceCtrl.dispose();
    _emailJsTemplateCtrl.dispose();
    _emailJsPublicKeyCtrl.dispose();
    _emailJsPrivateKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await _repo.get();
      if (!mounted) return;
      setState(() {
        _onlineMode = s.onlineMode;
        _allowProductBuyOverride = s.allowProductBuyOverride;
        _enquiryEmailCtrl.text = s.enquiryNotifyEmail;
        _orderEmailCtrl.text = s.orderNotifyEmail;
        _contactEmailCtrl.text = s.storeContactEmail;
        _phoneCtrl.text = s.storeContactPhone;
        _emailJsServiceCtrl.text = s.emailJsServiceId;
        _emailJsTemplateCtrl.text = s.emailJsTemplateId;
        _emailJsPublicKeyCtrl.text = s.emailJsPublicKey;
        _emailJsPrivateKeyCtrl.text = s.emailJsPrivateKey;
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
    final enquiryErr = ShopSettings.validateEmailListField(
      _enquiryEmailCtrl.text,
      label: 'enquiry notify',
    );
    if (enquiryErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(enquiryErr)));
      return;
    }
    final orderErr = ShopSettings.validateEmailListField(
      _orderEmailCtrl.text,
      label: 'order notify',
    );
    if (orderErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(orderErr)));
      return;
    }

    final contact = _contactEmailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (contact.isEmpty || !ShopSettings.isValidEmail(contact)) {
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
      await _repo.save(
        ShopSettings(
          onlineMode: _onlineMode,
          allowProductBuyOverride: _allowProductBuyOverride,
          enquiryNotifyEmail: _enquiryEmailCtrl.text,
          orderNotifyEmail: _orderEmailCtrl.text,
          storeContactEmail: contact,
          storeContactPhone: phone,
          emailJsServiceId: _emailJsServiceCtrl.text,
          emailJsTemplateId: _emailJsTemplateCtrl.text,
          emailJsPublicKey: _emailJsPublicKeyCtrl.text,
          emailJsPrivateKey: _emailJsPrivateKeyCtrl.text,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Store control settings saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Store control',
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
                    side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Accept online orders',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            _onlineMode
                                ? 'ON — store default is Buy for every product'
                                : 'OFF — store default is Enquire for every product',
                          ),
                          value: _onlineMode,
                          activeThumbColor: AppColors.deepGold,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _onlineMode = v),
                        ),
                        const Divider(height: 20),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Apply product Buy / Enquire override',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            _allowProductBuyOverride
                                ? 'ON — catalog uses each product’s Buy / Enquire flag '
                                    '(even while the store is online)'
                                : (_onlineMode
                                    ? 'OFF — all products Buy; product Enquire flags are ignored'
                                    : 'OFF — all products Enquire; product Buy flags are ignored'),
                          ),
                          value: _allowProductBuyOverride,
                          activeThumbColor: AppColors.deepGold,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _allowProductBuyOverride = v),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _onlineMode
                              ? 'To force some items to Enquire while the store is online: '
                                  'turn override ON, then set those products to Enquire in Admin Products.'
                              : 'To allow some items to Buy while the store is offline: '
                                  'turn override ON, then mark those products Buy in Admin Products.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: Colors.black.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Email config',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Separate inboxes for enquiries vs orders. '
                        'Enter multiple addresses separated by comma, semicolon, or new line.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _enquiryEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        minLines: 1,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Enquiry notify emails',
                          hintText: 'enquiry@shop.com, sales@shop.com',
                          helperText: 'Product interest / enquire form notifications',
                          helperMaxLines: 2,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _orderEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        minLines: 1,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Order notify emails',
                          hintText: 'orders@shop.com, counter@shop.com',
                          helperText: 'Online cart orders + in-store orders (+ day close)',
                          helperMaxLines: 2,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'EmailJS (shop notifications)',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Template uses {{email}}, {{subject}}, {{content}}. Multi-email OK. '
                        'Private key needed when Use Private Key is ON. Origin localhost for mobile.',
                        style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _emailJsServiceCtrl,
                        decoration: const InputDecoration(
                          labelText: 'EmailJS Service ID',
                          hintText: 'service_xxxxxxx',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailJsTemplateCtrl,
                        decoration: const InputDecoration(
                          labelText: 'EmailJS Template ID',
                          hintText: 'template_xxxxxxx',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailJsPublicKeyCtrl,
                        decoration: const InputDecoration(
                          labelText: 'EmailJS Public Key',
                          hintText: 'Your public key',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailJsPrivateKeyCtrl,
                        obscureText: _obscurePrivateKey,
                        decoration: InputDecoration(
                          labelText: 'EmailJS Private Key (optional)',
                          hintText: 'Required if Use Private Key is ON',
                          isDense: true,
                          suffixIcon: IconButton(
                            tooltip: _obscurePrivateKey ? 'Show' : 'Hide',
                            onPressed: () =>
                                setState(() => _obscurePrivateKey = !_obscurePrivateKey),
                            icon: Icon(
                              _obscurePrivateKey
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Customer-facing contact',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Shown to customers after enquiry submit and in About / Contact.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _contactEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Store contact email',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Store contact phone',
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
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Save settings'),
                ),
                const SizedBox(height: 12),
                Text(
                  _allowProductBuyOverride
                      ? 'Product override is ON — each product’s Buy / Enquire flag controls the catalog '
                          '(works while the store is online or offline).'
                      : (_onlineMode
                          ? 'Store is online — all products Buy unless you turn product override ON.'
                          : 'Store is offline — all products Enquire unless you turn product override ON.'),
                  style: const TextStyle(color: Colors.black54, height: 1.4),
                ),
              ],
            ),
    );
  }
}
