import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';

enum _DateRangeFilter { all, lastWeek, lastMonth }

enum _CaratFilter { all, ct24, ct22, ct18, silver }

extension on _CaratFilter {
  String get label => switch (this) {
        _CaratFilter.all => 'All',
        _CaratFilter.ct24 => '24ct',
        _CaratFilter.ct22 => '22ct',
        _CaratFilter.ct18 => '18ct',
        _CaratFilter.silver => 'Silver',
      };
}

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
  late final RateRepository _repo;
  final _rateValueCtrl = TextEditingController();
  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

  _DateRangeFilter _dateFilter = _DateRangeFilter.all;
  _CaratFilter _caratFilter = _CaratFilter.all;
  _RateOp _rateOp = _RateOp.any;
  DateTimeRange? _customRange;
  bool _filtersVisible = false;
  bool _showDeleted = false;
  bool _busy = false;

  bool get _hasActiveFilters {
    final hasRate = _rateOp != _RateOp.any && _rateValueCtrl.text.trim().isNotEmpty;
    return _dateFilter != _DateRangeFilter.all ||
        _caratFilter != _CaratFilter.all ||
        _customRange != null ||
        hasRate;
  }

  double _rateForCarat(MetalRates r, _CaratFilter carat) {
    final g24 = r.gold24kPerGram > 0 ? r.gold24kPerGram : r.gold22kPerGram * 24 / 22;
    return switch (carat) {
      _CaratFilter.all || _CaratFilter.ct24 => g24,
      _CaratFilter.ct22 => r.gold22kPerGram,
      _CaratFilter.ct18 => r.gold18kPerGram,
      _CaratFilter.silver => r.silverPerGram,
    };
  }

  @override
  void initState() {
    super.initState();
    _repo = context.read<RateRepository>();
  }

  @override
  void dispose() {
    _rateValueCtrl.dispose();
    super.dispose();
  }

  List<MetalRatesHistoryEntry> _applyFilters(List<MetalRatesHistoryEntry> all) {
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
        final start = DateTime(_customRange!.start.year, _customRange!.start.month, _customRange!.start.day);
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
        final value = _rateForCarat(entry.rates, _caratFilter);
        if (!_rateOp.matches(value, rateTarget)) return false;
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
          DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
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
      _caratFilter = _CaratFilter.all;
      _rateOp = _RateOp.any;
      _customRange = null;
      _rateValueCtrl.clear();
    });
  }

  Future<void> _softDeleteOne(MetalRatesHistoryEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete rate entry?'),
        content: Text(
          'Soft-delete rates saved on '
          '${_dateFmt.format(e.rates.updatedAt.toLocal())}?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.softDeleteHistoryEntry(e.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rate entry deleted')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(err, action: 'Delete'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _softDeleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all rate history?'),
        content: const Text(
          'Soft-deletes every live rate history entry. '
          'Use Show deleted → Clear trash for permanent removal.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = await _repo.softDeleteAllHistory();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(n == 0 ? 'Nothing to clear' : 'Cleared $n entries')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(err, action: 'Clear history'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permanently clear deleted?'),
        content: const Text(
          'Permanently removes soft-deleted rate history. Cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear permanently'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = await _repo.permanentlyClearDeletedHistory();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(n == 0 ? 'Trash already empty' : 'Removed $n deleted entries')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(err, action: 'Clear trash'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Gold rate history',
      actions: [
        IconButton(
          tooltip: _showDeleted ? 'Clear trash' : 'Clear all history',
          onPressed: _busy ? null : (_showDeleted ? _clearTrash : _softDeleteAll),
          icon: Icon(
            _showDeleted ? Icons.delete_forever_outlined : Icons.delete_sweep_outlined,
            color: Colors.white,
          ),
        ),
        if (_filtersVisible || _hasActiveFilters)
          TextButton(
            onPressed: _clearFilters,
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        IconButton(
          tooltip: _filtersVisible ? 'Hide filters' : 'Show filters',
          onPressed: () => setState(() => _filtersVisible = !_filtersVisible),
          icon: Badge(
            isLabelVisible: _hasActiveFilters,
            child: Icon(_filtersVisible ? Icons.filter_alt : Icons.filter_alt_outlined),
          ),
        ),
      ],
      body: Column(
        children: [
          Material(
            color: AppColors.softGoldBg.withValues(alpha: 0.45),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  FilterChip(
                    label: Text(_showDeleted ? 'Showing deleted' : 'Show deleted'),
                    selected: _showDeleted,
                    onSelected: _busy ? null : (v) => setState(() => _showDeleted = v),
                  ),
                  const Spacer(),
                  if (_busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
          ),
          if (_filtersVisible)
            _FiltersBar(
              dateFilter: _dateFilter,
              caratFilter: _caratFilter,
              rateOp: _rateOp,
              rateValueCtrl: _rateValueCtrl,
              customRange: _customRange,
              onDateFilter: (v) => setState(() {
                _dateFilter = v;
                if (v != _DateRangeFilter.all) _customRange = null;
              }),
              onCaratFilter: (v) => setState(() => _caratFilter = v),
              onRateOp: (v) => setState(() => _rateOp = v),
              onRateChanged: (_) => setState(() {}),
              onPickDates: _pickCustomDates,
              onClearCustomDates: () => setState(() => _customRange = null),
            ),
          Expanded(
            child: StreamBuilder<List<MetalRatesHistoryEntry>>(
              stream: _repo.watchRateHistory(limit: 200, includeDeleted: _showDeleted),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        firestoreUserMessage(snap.error!),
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
                          Icon(Icons.history, size: 48, color: AppColors.deepGold.withValues(alpha: 0.7)),
                          const SizedBox(height: 12),
                          Text(
                            _showDeleted ? 'No deleted rate history' : 'No rate history yet',
                            style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          if (!_showDeleted) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Save live rates from the admin panel to start keeping history.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                if (history.isEmpty) {
                  return const Center(
                    child: Text('No entries match these filters.', style: TextStyle(color: Colors.black54)),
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
                          style: const TextStyle(color: Colors.black54, fontSize: 13),
                        ),
                      );
                    }
                    final i = index - 1;
                    final entry = history[i];
                    return _HistoryTile(
                      entry: entry,
                      caratFilter: _caratFilter,
                      isLatest: i == 0 &&
                          !_showDeleted &&
                          _dateFilter == _DateRangeFilter.all &&
                          _caratFilter == _CaratFilter.all &&
                          _rateOp == _RateOp.any &&
                          _customRange == null,
                      currency: _currency,
                      dateFmt: _dateFmt,
                      onDelete: entry.isDeleted || _busy ? null : () => _softDeleteOne(entry),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FiltersBar extends StatelessWidget {
  const _FiltersBar({
    required this.dateFilter,
    required this.caratFilter,
    required this.rateOp,
    required this.rateValueCtrl,
    required this.customRange,
    required this.onDateFilter,
    required this.onCaratFilter,
    required this.onRateOp,
    required this.onRateChanged,
    required this.onPickDates,
    required this.onClearCustomDates,
  });

  final _DateRangeFilter dateFilter;
  final _CaratFilter caratFilter;
  final _RateOp rateOp;
  final TextEditingController rateValueCtrl;
  final DateTimeRange? customRange;
  final ValueChanged<_DateRangeFilter> onDateFilter;
  final ValueChanged<_CaratFilter> onCaratFilter;
  final ValueChanged<_RateOp> onRateOp;
  final ValueChanged<String> onRateChanged;
  final VoidCallback onPickDates;
  final VoidCallback onClearCustomDates;

  @override
  Widget build(BuildContext context) {
    final rangeLabel = customRange == null
        ? null
        : '${DateFormat('dd MMM').format(customRange!.start)} – ${DateFormat('dd MMM yyyy').format(customRange!.end)}';

    final rateLabel = switch (caratFilter) {
      _CaratFilter.all => '24ct rate filter',
      _CaratFilter.ct24 => '24ct rate filter',
      _CaratFilter.ct22 => '22ct rate filter',
      _CaratFilter.ct18 => '18ct rate filter',
      _CaratFilter.silver => 'Silver rate filter',
    };

    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Carat', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _CaratFilter.values.map((c) {
                final selected = caratFilter == c;
                return ChoiceChip(
                  label: Text(c.label),
                  selected: selected,
                  onSelected: (_) => onCaratFilter(c),
                  selectedColor: AppColors.deepGold,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppColors.charcoal,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            const Text('Date', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Builder(
                  builder: (context) {
                    final selected = dateFilter == _DateRangeFilter.all && customRange == null;
                    return ChoiceChip(
                      label: const Text('All'),
                      selected: selected,
                      onSelected: (_) {
                        onClearCustomDates();
                        onDateFilter(_DateRangeFilter.all);
                      },
                      selectedColor: AppColors.deepGold,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
                Builder(
                  builder: (context) {
                    final selected = dateFilter == _DateRangeFilter.lastWeek;
                    return ChoiceChip(
                      label: const Text('Last week'),
                      selected: selected,
                      onSelected: (_) => onDateFilter(_DateRangeFilter.lastWeek),
                      selectedColor: AppColors.deepGold,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
                Builder(
                  builder: (context) {
                    final selected = dateFilter == _DateRangeFilter.lastMonth;
                    return ChoiceChip(
                      label: const Text('Last month'),
                      selected: selected,
                      onSelected: (_) => onDateFilter(_DateRangeFilter.lastMonth),
                      selectedColor: AppColors.deepGold,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
                ActionChip(
                  avatar: Icon(Icons.date_range, size: 16, color: AppColors.charcoal),
                  label: Text(
                    rangeLabel ?? 'Custom dates',
                    style: const TextStyle(color: AppColors.charcoal, fontWeight: FontWeight.w600),
                  ),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                  onPressed: onPickDates,
                ),
                if (customRange != null)
                  ActionChip(
                    label: const Text(
                      'Clear dates',
                      style: TextStyle(color: AppColors.charcoal, fontWeight: FontWeight.w600),
                    ),
                    backgroundColor: Colors.white,
                    side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                    onPressed: onClearCustomDates,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(rateLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            const SizedBox(height: 6),
            Row(
              children: [
                SizedBox(
                  width: 88,
                  child: DropdownButtonFormField<_RateOp>(
                    key: ValueKey(rateOp),
                    initialValue: rateOp,
                    isExpanded: true,
                    style: const TextStyle(color: AppColors.charcoal, fontSize: 14, fontWeight: FontWeight.w600),
                    dropdownColor: Colors.white,
                    iconEnabledColor: AppColors.charcoal,
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                    items: _RateOp.values
                        .map(
                          (op) => DropdownMenuItem(
                            value: op,
                            child: Text(op.label, style: const TextStyle(color: AppColors.charcoal)),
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
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: AppColors.charcoal),
                    onChanged: onRateChanged,
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      hintText: '₹ per gram',
                      hintStyle: TextStyle(color: Colors.black45),
                      prefixText: '₹ ',
                      prefixStyle: TextStyle(color: AppColors.charcoal),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
    required this.caratFilter,
    required this.isLatest,
    required this.currency,
    required this.dateFmt,
    this.onDelete,
  });

  final MetalRatesHistoryEntry entry;
  final _CaratFilter caratFilter;
  final bool isLatest;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final r = entry.rates;
    final g24 = r.gold24kPerGram > 0 ? r.gold24kPerGram : r.gold22kPerGram * 24 / 22;

    final chips = <Widget>[];
    if (caratFilter == _CaratFilter.all || caratFilter == _CaratFilter.ct24) {
      chips.add(_RateChip(label: '24ct', value: currency.format(g24)));
    }
    if (caratFilter == _CaratFilter.all || caratFilter == _CaratFilter.ct22) {
      chips.add(_RateChip(label: '22ct', value: currency.format(r.gold22kPerGram)));
    }
    if (caratFilter == _CaratFilter.all || caratFilter == _CaratFilter.ct18) {
      chips.add(_RateChip(label: '18ct', value: currency.format(r.gold18kPerGram)));
    }
    if (caratFilter == _CaratFilter.all || caratFilter == _CaratFilter.silver) {
      chips.add(_RateChip(label: 'Silver', value: currency.format(r.silverPerGram)));
    }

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
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                if (isLatest)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.deepGold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Latest',
                      style: TextStyle(color: AppColors.deepGold, fontWeight: FontWeight.w800, fontSize: 11),
                    ),
                  ),
                if (entry.isDeleted)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Deleted',
                      style: TextStyle(color: Colors.red.shade800, fontWeight: FontWeight.w800, fontSize: 11),
                    ),
                  ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Delete',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline, size: 20),
                  ),
              ],
            ),
            if (entry.updatedBy.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('By ${entry.updatedBy}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 8, children: chips),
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
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54),
            ),
            TextSpan(
              text: '$value/g',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.charcoal),
            ),
          ],
        ),
      ),
    );
  }
}
