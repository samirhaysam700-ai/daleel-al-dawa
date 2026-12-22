import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/drug.dart';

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
    final cs = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF141C27),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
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
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onToggleFavorite,
                      icon: Icon(
                        isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isFavorite ? const Color(0xFFF43F5E) : Colors.white70,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Colors.white10),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Enlarged Medicine Photo
                    Container(
                      height: 200,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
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
                    // Price banner
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'السعر الحالي',
                                style: TextStyle(fontSize: 12, color: Color(0xFF93A3B8)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                drug.price.isNotEmpty ? '${drug.price} جنيه مصري' : 'غير متوفر',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF5EEAD4),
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
                                  style: TextStyle(fontSize: 12, color: Color(0xFF93A3B8)),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${drug.oldPrice} ج.م',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: Color(0xFFCBD5E1),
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
                      _infoTile('الاسم التجاري (إنجليزي)', drug.name, ltr: true),
                    if (drug.arabic.isNotEmpty)
                      _infoTile('الاسم التجاري (عربي)', drug.arabic),
                    if (drug.active.isNotEmpty)
                      _infoTile('المادة الفعالة', drug.active, ltr: true),
                    if (drug.company.isNotEmpty)
                      _infoTile('الشركة المصنعة', drug.company),
                    if (drug.uses.isNotEmpty)
                      _infoTile('دواعي الاستعمال', drug.uses),
                    if (drug.description.isNotEmpty)
                      _infoTile('التصنيف الدوائي', drug.description, ltr: true),
                    if (drug.units.isNotEmpty && drug.units != '0')
                      _infoTile('عدد الوحدات بالعبوة', drug.units),
                    if (drug.barcode.isNotEmpty && drug.barcode != '0')
                      _infoTile(
                        'الباركود',
                        drug.barcode,
                        ltr: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF38BDF8)),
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

  Widget _infoTile(String label, String value, {bool ltr = false, Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1C2635),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF93A3B8)),
                ),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 14, color: Color(0xFFF3F6FB), height: 1.45),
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
