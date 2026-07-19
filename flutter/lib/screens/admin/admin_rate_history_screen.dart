import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';

enum _DateRangeFilter { all, lastWeek, lastMonth }

enum _RateOp { any, eq, gt, gte, lt, lte }

extension on _RateOp {
  String get label => switch (this) {
        _RateOp.any => 'Any',
        _RateOp.eq => '=',
        _RateOp.gt => '>',
        _RateOp.gte => '≥',
        _RateOp.lt => '<',
        _RateOp.lte => '≤',
      };

  bool matches(double actual, double target) => switch (this) {
        _RateOp.any => true,
        _RateOp.eq => (actual - target).abs() < 0.01,
        _RateOp.gt => actual > target,
        _RateOp.gte => actual >= target,
        _RateOp.lt => actual < target,
        _RateOp.lte => actual <= target,
      };
}

class AdminRateHistoryScreen extends StatefulWidget {
  const AdminRateHistoryScreen({super.key});

  @override
  State<AdminRateHistoryScreen> createState() => _AdminRateHistoryScreenState();
}

class _AdminRateHistoryScreenState extends State<AdminRateHistoryScreen> {
  final _service = ProductService();
  final _rateValueCtrl = TextEditingController();
  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

  _DateRangeFilter _dateFilter = _DateRangeFilter.all;
  _RateOp _rateOp = _RateOp.any;
  DateTimeRange? _customRange;

  @override
  void dispose() {
    _rateValueCtrl.dispose();
    super.dispose();
  }

  List<MetalRatesHistoryEntry> _applyFilters(
    List<MetalRatesHistoryEntry> all,
  ) {
    final now = DateTime.now();
    final rateTarget = double.tryParse(_rateValueCtrl.text.trim());

    return all.where((entry) {
      final at = entry.rates.updatedAt;
      final day = DateTime(at.year, at.month, at.day);

      switch (_dateFilter) {
        case _DateRangeFilter.all:
          break;
        case _DateRangeFilter.lastWeek:
          final from = now.subtract(const Duration(days: 7));
          if (at.isBefore(from)) return false;
        case _DateRangeFilter.lastMonth:
          final from = now.subtract(const Duration(days: 30));
          if (at.isBefore(from)) return false;
      }

      if (_customRange != null) {
        final start = DateTime(
          _customRange!.start.year,
          _customRange!.start.month,
          _customRange!.start.day,
        );
        final end = DateTime(
          _customRange!.end.year,
          _customRange!.end.month,
          _customRange!.end.day,
          23,
          59,
          59,
        );
        if (day.isBefore(start) || at.isAfter(end)) return false;
      }

      if (_rateOp != _RateOp.any) {
        if (rateTarget == null) return true;
        final g24 = entry.rates.gold24kPerGram > 0
            ? entry.rates.gold24kPerGram
            : entry.rates.gold22kPerGram * 24 / 22;
        if (!_rateOp.matches(g24, rateTarget)) return false;
      }

      return true;
    }).toList();
  }

  Future<void> _pickCustomDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 30)),
            end: now,
          ),
    );
    if (picked == null) return;
    setState(() {
      _customRange = picked;
      _dateFilter = _DateRangeFilter.all;
    });
  }

  void _clearFilters() {
    setState(() {
      _dateFilter = _DateRangeFilter.all;
      _rateOp = _RateOp.any;
      _customRange = null;
      _rateValueCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Gold rate history'),
        actions: [
          TextButton(
            onPressed: _clearFilters,
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.softGoldBg,
              AppColors.cream,
              AppColors.ivory,
            ],
          ),
        ),
        child: Column(
          children: [
            _FiltersBar(
              dateFilter: _dateFilter,
              rateOp: _rateOp,
              rateValueCtrl: _rateValueCtrl,
              customRange: _customRange,
              onDateFilter: (v) => setState(() {
                _dateFilter = v;
                if (v != _DateRangeFilter.all) _customRange = null;
              }),
              onRateOp: (v) => setState(() => _rateOp = v),
              onRateChanged: (_) => setState(() {}),
              onPickDates: _pickCustomDates,
              onClearCustomDates: () => setState(() => _customRange = null),
            ),
            Expanded(
              child: StreamBuilder<List<MetalRatesHistoryEntry>>(
                stream: _service.watchRateHistory(limit: 200),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Could not load history: ${snap.error}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final all = snap.data!;
                  final history = _applyFilters(all);

                  if (all.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.history,
                              size: 48,
                              color: AppColors.deepGold.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No rate history yet',
                              style: GoogleFonts.cinzel(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Save live rates from the admin panel to start keeping history.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (history.isEmpty) {
                    return const Center(
                      child: Text(
                        'No entries match these filters.',
                        style: TextStyle(color: Colors.black54),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    itemCount: history.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            '${history.length} of ${all.length} snapshot${all.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 13,
                            ),
                          ),
                        );
                      }
                      final i = index - 1;
                      return _HistoryTile(
                        entry: history[i],
                        isLatest: i == 0 &&
                            _dateFilter == _DateRangeFilter.all &&
                            _rateOp == _RateOp.any &&
                            _customRange == null,
                        currency: _currency,
                        dateFmt: _dateFmt,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FiltersBar extends StatelessWidget {
  const _FiltersBar({
    required this.dateFilter,
    required this.rateOp,
    required this.rateValueCtrl,
    required this.customRange,
    required this.onDateFilter,
    required this.onRateOp,
    required this.onRateChanged,
    required this.onPickDates,
    required this.onClearCustomDates,
  });

  final _DateRangeFilter dateFilter;
  final _RateOp rateOp;
  final TextEditingController rateValueCtrl;
  final DateTimeRange? customRange;
  final ValueChanged<_DateRangeFilter> onDateFilter;
  final ValueChanged<_RateOp> onRateOp;
  final ValueChanged<String> onRateChanged;
  final VoidCallback onPickDates;
  final VoidCallback onClearCustomDates;

  @override
  Widget build(BuildContext context) {
    final rangeLabel = customRange == null
        ? null
        : '${DateFormat('dd MMM').format(customRange!.start)} – ${DateFormat('dd MMM yyyy').format(customRange!.end)}';

    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Date',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected:
                      dateFilter == _DateRangeFilter.all && customRange == null,
                  onSelected: (_) {
                    onClearCustomDates();
                    onDateFilter(_DateRangeFilter.all);
                  },
                ),
                ChoiceChip(
                  label: const Text('Last week'),
                  selected: dateFilter == _DateRangeFilter.lastWeek,
                  onSelected: (_) => onDateFilter(_DateRangeFilter.lastWeek),
                ),
                ChoiceChip(
                  label: const Text('Last month'),
                  selected: dateFilter == _DateRangeFilter.lastMonth,
                  onSelected: (_) => onDateFilter(_DateRangeFilter.lastMonth),
                ),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 16),
                  label: Text(rangeLabel ?? 'Custom dates'),
                  onPressed: onPickDates,
                ),
                if (customRange != null)
                  ActionChip(
                    label: const Text('Clear dates'),
                    onPressed: onClearCustomDates,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '24ct rate filter',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                SizedBox(
                  width: 88,
                  child: DropdownButtonFormField<_RateOp>(
                    key: ValueKey(rateOp),
                    initialValue: rateOp,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    items: _RateOp.values
                        .map(
                          (op) => DropdownMenuItem(
                            value: op,
                            child: Text(op.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) onRateOp(v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: rateValueCtrl,
                    enabled: rateOp != _RateOp.any,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: onRateChanged,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '₹ per gram',
                      prefixText: '₹ ',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.entry,
    required this.isLatest,
    required this.currency,
    required this.dateFmt,
  });

  final MetalRatesHistoryEntry entry;
  final bool isLatest;
  final NumberFormat currency;
  final DateFormat dateFmt;

  @override
  Widget build(BuildContext context) {
    final r = entry.rates;
    final g24 = r.gold24kPerGram > 0
        ? r.gold24kPerGram
        : r.gold22kPerGram * 24 / 22;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    dateFmt.format(r.updatedAt),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (isLatest)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.deepGold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Latest',
                      style: TextStyle(
                        color: AppColors.deepGold,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
            if (entry.updatedBy.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'By ${entry.updatedBy}',
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _RateChip(label: '24ct', value: currency.format(g24)),
                _RateChip(
                  label: '22ct',
                  value: currency.format(r.gold22kPerGram),
                ),
                _RateChip(
                  label: '18ct',
                  value: currency.format(r.gold18kPerGram),
                ),
                _RateChip(
                  label: 'Silver',
                  value: currency.format(r.silverPerGram),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RateChip extends StatelessWidget {
  const _RateChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.softGoldBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.black54,
              ),
            ),
            TextSpan(
              text: '$value/g',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.charcoal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
