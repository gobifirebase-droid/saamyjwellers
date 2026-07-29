import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/banner_repository.dart';

/// Product / bulk dropdown of banner types: Normal + Firestore types + defaults.
class BannerTypeDropdownField extends StatefulWidget {
  const BannerTypeDropdownField({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.labelText = 'Banner type',
    this.helperText =
        'Normal = catalog only. Other types open from home banners.',
    this.includeNormal = true,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String labelText;
  final String? helperText;
  final bool includeNormal;

  @override
  State<BannerTypeDropdownField> createState() =>
      _BannerTypeDropdownFieldState();
}

class _BannerTypeDropdownFieldState extends State<BannerTypeDropdownField> {
  late final BannerRepository _repo;
  late Future<List<String>> _choicesFuture;

  @override
  void initState() {
    super.initState();
    _repo = context.read<BannerRepository>();
    _choicesFuture = _load();
  }

  Future<List<String>> _load() async {
    final live = await _repo.fetchDistinctTypes();
    return ProductBannerType.mergeChoices(
      liveTypes: live,
      includeNormal: widget.includeNormal,
      ensureIncluded: widget.value,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: _choicesFuture,
      builder: (context, snap) {
        final fallback = ProductBannerType.mergeChoices(
          liveTypes: const [],
          includeNormal: widget.includeNormal,
          ensureIncluded: widget.value,
        );
        final choices = snap.data ?? fallback;
        final value = choices.contains(widget.value)
            ? widget.value
            : (widget.includeNormal
                ? ProductBannerType.normal
                : choices.first);

        return DropdownButtonFormField<String>(
          key: ValueKey('banner-type-$value-${choices.length}'),
          initialValue: value,
          decoration: InputDecoration(
            labelText: widget.labelText,
            helperText: widget.helperText,
          ),
          items: choices
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: widget.enabled
              ? (v) {
                  if (v != null) widget.onChanged(v);
                }
              : null,
        );
      },
    );
  }
}
