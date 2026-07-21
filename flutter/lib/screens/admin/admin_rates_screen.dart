import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_page_scaffold.dart';

class AdminRatesScreen extends StatefulWidget {
  const AdminRatesScreen({super.key});

  @override
  State<AdminRatesScreen> createState() => _AdminRatesScreenState();
}

class _AdminRatesScreenState extends State<AdminRatesScreen> {
  final _service = ProductService();
  final _gold24Ctrl = TextEditingController();
  final _gold22Ctrl = TextEditingController();
  final _gold18Ctrl = TextEditingController();
  final _silverCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rates = await _service.getRates();
    final g24 = rates.gold24kPerGram > 0
        ? rates.gold24kPerGram
        : rates.gold22kPerGram * 24 / 22;
    _gold24Ctrl.text = g24.toStringAsFixed(0);
    _applyFrom24k(g24);
    _silverCtrl.text = rates.silverPerGram.toStringAsFixed(0);
    _updatedAt = rates.updatedAt;
    if (mounted) setState(() => _loading = false);
  }

  void _applyFrom24k(double g24) {
    _gold22Ctrl.text = (g24 * 22 / 24).toStringAsFixed(2);
    _gold18Ctrl.text = (g24 * 18 / 24).toStringAsFixed(2);
  }

  void _on24kChanged(String value) {
    final g24 = double.tryParse(value);
    if (g24 == null || g24 <= 0) return;
    setState(() => _applyFrom24k(g24));
  }

  @override
  void dispose() {
    _gold24Ctrl.dispose();
    _gold22Ctrl.dispose();
    _gold18Ctrl.dispose();
    _silverCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final rates = MetalRates.from24k(
        gold24kPerGram: double.parse(_gold24Ctrl.text),
        silverPerGram: double.parse(_silverCtrl.text),
        updatedAt: DateTime.now(),
      );
      final admin = context.read<AuthController>().user;
      final updatedBy = admin?.username.isNotEmpty == true
          ? admin!.username
          : (admin?.name ?? 'admin');
      await _service.updateRates(rates, updatedBy: updatedBy);
      _updatedAt = rates.updatedAt;
      _applyFrom24k(rates.gold24kPerGram);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Live rates saved. All product prices recalculated.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM yyyy, hh:mm a');

    return AdminPageScaffold(
      title: 'Live Gold & Silver Rates',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF7A6210),
                            AppColors.deepGold,
                            AppColors.richGold,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.gold.withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enter 24ct rate',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '22ct = 24ct × 22/24 · 18ct = 24ct × 18/24',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Saving recalculates every product price.',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _gold24Ctrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Gold 24ct (₹ per gram)',
                        helperText: 'Enter today’s 24 carat rate',
                        prefixIcon: Icon(Icons.workspace_premium_outlined),
                      ),
                      onChanged: _on24kChanged,
                      validator: _positive,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _gold22Ctrl,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Gold 22ct (calculated)',
                        helperText: 'Auto: 24ct × 22/24',
                        prefixIcon: Icon(Icons.lock_outline),
                        filled: true,
                        fillColor: AppColors.softGoldBg,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _gold18Ctrl,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Gold 18ct (calculated)',
                        helperText: 'Auto: 24ct × 18/24',
                        prefixIcon: Icon(Icons.lock_outline),
                        filled: true,
                        fillColor: AppColors.softGoldBg,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _silverCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Silver (₹ per gram)',
                        prefixIcon: Icon(Icons.circle_outlined),
                      ),
                      validator: _positive,
                    ),
                    if (_updatedAt != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Last updated: ${fmt.format(_updatedAt!)}',
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save live rates'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  String? _positive(String? v) {
    final n = double.tryParse(v ?? '');
    if (n == null || n <= 0) return 'Enter a valid rate';
    return null;
  }
}
