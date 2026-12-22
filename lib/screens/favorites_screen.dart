import 'package:flutter/material.dart';

import '../models/drug.dart';
import '../services/local_storage_service.dart';
import '../widgets/drug_card.dart';
import '../widgets/drug_details_sheet.dart';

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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AnimatedBuilder(
        animation: widget.storage,
        builder: (_, __) => DrugDetailsSheet(
          drug: drug,
          isFavorite: widget.storage.isFavorite(drug.id),
          onToggleFavorite: () => widget.storage.toggleFavorite(drug),
          onSearchAlternatives: widget.onSearchAlternatives,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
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

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'المفضلة (${all.length})',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                    ),
                    if (all.isNotEmpty)
                      TextButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('مسح المفضلة'),
                              content: const Text('هل تريد إزالة جميع الأدوية المحفوظة في المفضلة؟'),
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
                            await widget.storage.clearFavorites();
                          }
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 19),
                        label: const Text('مسح الكل'),
                      ),
                  ],
                ),
              ),
              if (all.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: TextField(
                    onChanged: (v) => setState(() => _filter = v),
                    decoration: InputDecoration(
                      hintText: 'تصفية الأدوية المفضلة...',
                      filled: true,
                      fillColor: const Color(0xFF1C2635),
                      prefixIcon: const Icon(Icons.filter_list_rounded, size: 20),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              const Divider(height: 1, color: Colors.white10),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.favorite_border_rounded, size: 54, color: Color(0xFF475569)),
                            const SizedBox(height: 10),
                            Text(
                              all.isEmpty
                                  ? 'لم تضف أي أدوية للمفضلة بعد'
                                  : 'لا توجد نتائج مطابقة داخل المفضلة',
                              style: const TextStyle(color: Color(0xFF93A3B8), fontSize: 15),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final drug = filtered[i];
                          return DrugCard(
                            drug: drug,
                            isFavorite: true,
                            onTap: () => _openDetails(drug),
                            onToggleFavorite: () => widget.storage.toggleFavorite(drug),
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
