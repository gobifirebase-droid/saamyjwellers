import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';
import 'package:sj_app/state/auth_controller.dart';

class AdminRatesScreen extends StatefulWidget {
  const AdminRatesScreen({super.key});

  @override
  State<AdminRatesScreen> createState() => _AdminRatesScreenState();
}

class _AdminRatesScreenState extends State<AdminRatesScreen> {
  late final RateRepository _repo;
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
    _repo = context.read<RateRepository>();
    _load();
  }

  /// Plain number text without forced decimal round-off.
  static String _rateText(double value) {
    if (value.isNaN || value.isInfinite) return '';
    if (value == value.truncateToDouble()) return value.toInt().toString();
    var s = value.toString();
    if (s.contains('e') || s.contains('E')) {
      s = value.toStringAsFixed(12);
    }
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Future<void> _load() async {
    try {
      final rates = await _repo.getRates();
      _gold24Ctrl.text = _rateText(
        rates.gold24kPerGram > 0 ? rates.gold24kPerGram : rates.gold22kPerGram * 24 / 22,
      );
      _gold22Ctrl.text = _rateText(rates.gold22kPerGram);
      _gold18Ctrl.text = _rateText(rates.gold18kPerGram);
      _silverCtrl.text = _rateText(rates.silverPerGram);
      _updatedAt = rates.updatedAt;
    } catch (_) {
      // Leave controllers empty when rates are unavailable.
    }
    if (mounted) setState(() => _loading = false);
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
      final g18Text = _gold18Ctrl.text.trim();
      final g18 = g18Text.isEmpty ? 0.0 : double.parse(g18Text);
      final rates = MetalRates(
        gold24kPerGram: double.parse(_gold24Ctrl.text.trim()),
        gold22kPerGram: double.parse(_gold22Ctrl.text.trim()),
        gold18kPerGram: g18,
        silverPerGram: double.parse(_silverCtrl.text.trim()),
        updatedAt: DateTime.now(),
      );
      final admin = context.read<AuthController>().user;
      final updatedBy = admin?.username.isNotEmpty == true ? admin!.username : (admin?.name ?? 'admin');
      await _repo.updateRates(rates, updatedBy: updatedBy);
      _updatedAt = rates.updatedAt;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Live rates saved.')),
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
                          colors: [Color(0xFF7A6210), AppColors.deepGold, AppColors.richGold],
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
                            'Enter live rates',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Enter 24ct and 22ct separately — rates are not auto-calculated.',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Catalog prices update from these rates right away. Stored product prices refresh in the background.',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _gold24Ctrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Gold 24ct (₹ per gram) *',
                        helperText: 'Enter today’s 24 carat rate',
                        prefixIcon: Icon(Icons.workspace_premium_outlined),
                      ),
                      validator: _positive,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _gold22Ctrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Gold 22ct (₹ per gram) *',
                        helperText: 'Enter today’s 22 carat rate',
                        prefixIcon: Icon(Icons.workspace_premium_outlined),
                      ),
                      validator: _positive,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _gold18Ctrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Gold 18ct (₹ per gram)',
                        helperText: 'Optional — enter only if you sell 18ct',
                        prefixIcon: Icon(Icons.workspace_premium_outlined),
                      ),
                      validator: _optionalPositive,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _silverCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Silver (₹ per gram) *',
                        prefixIcon: Icon(Icons.circle_outlined),
                      ),
                      validator: _positive,
                    ),
                    if (_updatedAt != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Last updated: ${fmt.format(_updatedAt!)}',
                        style: const TextStyle(color: Colors.black54, fontSize: 12),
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

  String? _optionalPositive(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final n = double.tryParse(t);
    if (n == null || n < 0) return 'Enter a valid rate';
    return null;
  }
}
