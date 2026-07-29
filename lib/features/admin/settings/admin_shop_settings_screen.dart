import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/repositories/product_repository.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';

/// Admin: online mode + home landing category + EmailJS notify + contact.
class AdminShopSettingsScreen extends StatefulWidget {
  const AdminShopSettingsScreen({super.key});

  @override
  State<AdminShopSettingsScreen> createState() => _AdminShopSettingsScreenState();
}

class _AdminShopSettingsScreenState extends State<AdminShopSettingsScreen> {
  late final ShopSettingsRepository _repo;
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
  String _homeDefaultCategory = ShopSettings.defaultHomeCategory;

  @override
  void initState() {
    super.initState();
    _repo = context.read<ShopSettingsRepository>();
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
      final cats = ProductCatalog.adminCategories;
      final home = s.effectiveHomeDefaultCategory;
      setState(() {
        _onlineMode = s.onlineMode;
        _allowProductBuyOverride = s.allowProductBuyOverride;
        _homeDefaultCategory =
            cats.contains(home) ? home : ShopSettings.defaultHomeCategory;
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
          homeDefaultCategory: _homeDefaultCategory,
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                _StatusHero(
                  online: _onlineMode,
                  homeCategory: _homeDefaultCategory,
                ),
                const SizedBox(height: 16),
                _SettingsSection(
                  icon: Icons.storefront_outlined,
                  title: 'Store mode',
                  subtitle: 'How customers buy or enquire in the app',
                  child: Column(
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Accept online orders',
                          style: GoogleFonts.lato(fontWeight: FontWeight.w800),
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
                        title: Text(
                          'Apply product Buy / Enquire override',
                          style: GoogleFonts.lato(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          _allowProductBuyOverride
                              ? 'ON — catalog uses each product’s Buy / Enquire flag'
                              : (_onlineMode
                                  ? 'OFF — all products Buy; product Enquire flags ignored'
                                  : 'OFF — all products Enquire; product Buy flags ignored'),
                        ),
                        value: _allowProductBuyOverride,
                        activeThumbColor: AppColors.deepGold,
                        onChanged: _saving
                            ? null
                            : (v) =>
                                setState(() => _allowProductBuyOverride = v),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _onlineMode
                            ? 'To force some items to Enquire while online: turn override ON, then set those products to Enquire.'
                            : 'To allow some items to Buy while offline: turn override ON, then mark those products Buy.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SettingsSection(
                  icon: Icons.home_outlined,
                  title: 'Home landing category',
                  subtitle:
                      'Shown when the app opens the catalogue the first time',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        key: ValueKey('home-cat-$_homeDefaultCategory'),
                        initialValue: ProductCatalog.adminCategories
                                .contains(_homeDefaultCategory)
                            ? _homeDefaultCategory
                            : ShopSettings.defaultHomeCategory,
                        decoration: const InputDecoration(
                          labelText: 'Default category',
                          isDense: true,
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        items: ProductCatalog.adminCategories
                            .map(
                              (c) => DropdownMenuItem(
                                value: c,
                                child: Text(c),
                              ),
                            )
                            .toList(),
                        onChanged: _saving
                            ? null
                            : (v) {
                                if (v == null) return;
                                setState(() => _homeDefaultCategory = v);
                              },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'If unset, customers land on ${ShopSettings.defaultHomeCategory}. '
                        'They can still tap other category chips anytime.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SettingsSection(
                  icon: Icons.mail_outline,
                  title: 'Notify emails',
                  subtitle: 'Separate inboxes for enquiries vs orders',
                  child: Column(
                    children: [
                      TextField(
                        controller: _enquiryEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        minLines: 1,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Enquiry notify emails',
                          hintText: 'enquiry@shop.com, sales@shop.com',
                          helperText: 'Product interest / enquire form',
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
                          helperText: 'Online cart + in-store orders (+ day close)',
                          helperMaxLines: 2,
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SettingsSection(
                  icon: Icons.call_outlined,
                  title: 'Customer-facing contact',
                  subtitle: 'Shown after enquiry submit and in About / Contact',
                  child: Column(
                    children: [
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
                const SizedBox(height: 14),
                _SettingsSection(
                  icon: Icons.vpn_key_outlined,
                  title: 'EmailJS',
                  subtitle: 'Shop notification delivery',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Template uses {{email}}, {{subject}}, {{content}}. '
                        'Private key needed when Use Private Key is ON.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 12),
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
                            onPressed: () => setState(
                              () => _obscurePrivateKey = !_obscurePrivateKey,
                            ),
                            icon: Icon(
                              _obscurePrivateKey
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepGold,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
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
                      : Text(
                          'Save settings',
                          style: GoogleFonts.cinzel(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}

class _StatusHero extends StatelessWidget {
  const _StatusHero({
    required this.online,
    required this.homeCategory,
  });

  final bool online;
  final String homeCategory;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppColors.headerGradient,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Saamy Jewellers',
            style: GoogleFonts.cinzel(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 18,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Store control',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeroChip(
                icon: online ? Icons.shopping_bag : Icons.support_agent,
                label: online ? 'Online orders' : 'Enquire mode',
              ),
              _HeroChip(
                icon: Icons.category_outlined,
                label: 'Home · $homeCategory',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: adminPanelDecoration(radius: 16),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.softGoldBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Icon(icon, color: AppColors.deepGold, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.cinzel(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.charcoal,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.black.withValues(alpha: 0.55),
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
