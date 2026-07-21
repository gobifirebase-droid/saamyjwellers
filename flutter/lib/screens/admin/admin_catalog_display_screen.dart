import 'package:flutter/material.dart';

import '../../models/catalog_display_settings.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_page_scaffold.dart';

/// Admin: choose which product fields appear on catalog cards.
class AdminCatalogDisplayScreen extends StatefulWidget {
  const AdminCatalogDisplayScreen({super.key});

  @override
  State<AdminCatalogDisplayScreen> createState() =>
      _AdminCatalogDisplayScreenState();
}

class _AdminCatalogDisplayScreenState extends State<AdminCatalogDisplayScreen> {
  final _service = ProductService();
  CatalogDisplaySettings? _draft;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await _service.getCatalogDisplaySettings();
      if (!mounted) return;
      setState(() {
        _draft = settings;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _draft = CatalogDisplaySettings.defaults();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving) return;
    setState(() => _saving = true);
    try {
      await _service.saveCatalogDisplaySettings(draft);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catalog display saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggle(String key, bool value) {
    final draft = _draft;
    if (draft == null) return;
    setState(() => _draft = draft.copyWithField(key, value));
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;

    return AdminPageScaffold(
      title: 'Catalog display',
      actions: [
        TextButton(
          onPressed: _saving || draft == null ? null : _save,
          child: Text(
            _saving ? 'Saving…' : 'Save',
            style: const TextStyle(
              color: Colors.white,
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
                const Text(
                  'Select fields to show on each product card in the catalog. '
                  'Card height adjusts to the number of selected labels.',
                  style: TextStyle(color: Colors.black54, height: 1.35),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Loaded defaults (could not read saved settings): $_error',
                    style: TextStyle(color: Colors.orange.shade800, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    children: [
                      for (final key in CatalogDisplaySettings.orderedKeys)
                        SwitchListTile.adaptive(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          dense: true,
                          title: Text(
                            CatalogDisplaySettings.labels[key] ?? key,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            _subtitleFor(key),
                            style: const TextStyle(fontSize: 11),
                          ),
                          value: draft?.isVisible(key) ?? false,
                          activeThumbColor: AppColors.deepGold,
                          onChanged: draft == null
                              ? null
                              : (v) => _toggle(key, v),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${draft?.visibleCount ?? 0} of '
                  '${CatalogDisplaySettings.orderedKeys.length} fields selected',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.deepGold,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving || draft == null ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepGold,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: Text(_saving ? 'Saving…' : 'Save changes'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: draft == null
                      ? null
                      : () => setState(
                            () => _draft = CatalogDisplaySettings.defaults(),
                          ),
                  child: const Text('Reset to defaults'),
                ),
              ],
            ),
    );
  }

  String _subtitleFor(String key) {
    switch (key) {
      case CatalogDisplaySettings.total:
        return 'Live total with per-card 916 / 24ct switch';
      case CatalogDisplaySettings.forAudience:
        return 'Men / Women / Both / Kids';
      case CatalogDisplaySettings.productId:
        return 'SJ product code';
      default:
        return 'From product document';
    }
  }
}
