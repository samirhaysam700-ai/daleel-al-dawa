import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/clinical_monographs.dart';
import '../models/drug.dart';
import '../services/drug_api_service.dart';
import '../services/local_storage_service.dart';
import '../services/smart_dosage_engine.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner_widget.dart';
import 'alternatives_screen.dart';
import 'medication_form_screen.dart';

class DrugDetailScreen extends StatefulWidget {
  final Drug drug;
  final LocalStorageService storage;
  final void Function(String activeIngredient) onSearchAlternatives;

  const DrugDetailScreen({
    super.key,
    required this.drug,
    required this.storage,
    required this.onSearchAlternatives,
  });

  @override
  State<DrugDetailScreen> createState() => _DrugDetailScreenState();
}

class _DrugDetailScreenState extends State<DrugDetailScreen> {
  final DrugApiService _api = DrugApiService();
  late Drug _drug;
  late final DrugMedicalInfo _medicalInfo;
  bool _refreshingPrice = false;
  bool _priceVerifiedLive = false;

  @override
  void initState() {
    super.initState();
    _drug = widget.drug;
    _medicalInfo = ClinicalMonographs.resolve(_drug);
    _refreshLivePrice();
  }

  Future<void> _refreshLivePrice() async {
    if (_drug.id <= 0) return;
    setState(() => _refreshingPrice = true);
    try {
      final fresh = await _api.getDrugById(_drug.id);
      if (!mounted) return;
      if (fresh != null) {
        setState(() {
          _drug = fresh;
          _priceVerifiedLive = true;
          _refreshingPrice = false;
        });
        await widget.storage.refreshCachedDrug(fresh);
      } else {
        setState(() => _refreshingPrice = false);
      }
    } catch (_) {
      if (mounted) setState(() => _refreshingPrice = false);
    }
  }

  String _buildShareText() {
    final d = _drug;
    final buf = StringBuffer()
      ..writeln('💊 ${d.displayName}');
    if (d.name.isNotEmpty && d.name != d.displayName) {
      buf.writeln(d.name);
    }
    buf.writeln('💰 السعر: ${d.price.isNotEmpty ? "${d.price} ج.م" : "غير متوفر"}');
    if (d.active.isNotEmpty) buf.writeln('🧪 المادة الفعالة: ${d.active}');
    if (d.company.isNotEmpty) buf.writeln('🏭 الشركة: ${d.company}');
    buf.writeln('\n📋 دواعي الاستعمال:\n${_medicalInfo.indications}');
    buf.writeln('\n⏱️ طريقة الاستخدام والجرعة:\n${_medicalInfo.dosage}');
    buf.writeln('\n⛔ موانع الاستخدام:\n${_medicalInfo.contraindications}');
    buf.writeln('\n— عبر تطبيق دليل الدواء');
    return buf.toString().trim();
  }

  void _shareDrug() {
    Share.share(_buildShareText(), subject: _drug.displayName);
  }

  void _copyDrugSummary() {
    Clipboard.setData(ClipboardData(text: _buildShareText()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ بيانات الدواء')),
    );
  }

  void _openFullImage() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.black87),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              SizedBox(
                height: 280,
                child: CachedNetworkImage(
                  imageUrl: _drug.imageUrl,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) =>
                      const Icon(Icons.medication_rounded, size: 72, color: Color(0xFF94A3B8)),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _openAlternatives() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AlternativesScreen(
          sourceDrug: _drug,
          storage: widget.storage,
          onSearchAlternatives: widget.onSearchAlternatives,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final drug = _drug;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        bottomNavigationBar: keyboardOpen
            ? null
            : const SafeArea(
                top: false,
                child: AdBannerWidget(),
              ),
        body: AnimatedBuilder(
          animation: widget.storage,
          builder: (context, _) {
            final isFav = widget.storage.isFavorite(drug.id);

            return CustomScrollView(
              slivers: [
                // Full-width Joraa Emerald Gradient Hero Header
                SliverToBoxAdapter(
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: AppPalette.heroGradient,
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Top action row
                            Row(
                              children: [
                                IconButton(
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                                  tooltip: 'رجوع',
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: () => widget.storage.toggleFavorite(drug),
                                  icon: Icon(
                                    isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                    color: isFav ? const Color(0xFFFF6B81) : Colors.white,
                                  ),
                                  tooltip: 'المفضلة',
                                ),
                                IconButton(
                                  onPressed: _shareDrug,
                                  icon: const Icon(Icons.share_rounded, color: Colors.white),
                                  tooltip: 'مشاركة الدواء',
                                ),
                                IconButton(
                                  onPressed: _copyDrugSummary,
                                  icon: const Icon(Icons.copy_rounded, color: Colors.white),
                                  tooltip: 'نسخ المعلومات',
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),

                            // Medicine Box Photo + Names
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                GestureDetector(
                                  onTap: _openFullImage,
                                  child: Container(
                                    width: 86,
                                    height: 86,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.2),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    child: CachedNetworkImage(
                                      imageUrl: drug.imageUrl,
                                      fit: BoxFit.contain,
                                      placeholder: (_, __) => const Center(
                                        child: Icon(
                                          Icons.medication_rounded,
                                          size: 36,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                      errorWidget: (_, __, ___) => const Center(
                                        child: Icon(
                                          Icons.medication_rounded,
                                          size: 36,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        drug.displayName,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                          height: 1.3,
                                        ),
                                      ),
                                      if (drug.name.isNotEmpty && drug.name != drug.displayName) ...[
                                        const SizedBox(height: 4),
                                        Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            drug.name,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              color: Colors.white.withValues(alpha: 0.88),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Single Latest Current Price Pill ONLY (NO old price!) + Live Refresh Status
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2E7D32),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.16),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.sell_rounded, color: Colors.white, size: 16),
                                      const SizedBox(width: 6),
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          drug.price.isNotEmpty ? 'EGP ${drug.price}' : 'السعر غير متاح',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      if (_refreshingPrice)
                                        const SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.8,
                                            color: Colors.white70,
                                          ),
                                        )
                                      else if (_priceVerifiedLive)
                                        const Tooltip(
                                          message: 'آخر سعر محدّث أونلاين',
                                          child: Icon(
                                            Icons.verified_rounded,
                                            color: Color(0xFFA7F3D0),
                                            size: 15,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (drug.company.isNotEmpty)
                                  _heroChip(Icons.business_rounded, drug.company),
                              ],
                            ),

                            if (drug.active.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _heroChip(Icons.science_rounded, drug.active, ltr: true, fullWidth: true),
                            ],

                            // Prominent Top Search Alternatives CTA (immediately visible!)
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _openAlternatives,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF10B981),
                                  foregroundColor: Colors.white,
                                  elevation: 3,
                                  shadowColor: Colors.black.withValues(alpha: 0.25),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                    horizontal: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                icon: const Icon(Icons.compare_arrows_rounded, size: 22),
                                label: Text(
                                  drug.active.isNotEmpty
                                      ? 'البحث عن بدائل بنفس المادة الفعالة'
                                      : 'البحث عن بدائل مشابهة',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),

                            // Quick Add to Smart Dose Reminder (Joraa) CTA right from Drug Details!
                            const SizedBox(height: 10),
                            Builder(
                              builder: (_) {
                                final smart = SmartDosageEngine.analyze(drug);
                                return SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: () async {
                                      final saved = await Navigator.of(context).push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) => MedicationFormScreen(
                                            storage: widget.storage,
                                            initialDrug: drug,
                                          ),
                                        ),
                                      );
                                      if (saved == true && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'تم ضبط منبّه جرعات «${drug.displayName}» بنجاح ✓',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppPalette.primaryDark,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                        horizontal: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    icon: const Icon(Icons.alarm_add_rounded, size: 21),
                                    label: Text(
                                      'ضبط منبّه الجرعات (${smart.frequencyLabel} • ${smart.mealTiming.label})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Expandable Clinical Leaflet Sections
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _expandableSection(
                        title: 'دواعي الاستعمال',
                        content: _medicalInfo.indications,
                        icon: Icons.medical_services_rounded,
                        accent: const Color(0xFF2196F3),
                        initiallyExpanded: true,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                      ),
                      _expandableSection(
                        title: 'طريقة الاستخدام والجرعة',
                        content: _medicalInfo.dosage,
                        icon: Icons.schedule_rounded,
                        accent: const Color(0xFF10B981),
                        initiallyExpanded: true,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                      ),
                      _expandableSection(
                        title: 'موانع الاستخدام',
                        content: _medicalInfo.contraindications,
                        icon: Icons.block_rounded,
                        accent: const Color(0xFFEF4444),
                        initiallyExpanded: true,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                      ),
                      _expandableSection(
                        title: 'الآثار الجانبية المحتملة',
                        content: _medicalInfo.sideEffects,
                        icon: Icons.warning_amber_rounded,
                        accent: const Color(0xFFF59E0B),
                        initiallyExpanded: false,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                      ),
                      _expandableSection(
                        title: 'التحذيرات والتفاعلات الدوائية',
                        content: _medicalInfo.warnings,
                        icon: Icons.health_and_safety_rounded,
                        accent: const Color(0xFF8B5CF6),
                        initiallyExpanded: false,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                      ),
                      _expandableSection(
                        title: 'الحمل والرضاعة وطريقة الحفظ',
                        content: _medicalInfo.pregnancyAndStorage,
                        icon: Icons.pregnant_woman_rounded,
                        accent: const Color(0xFF06B6D4),
                        initiallyExpanded: false,
                        surface: surface,
                        border: border,
                        textPrimary: textPrimary,
                      ),

                      // Extra Pack Info (Barcode, Units, Class)
                      if ((drug.barcode.isNotEmpty && drug.barcode != '0') ||
                          (drug.units.isNotEmpty && drug.units != '0') ||
                          drug.description.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.inventory_2_rounded,
                                      size: 19, color: AppPalette.primaryBlue),
                                  const SizedBox(width: 8),
                                  Text(
                                    'بيانات العبوة',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (drug.description.isNotEmpty)
                                _metaRow('التصنيف', drug.description, textPrimary, textMuted),
                              if (drug.units.isNotEmpty && drug.units != '0')
                                _metaRow('عدد الوحدات بالعبوة', drug.units, textPrimary, textMuted),
                              if (drug.barcode.isNotEmpty && drug.barcode != '0')
                                Row(
                                  children: [
                                    Expanded(
                                      child: _metaRow('الباركود', drug.barcode, textPrimary, textMuted),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.copy_rounded,
                                          size: 18, color: AppPalette.primaryBlue),
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: drug.barcode));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('تم نسخ الباركود')),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),

                      // Alternatives CTA (also accessible at bottom)
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _openAlternatives,
                          icon: const Icon(Icons.compare_arrows_rounded),
                          label: Text(
                            drug.active.isNotEmpty
                                ? 'عرض البدائل بنفس المادة الفعالة'
                                : 'البحث عن بدائل مشابهة',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),
                      Text(
                        'تنبيه: المعلومات الدوائية المعروضة لغرض الاسترشاد العام فقط ولا تُغني عن استشارة الطبيب أو الصيدلي.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: textMuted, height: 1.5),
                      ),
                    ]),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _heroChip(IconData icon, String text, {bool ltr = false, bool fullWidth = false}) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 7),
          Flexible(
            child: Directionality(
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expandableSection({
    required String title,
    required String content,
    required IconData icon,
    required Color accent,
    required bool initiallyExpanded,
    required Color surface,
    required Color border,
    required Color textPrimary,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                content,
                style: TextStyle(
                  fontSize: 14.5,
                  color: textPrimary,
                  height: 1.7,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value, Color textPrimary, Color textMuted) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label: ', style: TextStyle(fontSize: 13, color: textMuted)),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13.5, color: textPrimary, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
