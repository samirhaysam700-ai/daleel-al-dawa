import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/drug.dart';
import '../theme/app_theme.dart';

class DrugCard extends StatelessWidget {
  final Drug drug;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  const DrugCard({
    super.key,
    required this.drug,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final companyBg = isDark ? AppPalette.darkCompanyBg : AppPalette.lightCompanyBg;
    final companyText = isDark ? AppPalette.darkCompanyText : AppPalette.lightCompanyText;

    final subtitle = drug.uses.isNotEmpty
        ? drug.uses
        : (drug.active.isNotEmpty ? drug.active : drug.name);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Pure white rounded box for medicine photo (right in RTL)
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? Colors.white12 : AppPalette.lightBorder,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.all(5),
                child: CachedNetworkImage(
                  imageUrl: drug.imageUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const Center(
                    child: Icon(Icons.medication_rounded, color: Color(0xFF94A3B8), size: 30),
                  ),
                  errorWidget: (_, __, ___) => const Center(
                    child: Icon(Icons.medication_rounded, color: Color(0xFF94A3B8), size: 30),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Center info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      drug.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                        height: 1.35,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: textMuted,
                          height: 1.3,
                        ),
                      ),
                    ],
                    if (drug.company.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: companyBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          drug.company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: companyText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Signature Mint-Green EGP Price Pill + Favorite + Chevron (left in RTL)
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppPalette.pricePillBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            drug.price.isNotEmpty ? 'EGP ${drug.price}' : '—',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: AppPalette.pricePillText,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: textMuted,
                      ),
                    ],
                  ),
                  if (drug.hasOldPrice) ...[
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 22),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          'EGP ${drug.oldPrice}',
                          style: TextStyle(
                            fontSize: 11,
                            color: textMuted,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: onToggleFavorite,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 20,
                        color: isFavorite ? AppPalette.danger : textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
