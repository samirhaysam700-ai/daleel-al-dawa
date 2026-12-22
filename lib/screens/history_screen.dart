import 'package:flutter/material.dart';

import '../models/drug.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/drug_card.dart';
import 'drug_detail_screen.dart';

class HistoryScreen extends StatelessWidget {
  final LocalStorageService storage;
  final void Function(String query) onSelectQuery;

  const HistoryScreen({
    super.key,
    required this.storage,
    required this.onSelectQuery,
  });

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
  }

  void _openDrug(BuildContext context, Drug drug) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DrugDetailScreen(
          drug: drug,
          storage: storage,
          onSearchAlternatives: onSelectQuery,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final iconBg = isDark ? AppPalette.darkNavIndicator : AppPalette.lightCompanyBg;

    return SafeArea(
      child: AnimatedBuilder(
        animation: storage,
        builder: (context, _) {
          final items = storage.history;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'سجل البحث',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    if (items.isNotEmpty)
                      TextButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('مسح سجل البحث'),
                              content: const Text('هل تريد حذف جميع عمليات البحث السابقة؟'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('إلغاء'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('مسح'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await storage.clearHistory();
                          }
                        },
                        icon: const Icon(Icons.delete_sweep_rounded, size: 19, color: AppPalette.danger),
                        label: const Text('مسح الكل', style: TextStyle(color: AppPalette.danger)),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: border),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_rounded, size: 54, color: textMuted.withValues(alpha: 0.5)),
                            const SizedBox(height: 10),
                            Text(
                              'لا توجد عمليات بحث مسجلة بعد',
                              style: TextStyle(color: textMuted, fontSize: 15),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final item = items[i];
                          if (item.drug != null) {
                            final d = item.drug!;
                            return Dismissible(
                              key: ValueKey('hist_drug_${d.id}_${item.timestamp.millisecondsSinceEpoch}'),
                              direction: DismissDirection.endToStart,
                              onDismissed: (_) => storage.removeHistoryEntry(item),
                              background: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                decoration: BoxDecoration(
                                  color: AppPalette.danger.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                alignment: Alignment.centerLeft,
                                child: const Icon(Icons.delete_outline_rounded, color: AppPalette.danger),
                              ),
                              child: DrugCard(
                                drug: d,
                                isFavorite: storage.isFavorite(d.id),
                                onTap: () => _openDrug(context, d),
                                onToggleFavorite: () => storage.toggleFavorite(d),
                              ),
                            );
                          }

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: border),
                            ),
                            child: ListTile(
                              onTap: () => onSelectQuery(item.query),
                              leading: CircleAvatar(
                                backgroundColor: iconBg,
                                child: Icon(
                                  item.fromPhoto ? Icons.camera_alt_rounded : Icons.history_rounded,
                                  color: AppPalette.primaryBlue,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item.query,
                                style: TextStyle(fontWeight: FontWeight.w700, color: textPrimary),
                              ),
                              subtitle: Text(
                                '${item.fromPhoto ? 'بحث بالصورة • ' : ''}${_formatDate(item.timestamp)}',
                                style: TextStyle(fontSize: 12, color: textMuted),
                              ),
                              trailing: IconButton(
                                icon: Icon(Icons.close_rounded, size: 19, color: textMuted),
                                onPressed: () => storage.removeHistoryEntry(item),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
