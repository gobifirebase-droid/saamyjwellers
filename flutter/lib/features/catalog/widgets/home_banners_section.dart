import 'package:flutter/material.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/banner_marquee.dart';
import 'package:sammy_jewellers/data/models/banner_model.dart';

/// Home banner carousel fed by the active-banners stream. Collapses to a
/// thin gap when there are no active banners.
class HomeBannersSection extends StatelessWidget {
  const HomeBannersSection({
    super.key,
    required this.bannersStream,
    required this.onBannerTap,
  });

  final Stream<List<BannerModel>> bannersStream;
  final ValueChanged<BannerModel> onBannerTap;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BannerModel>>(
      stream: bannersStream,
      builder: (context, snap) {
        final banners = snap.data ?? [];
        if (banners.isEmpty) {
          return const SizedBox(height: 8);
        }
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: BannerMarquee(
            banners: banners,
            height: 148,
            onBannerTap: onBannerTap,
          ),
        );
      },
    );
  }
}

/// Shown above the category filter bar while browsing products linked
/// to a tapped banner (e.g. "Best Sellers"). Category chips, Filter, and
/// Sort stay available inside the collection.
class BannerFilterRibbon extends StatelessWidget {
  const BannerFilterRibbon({
    super.key,
    required this.bannerType,
    required this.matchCount,
    required this.onBackToAll,
  });

  final String bannerType;
  final int matchCount;
  final VoidCallback onBackToAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Material(
        color: Colors.white,
        elevation: 1,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.campaign_outlined,
                    color: AppColors.deepGold,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      bannerType,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: AppColors.deepGold,
                      ),
                    ),
                  ),
                  Text(
                    '$matchCount designs',
                    style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: onBackToAll,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Back to all products'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.deepGold,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
