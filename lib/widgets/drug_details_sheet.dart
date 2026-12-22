import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/drug.dart';
import '../theme/app_theme.dart';

class DrugDetailsSheet extends StatelessWidget {
  final Drug drug;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final void Function(String activeIngredient) onSearchAlternatives;

  const DrugDetailsSheet({
    super.key,
    required this.drug,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onSearchAlternatives,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final tileBg = isDark ? AppPalette.darkSurfaceAlt : AppPalette.lightSurfaceAlt;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: textMuted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        drug.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onToggleFavorite,
                      icon: Icon(
                        isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isFavorite ? AppPalette.danger : textMuted,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: textMuted),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: border),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      height: 195,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: border),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: CachedNetworkImage(
                        imageUrl: drug.imageUrl,
                        fit: BoxFit.contain,
                        placeholder: (_, __) => const Center(
                          child: Icon(Icons.medication_rounded, size: 54, color: Color(0xFF94A3B8)),
                        ),
                        errorWidget: (_, __, ___) => const Center(
                          child: Icon(Icons.medication_rounded, size: 54, color: Color(0xFF94A3B8)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Price banner matching mint-green signature
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppPalette.pricePillBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'السعر الحالي',
                                style: TextStyle(fontSize: 12, color: Color(0xFF15803D)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                drug.price.isNotEmpty ? '${drug.price} جنيه مصري' : 'غير متوفر',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: AppPalette.pricePillText,
                                ),
                              ),
                            ],
                          ),
                          if (drug.hasOldPrice)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'السعر السابق',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF15803D)),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${drug.oldPrice} ج.م',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: Color(0xFF475569),
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (drug.name.isNotEmpty)
                      _infoTile('الاسم التجاري (إنجليزي)', drug.name, tileBg, textPrimary, textMuted, ltr: true),
                    if (drug.arabic.isNotEmpty)
                      _infoTile('الاسم التجاري (عربي)', drug.arabic, tileBg, textPrimary, textMuted),
                    if (drug.active.isNotEmpty)
                      _infoTile('المادة الفعالة', drug.active, tileBg, textPrimary, textMuted, ltr: true),
                    if (drug.company.isNotEmpty)
                      _infoTile('الشركة المصنعة', drug.company, tileBg, textPrimary, textMuted),
                    if (drug.uses.isNotEmpty)
                      _infoTile('دواعي الاستعمال', drug.uses, tileBg, textPrimary, textMuted),
                    if (drug.description.isNotEmpty)
                      _infoTile('التصنيف الدوائي', drug.description, tileBg, textPrimary, textMuted, ltr: true),
                    if (drug.units.isNotEmpty && drug.units != '0')
                      _infoTile('عدد الوحدات بالعبوة', drug.units, tileBg, textPrimary, textMuted),
                    if (drug.barcode.isNotEmpty && drug.barcode != '0')
                      _infoTile(
                        'الباركود',
                        drug.barcode,
                        tileBg,
                        textPrimary,
                        textMuted,
                        ltr: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18, color: AppPalette.primaryBlue),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: drug.barcode));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم نسخ الباركود')),
                            );
                          },
                        ),
                      ),
                    if (drug.active.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            onSearchAlternatives(drug.active);
                          },
                          icon: const Icon(Icons.compare_arrows_rounded),
                          label: const Text(
                            'عرض المثائل بنفس المادة الفعالة',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.primaryBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _infoTile(
    String label,
    String value,
    Color tileBg,
    Color textPrimary,
    Color textMuted, {
    bool ltr = false,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: tileBg,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11.5, color: textMuted)),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  child: Text(
                    value,
                    style: TextStyle(fontSize: 14, color: textPrimary, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }
}
