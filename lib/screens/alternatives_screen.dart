import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/drug.dart';
import '../services/drug_api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/drug_card.dart';
import 'drug_detail_screen.dart';

enum _AltSort { cheapest, expensive, original }

class AlternativesScreen extends StatefulWidget {
  final Drug sourceDrug;
  final LocalStorageService storage;
  final void Function(String query)? onSearchAlternatives;

  const AlternativesScreen({
    super.key,
    required this.sourceDrug,
    required this.storage,
    this.onSearchAlternatives,
  });

  @override
  State<AlternativesScreen> createState() => _AlternativesScreenState();
}

class _AlternativesScreenState extends State<AlternativesScreen> {
  final DrugApiService _api = DrugApiService();
  final ScrollController _scrollCtrl = ScrollController();

  List<Drug> _rawAlternatives = [];
  String _activeLabel = '';
  String _searchQueryUsed = '';
  int _page = 1;
  int _totalResults = 0;
  bool _hasNext = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _usedFallback = false;
  String? _error;
  _AltSort _sort = _AltSort.cheapest;

  @override
  void initState() {
    super.initState();
    _activeLabel = widget.sourceDrug.active.trim();
    _scrollCtrl.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 340) {
      if (_hasNext && !_loadingMore && !_loading) {
        _loadMore();
      }
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.searchAlternatives(
        widget.sourceDrug,
        page: 1,
        limit: 30,
      );
      if (!mounted) return;
      setState(() {
        _rawAlternatives = res.alternatives;
        _activeLabel = res.activeLabel;
        _searchQueryUsed = res.searchQueryUsed;
        _totalResults = res.totalResults;
        _hasNext = res.hasNext;
        _usedFallback = res.usedFallback;
        _page = res.hasNext ? 2 : 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final res = await _api.searchAlternatives(
        widget.sourceDrug,
        page: _page,
        limit: 30,
        overrideQuery: _searchQueryUsed,
      );
      if (!mounted) return;
      final existingIds = _rawAlternatives.map((d) => d.id).toSet();
      final fresh =
          res.alternatives.where((d) => !existingIds.contains(d.id)).toList();
      setState(() {
        _rawAlternatives.addAll(fresh);
        _hasNext = res.hasNext && fresh.isNotEmpty;
        if (_hasNext) _page += 1;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  List<Drug> get _displayed {
    final list = List<Drug>.from(_rawAlternatives);
    if (_sort == _AltSort.cheapest) {
      list.sort((a, b) {
        final ap = a.priceValue ?? 999999;
        final bp = b.priceValue ?? 999999;
        return ap.compareTo(bp);
      });
    } else if (_sort == _AltSort.expensive) {
      list.sort((a, b) {
        final ap = a.priceValue ?? -1;
        final bp = b.priceValue ?? -1;
        return bp.compareTo(ap);
      });
    }
    return list;
  }

  String _formatDiff(double v) {
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  }

  void _openDrug(Drug drug) {
    widget.storage.addSearchHistory(drug.displayName, drug: drug);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DrugDetailScreen(
          drug: drug,
          storage: widget.storage,
          onSearchAlternatives: (q) {
            if (widget.onSearchAlternatives != null) {
              Navigator.of(context).pop();
              widget.onSearchAlternatives!(q);
            }
          },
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
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final src = widget.sourceDrug;
    final srcPrice = src.priceValue;
    final items = _displayed;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        bottomNavigationBar: keyboardOpen
            ? null
            : const SafeArea(
                top: false,
                child: AdBannerWidget(),
              ),
        body: Column(
          children: [
            // Hero Header with Source Drug & Active Ingredient
            Container(
              decoration: const BoxDecoration(
                gradient: AppPalette.heroGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                            tooltip: 'رجوع',
                          ),
                          const Icon(
                            Icons.compare_arrows_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'البدائل المتاحة',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (!_loading && _error == null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                '${_totalResults > items.length ? _totalResults : items.length} بديل',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Reference source drug card
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.all(4),
                              child: CachedNetworkImage(
                                imageUrl: src.imageUrl,
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) => const Icon(
                                  Icons.medication_rounded,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'بدائل: ${src.displayName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (_activeLabel.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.science_rounded,
                                          size: 13.5,
                                          color: Colors.white70,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(
                                              _activeLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.right,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.white
                                                    .withValues(alpha: 0.9),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (src.price.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2E7D32),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    'EGP ${src.price}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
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
                ),
              ),
            ),

            // Sort chips row
            if (!_loading && items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Row(
                  children: [
                    Text(
                      'الترتيب:',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _sortChip('الأرخص أولاً', _AltSort.cheapest, surface, border, textPrimary),
                            const SizedBox(width: 6),
                            _sortChip('الأعلى سعراً', _AltSort.expensive, surface, border, textPrimary),
                            const SizedBox(width: 6),
                            _sortChip('الافتراضي', _AltSort.original, surface, border, textPrimary),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (_usedFallback && !_loading && items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppPalette.primaryBlue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'تم عرض أقرب البدائل المشابهة — يُرجى مراجعة الصيدلي للتأكد من التركيز والشكل الدوائي.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppPalette.darkCompanyText : AppPalette.primaryDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

            // Body
            Expanded(
              child: AnimatedBuilder(
                animation: widget.storage,
                builder: (_, __) {
                  if (_loading) {
                    return const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text('جاري البحث عن البدائل...'),
                        ],
                      ),
                    );
                  }

                  if (_error != null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.wifi_off_rounded,
                              size: 46,
                              color: AppPalette.danger,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: textPrimary),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _loadInitial,
                              child: const Text('إعادة المحاولة'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.compare_arrows_rounded,
                              size: 52,
                              color: textMuted.withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'لم يتم العثور على بدائل أخرى مسجلة لهذا الصنف حاليًا.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'يمكنك استشارة الصيدلي حول البديل الأنسب لنفس التركيبة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: textMuted),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: items.length + (_hasNext || _loadingMore ? 1 : 0),
                    itemBuilder: (_, idx) {
                      if (idx >= items.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final alt = items[idx];
                      final altPrice = alt.priceValue;
                      final double? saved = (srcPrice != null &&
                              altPrice != null &&
                              altPrice > 0 &&
                              srcPrice - altPrice >= 0.5)
                          ? (srcPrice - altPrice)
                          : null;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (saved != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 10, bottom: 4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.takenBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'أوفر بـ ${_formatDiff(saved)} ج.م',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.takenFg,
                                  ),
                                ),
                              ),
                            ),
                          DrugCard(
                            drug: alt,
                            isFavorite: widget.storage.isFavorite(alt.id),
                            onTap: () => _openDrug(alt),
                            onToggleFavorite: () =>
                                widget.storage.toggleFavorite(alt),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortChip(
    String label,
    _AltSort mode,
    Color surface,
    Color border,
    Color textPrimary,
  ) {
    final selected = _sort == mode;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _sort = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppPalette.primaryBlue : surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppPalette.primaryBlue : border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : textPrimary,
          ),
        ),
      ),
    );
  }
}
