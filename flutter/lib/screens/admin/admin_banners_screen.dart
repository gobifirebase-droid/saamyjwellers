import 'package:flutter/material.dart';

import '../../models/banner_model.dart';
import '../../services/banner_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin_page_scaffold.dart';
import '../../widgets/product_image.dart';
import 'admin_banner_form_screen.dart';

class AdminBannersScreen extends StatelessWidget {
  const AdminBannersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = BannerService();

    return AdminPageScaffold(
      title: 'Manage Banners',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AdminBannerFormScreen()),
          );
        },
        backgroundColor: AppColors.deepGold,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add banner'),
      ),
      body: StreamBuilder<List<BannerModel>>(
        stream: service.watchAllBanners(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final banners = snap.data!;
          if (banners.isEmpty) {
            return const Center(child: Text('No banners yet. Add one.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
            itemCount: banners.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final b = banners[index];
              return Container(
                decoration: adminPanelDecoration(radius: 12),
                child: ListTile(
                  leading: SizedBox(
                    width: 48,
                    height: 48,
                    child: ProductImage(
                      imageUrl: b.imageUrl,
                      emoji: b.emoji,
                      borderRadius: 24,
                    ),
                  ),
                  title: Text(b.title),
                  subtitle: Text(
                    '${b.type}\n${b.subtitle}',
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        b.active ? Icons.visibility : Icons.visibility_off,
                        color: b.active ? Colors.green : Colors.grey,
                      ),
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  AdminBannerFormScreen(banner: b),
                            ),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: Icon(
                          Icons.delete_outline,
                          color: Colors.red.shade700,
                        ),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete banner?'),
                              content: Text(
                                'Remove “${b.title}”? This cannot be undone.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.red.shade700,
                                  ),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await service.deleteBanner(b.id);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Deleted “${b.title}”')),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  onLongPress: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete banner?'),
                        content: Text(b.title),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await service.deleteBanner(b.id);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
