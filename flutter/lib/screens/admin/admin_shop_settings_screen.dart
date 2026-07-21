import 'package:flutter/material.dart';

import '../../models/shop_settings.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_page_scaffold.dart';

/// Admin: turn online ordering on/off.
class AdminShopSettingsScreen extends StatefulWidget {
  const AdminShopSettingsScreen({super.key});

  @override
  State<AdminShopSettingsScreen> createState() =>
      _AdminShopSettingsScreenState();
}

class _AdminShopSettingsScreenState extends State<AdminShopSettingsScreen> {
  final _service = ProductService();
  bool _saving = false;

  Future<void> _setOnline(bool online) async {
    setState(() => _saving = true);
    try {
      await _service.setOnlineMode(online);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            online
                ? 'Online mode ON — customers can place orders'
                : 'Online mode OFF — customers submit interest forms',
          ),
        ),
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
      title: 'Online mode',
      body: StreamBuilder<ShopSettings>(
        stream: _service.watchShopSettings(),
        builder: (context, snap) {
          final settings = snap.data ?? ShopSettings.defaults();
          final online = settings.onlineMode;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Online mode',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        online
                            ? 'ON — Place order / Buy now'
                            : 'OFF — Collect interest details only',
                      ),
                      value: online,
                      activeThumbColor: AppColors.deepGold,
                      onChanged: _saving ? null : _setOnline,
                    ),
                    if (_saving)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                online
                    ? 'Customers can place orders from the cart. You receive order emails as usual.'
                    : 'Customers cannot place orders. They fill a short form; you get an email with their details and interested products. They see: “Thanks for your interest — our sales team will contact you shortly.”',
                style: const TextStyle(
                  color: Colors.black54,
                  height: 1.4,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
