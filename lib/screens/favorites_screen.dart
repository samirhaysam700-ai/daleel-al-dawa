import 'package:flutter/material.dart';

import '../models/drug.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/drug_card.dart';
import 'drug_detail_screen.dart';

class FavoritesScreen extends StatefulWidget {
  final LocalStorageService storage;
  final void Function(String activeIngredient) onSearchAlternatives;

  const FavoritesScreen({
    super.key,
    required this.storage,
    required this.onSearchAlternatives,
  });

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  String _filter = '';

  void _openDetails(Drug drug) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DrugDetailScreen(
          drug: drug,
          storage: widget.storage,
          onSearchAlternatives: (active) {
            Navigator.of(context).pop();
            widget.onSearchAlternatives(active);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inputBg = isDark ? AppPalette.darkSurfaceAlt : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnimatedBuilder(
        animation: widget.storage,
        builder: (context, _) {
          final all = widget.storage.favorites;
          final q = _filter.trim().toLowerCase();
          final filtered = q.isEmpty
              ? all
              : all.where((d) {
                  return d.name.toLowerCase().contains(q) ||
                      d.arabic.toLowerCase().contains(q) ||
                      d.active.toLowerCase().contains(q);
                }).toList();

          return Scaffold(
            appBar: AppBar(
              title: Text('المفضلة (${all.length})'),
              actions: [
                if (all.isNotEmpty)
                  IconButton(
                    tooltip: 'مسح الكل',
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => Directionality(
                          textDirection: TextDirection.rtl,
                          child: AlertDialog(
                            title: const Text('مسح المفضلة'),
                            content: const Text(
                              'هل تريد إزالة جميع الأدوية المحفوظة في المفضلة؟',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('إلغاء'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppPalette.danger,
                                ),
                                child: const Text('مسح'),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (ok == true) {
                        await widget.storage.clearFavorites();
                      }
                    },
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppPalette.danger,
                    ),
                  ),
              ],
            ),
            bottomNavigationBar: keyboardOpen
                ? null
                : const SafeArea(
                    top: false,
                    child: AdBannerWidget(),
                  ),
            body: Column(
              children: [
                if (all.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Container(
                      decoration: BoxDecoration(
                        color: inputBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                      ),
                      child: TextField(
                        onChanged: (v) => setState(() => _filter = v),
                        style: TextStyle(color: textPrimary),
                        decoration: InputDecoration(
                          hintText: 'تصفية الأدوية المفضلة...',
                          hintStyle: TextStyle(color: textMuted),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          prefixIcon: Icon(
                            Icons.filter_list_rounded,
                            size: 20,
                            color: textMuted,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                Divider(height: 1, color: border),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.favorite_border_rounded,
                                size: 54,
                                color: textMuted.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                all.isEmpty
                                    ? 'لم تضف أي أدوية للمفضلة بعد'
                                    : 'لا توجد نتائج مطابقة داخل المفضلة',
                                style: TextStyle(color: textMuted, fontSize: 15),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final drug = filtered[i];
                            return DrugCard(
                              drug: drug,
                              isFavorite: true,
                              onTap: () => _openDetails(drug),
                              onToggleFavorite: () =>
                                  widget.storage.toggleFavorite(drug),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
