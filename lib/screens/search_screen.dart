import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/drug.dart';
import '../services/drug_api_service.dart';
import '../services/local_storage_service.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';
import '../widgets/drug_card.dart';
import 'alternatives_screen.dart';
import 'drug_detail_screen.dart';
import 'favorites_screen.dart';

class SearchScreen extends StatefulWidget {
  final LocalStorageService storage;
  final ValueNotifier<String?> externalQuery;
  final void Function(String query)? onSearchAlternatives;

  const SearchScreen({
    super.key,
    required this.storage,
    required this.externalQuery,
    this.onSearchAlternatives,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final DrugApiService _api = DrugApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final ImagePicker _picker = ImagePicker();
  Timer? _debounce;

  List<Drug> _results = [];
  String _activeQuery = '';
  int _page = 1;
  int _totalResults = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _error;
  int _requestId = 0;

  // Alternatives search mode state (prominent toggle at the top!)
  bool _alternativesMode = false;
  Drug? _altSourceDrug;
  List<Drug> _altSourceMatches = [];
  String _altActiveLabel = '';
  String _altQueryUsed = '';

  // Photo OCR state (PP-OCRv5 ONNX — same engine as Warda Editor)
  bool _scanning = false;
  String _scanStatus = '';
  double? _modelDownloadProgress;
  String? _scannedImagePath;
  List<String> _ocrCandidates = [];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    widget.externalQuery.addListener(_handleExternalQuery);
    // Intentionally starts clean & blank (no default search on startup)
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.externalQuery.removeListener(_handleExternalQuery);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _handleExternalQuery() {
    final q = widget.externalQuery.value;
    if (q != null && q.trim().isNotEmpty) {
      widget.externalQuery.value = null;
      _runSearch(q, recordHistory: true);
    }
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 360) {
      if (_hasNext && !_loading && _activeQuery.isNotEmpty) {
        _loadNextPage();
      }
    }
  }

  void _resetToCleanState() {
    _debounce?.cancel();
    _requestId++;
    _searchCtrl.clear();
    setState(() {
      _activeQuery = '';
      _results = [];
      _totalResults = 0;
      _hasNext = false;
      _loading = false;
      _error = null;
      _scannedImagePath = null;
      _ocrCandidates = [];
      _altSourceDrug = null;
      _altSourceMatches = [];
      _altActiveLabel = '';
      _altQueryUsed = '';
    });
  }

  void _setAlternativesMode(bool enabled) {
    if (_alternativesMode == enabled) return;
    setState(() {
      _alternativesMode = enabled;
      _altSourceDrug = null;
      _altSourceMatches = [];
      _altActiveLabel = '';
      _altQueryUsed = '';
    });
    final currentText = _searchCtrl.text.trim();
    if (currentText.length >= 2) {
      _runSearch(currentText, recordHistory: false, updateTextField: false);
    } else if (!enabled && _activeQuery.isEmpty) {
      _resetToCleanState();
    }
  }

  void _openAlternativesForDrug(Drug drug) {
    widget.storage.addSearchHistory(drug.displayName, drug: drug);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AlternativesScreen(
          sourceDrug: drug,
          storage: widget.storage,
          onSearchAlternatives: (active) => _runSearch(active, recordHistory: true),
        ),
      ),
    );
  }

  Future<void> _selectAltSourceDrug(Drug drug) async {
    final reqId = ++_requestId;
    setState(() {
      _altSourceDrug = drug;
      _loading = true;
      _error = null;
    });
    try {
      final altRes = await _api.searchAlternatives(drug, page: 1, limit: 30);
      if (!mounted || reqId != _requestId) return;
      final sorted = List<Drug>.from(altRes.alternatives)
        ..sort((a, b) => (a.priceValue ?? 999999).compareTo(b.priceValue ?? 999999));
      setState(() {
        _results = sorted;
        _totalResults = altRes.totalResults;
        _hasNext = altRes.hasNext;
        _page = altRes.hasNext ? 2 : 1;
        _altActiveLabel = altRes.activeLabel;
        _altQueryUsed = altRes.searchQueryUsed;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.replaceAll('%', '').trim();
    if (trimmed.isEmpty) {
      _requestId++;
      setState(() {
        _activeQuery = '';
        _results = [];
        _totalResults = 0;
        _hasNext = false;
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {});
    if (trimmed.length < 2) return;

    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      _runSearch(
        trimmed,
        recordHistory: false,
        updateTextField: false,
        keepExistingWhileLoading: true,
      );
    });
  }

  Future<void> _runSearch(
    String rawQuery, {
    bool recordHistory = true,
    bool fromPhoto = false,
    bool updateTextField = true,
    bool keepExistingWhileLoading = false,
  }) async {
    _debounce?.cancel();
    final q = rawQuery.replaceAll('%', '').trim();
    if (q.isEmpty) {
      _resetToCleanState();
      return;
    }

    final reqId = ++_requestId;
    if (updateTextField) {
      _searchCtrl.text = q;
      _searchCtrl.selection = TextSelection.collapsed(offset: q.length);
    }

    setState(() {
      _activeQuery = q;
      _page = 1;
      if (!keepExistingWhileLoading) {
        _results = [];
        _totalResults = 0;
      }
      _hasNext = false;
      _loading = true;
      _error = null;
    });

    try {
      if (_alternativesMode) {
        final matchResp = await _api.searchDrugs(q, page: 1, limit: 12);
        if (!mounted || reqId != _requestId) return;
        if (matchResp.results.isEmpty) {
          setState(() {
            _altSourceDrug = null;
            _altSourceMatches = [];
            _altActiveLabel = '';
            _altQueryUsed = '';
            _results = [];
            _totalResults = 0;
            _hasNext = false;
            _loading = false;
          });
          return;
        }
        final source = matchResp.results.firstWhere(
          (d) => d.active.isNotEmpty,
          orElse: () => matchResp.results.first,
        );
        if (recordHistory) {
          widget.storage.addSearchHistory(q, fromPhoto: fromPhoto, drug: source);
        }
        final altRes = await _api.searchAlternatives(source, page: 1, limit: 30);
        if (!mounted || reqId != _requestId) return;
        final sorted = List<Drug>.from(altRes.alternatives)
          ..sort((a, b) => (a.priceValue ?? 999999).compareTo(b.priceValue ?? 999999));
        setState(() {
          _altSourceDrug = source;
          _altSourceMatches = matchResp.results.take(6).toList();
          _altActiveLabel = altRes.activeLabel;
          _altQueryUsed = altRes.searchQueryUsed;
          _results = sorted;
          _totalResults = altRes.totalResults;
          _hasNext = altRes.hasNext;
          _page = altRes.hasNext ? 2 : 1;
          _loading = false;
        });
        return;
      }

      final resp = await _api.searchDrugs(q, page: 1, limit: 20);
      if (!mounted || reqId != _requestId) return;
      if (recordHistory) {
        widget.storage.addSearchHistory(
          q,
          fromPhoto: fromPhoto,
          drug: resp.results.isNotEmpty ? resp.results.first : null,
        );
      }
      setState(() {
        _altSourceDrug = null;
        _altSourceMatches = [];
        _altActiveLabel = '';
        _altQueryUsed = '';
        _results = resp.results;
        _totalResults = resp.totalResults;
        _hasNext = resp.hasNext;
        _page = resp.hasNext ? 2 : 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadNextPage() async {
    final reqId = _requestId;
    setState(() => _loading = true);
    try {
      if (_alternativesMode && _altSourceDrug != null && _altQueryUsed.isNotEmpty) {
        final altRes = await _api.searchAlternatives(
          _altSourceDrug!,
          page: _page,
          limit: 30,
          overrideQuery: _altQueryUsed,
        );
        if (!mounted || reqId != _requestId) return;
        final existingIds = _results.map((d) => d.id).toSet();
        final fresh =
            altRes.alternatives.where((d) => !existingIds.contains(d.id)).toList();
        setState(() {
          _results.addAll(fresh);
          _totalResults = altRes.totalResults;
          _hasNext = altRes.hasNext && fresh.isNotEmpty;
          if (_hasNext) _page += 1;
          _loading = false;
        });
        return;
      }

      final resp = await _api.searchDrugs(_activeQuery, page: _page, limit: 20);
      if (!mounted || reqId != _requestId) return;
      final existingIds = _results.map((d) => d.id).toSet();
      final fresh = resp.results.where((d) => !existingIds.contains(d.id)).toList();
      setState(() {
        _results.addAll(fresh);
        _totalResults = resp.totalResults;
        _hasNext = resp.hasNext && fresh.isNotEmpty;
        if (_hasNext) _page += 1;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || reqId != _requestId) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _pickAndScanPhoto() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'البحث بصورة علبة الدواء',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'استخراج النص العربي والإنجليزي محليًا بدقة عالية (PP-OCRv5)',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? AppPalette.darkMuted : AppPalette.lightMuted,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(ctx, ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('تصوير بالكاميرا'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(ctx, ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('اختيار من المعرض'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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

    if (source == null) return;
    final picked = await _picker.pickImage(source: source, imageQuality: 92);
    if (picked == null || !mounted) return;

    setState(() {
      _scanning = true;
      _scannedImagePath = picked.path;
      _ocrCandidates = [];
      _modelDownloadProgress = null;
      _scanStatus = 'جاري تجهيز محرك قراءة النصوص (PP-OCRv5)...';
    });

    try {
      final ocr = await OcrService.recognizeImage(
        picked.path,
        onModelDownloadProgress: (p, received, total) {
          if (!mounted) return;
          if (p < 1.0) {
            final mbDone = (received / (1024 * 1024)).toStringAsFixed(1);
            final mbAll = (total / (1024 * 1024)).toStringAsFixed(1);
            setState(() {
              _modelDownloadProgress = p;
              _scanStatus = 'تحميل نموذج قراءة النصوص لمرة واحدة ($mbDone / $mbAll MB)...';
            });
          } else {
            setState(() {
              _modelDownloadProgress = null;
              _scanStatus = 'جاري استخراج اسم الدواء من الصورة...';
            });
          }
        },
      );

      if (!mounted) return;
      final candidates = DrugApiService.extractMedicineCandidates(
        ocr.text,
        boxes: ocr.boxes,
      );
      if (candidates.isEmpty) {
        setState(() {
          _scanning = false;
          _scanStatus = 'لم يتم العثور على اسم دواء واضح في الصورة، جرّب إضاءة أوضح.';
        });
        return;
      }

      String bestQuery = candidates.first;
      for (final cand in candidates.take(5)) {
        try {
          final check = await _api.searchDrugs(cand, page: 1, limit: 1);
          if (check.results.isNotEmpty) {
            bestQuery = cand;
            break;
          }
        } catch (_) {}
      }

      if (!mounted) return;
      final rotNote = ocr.rotationDeg != 0
          ? ' (تم تعديل اتجاه الصورة ${ocr.rotationDeg}° تلقائياً)'
          : '';
      setState(() {
        _scanning = false;
        _ocrCandidates = candidates;
        _scanStatus = 'تم استخراج النص من الصورة$rotNote — اضغط أي جملة للبحث بها:';
      });
      await _runSearch(bestQuery, recordHistory: true, fromPhoto: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _modelDownloadProgress = null;
        _scanStatus = 'تعذّر قراءة الصورة: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  void _openDetails(Drug drug, {bool fromPhoto = false}) {
    widget.storage.addSearchHistory(
      drug.displayName,
      fromPhoto: fromPhoto,
      drug: drug,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DrugDetailScreen(
          drug: drug,
          storage: widget.storage,
          onSearchAlternatives: (active) => _runSearch(active, recordHistory: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final inputBg = isDark ? AppPalette.darkSurfaceAlt : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final camBg = isDark ? AppPalette.darkNavIndicator : AppPalette.lightCompanyBg;

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return SafeArea(
      bottom: !keyboardOpen,
      child: Column(
        children: [
          // Original Clean Header (Logo right, Title center, Camera button left)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: AppPalette.primaryBlue.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'دليل الدواء',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedBuilder(
                  animation: widget.storage,
                  builder: (_, __) {
                    final favCount = widget.storage.favorites.length;
                    return Material(
                      color: camBg,
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => FavoritesScreen(
                                storage: widget.storage,
                                onSearchAlternatives: (q) {
                                  if (widget.onSearchAlternatives != null) {
                                    widget.onSearchAlternatives!(q);
                                  } else {
                                    _runSearch(q, recordHistory: true);
                                  }
                                },
                              ),
                            ),
                          );
                        },
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Badge(
                              isLabelVisible: favCount > 0,
                              backgroundColor: AppPalette.danger,
                              label: Text('$favCount'),
                              child: Icon(
                                favCount > 0
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: favCount > 0
                                    ? AppPalette.danger
                                    : AppPalette.primaryBlue,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),
                Material(
                  color: camBg,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: _scanning ? null : _pickAndScanPhoto,
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.camera_alt_rounded,
                        color: AppPalette.primaryBlue,
                        size: 23,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Original Spacious Rounded-Rectangle Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              decoration: BoxDecoration(
                color: inputBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _alternativesMode
                      ? const Color(0xFF10B981)
                      : border,
                  width: _alternativesMode ? 1.8 : 1.2,
                ),
              ),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) => _runSearch(v, recordHistory: true),
                onChanged: _onQueryChanged,
                style: TextStyle(fontSize: 15.5, color: textPrimary, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: _alternativesMode
                      ? 'اكتب اسم الدواء للبحث عن بدائله...'
                      : 'ابحث عن دواء...',
                  hintStyle: TextStyle(fontSize: 14.5, color: textMuted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  prefixIcon: Icon(
                    _alternativesMode
                        ? Icons.compare_arrows_rounded
                        : Icons.search_rounded,
                    color: _alternativesMode
                        ? const Color(0xFF10B981)
                        : textPrimary,
                    size: 23,
                  ),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_searchCtrl.text.isNotEmpty)
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 20, color: textMuted),
                          onPressed: _resetToCleanState,
                        ),
                      IconButton(
                        icon: Icon(
                          Icons.search_rounded,
                          color: _alternativesMode
                              ? const Color(0xFF10B981)
                              : AppPalette.primaryBlue,
                        ),
                        tooltip: 'بحث',
                        onPressed: () => _runSearch(_searchCtrl.text, recordHistory: true),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Prominent Top Action Bar: Search Drug vs Search Alternatives (clearly visible!)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Material(
                    color: !_alternativesMode
                        ? AppPalette.primaryBlue
                        : surface,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _setAlternativesMode(false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: !_alternativesMode
                                ? AppPalette.primaryBlue
                                : border,
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.medication_rounded,
                              size: 19,
                              color: !_alternativesMode
                                  ? Colors.white
                                  : AppPalette.primaryBlue,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'بحث عن دواء',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: !_alternativesMode
                                    ? Colors.white
                                    : textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Material(
                    color: _alternativesMode
                        ? const Color(0xFF10B981)
                        : (isDark
                            ? const Color(0xFF0E3A2F)
                            : const Color(0xFFE6F9F1)),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _setAlternativesMode(true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFF10B981),
                            width: _alternativesMode ? 1.6 : 1.3,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.compare_arrows_rounded,
                              size: 20,
                              color: _alternativesMode
                                  ? Colors.white
                                  : (isDark
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF047857)),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'البحث عن بدائل',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: _alternativesMode
                                    ? Colors.white
                                    : (isDark
                                        ? const Color(0xFF6EE7B7)
                                        : const Color(0xFF047857)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Subtle live-search progress indicator while typing
          if (_loading && _results.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: LinearProgressIndicator(minHeight: 2.5),
            ),

          // OCR Scan Result Banner
          if (_scanning || _scannedImagePath != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppPalette.primaryBlue.withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_scannedImagePath != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(_scannedImagePath!),
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                          ),
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _scanStatus,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.primaryBlue,
                              ),
                            ),
                            if (_scanning) ...[
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: _modelDownloadProgress,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!_scanning)
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 19, color: textMuted),
                          onPressed: () => setState(() {
                            _scannedImagePath = null;
                            _ocrCandidates = [];
                          }),
                        ),
                    ],
                  ),
                  if (_ocrCandidates.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _ocrCandidates.map((word) {
                        return ActionChip(
                          label: Text(word, style: const TextStyle(fontSize: 12.5)),
                          onPressed: () => _runSearch(word, recordHistory: true, fromPhoto: true),
                          visualDensity: VisualDensity.compact,
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),

          // Main Content Area
          Expanded(
            child: AnimatedBuilder(
              animation: widget.storage,
              builder: (_, __) {
                // Idle / Blank state (NO default search!)
                if (_activeQuery.isEmpty && !_loading) {
                  final recent = widget.storage.history;
                  if (recent.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                color: _alternativesMode
                                    ? (isDark
                                        ? const Color(0xFF0E3A2F)
                                        : const Color(0xFFE6F9F1))
                                    : camBg,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _alternativesMode
                                    ? Icons.compare_arrows_rounded
                                    : Icons.search_rounded,
                                size: 38,
                                color: _alternativesMode
                                    ? const Color(0xFF10B981)
                                    : AppPalette.primaryBlue,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _alternativesMode
                                  ? 'ابحث عن بدائل أي دواء'
                                  : 'ابحث عن أي دواء مصري',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _alternativesMode
                                  ? 'اكتب اسم الدواء (مثل دوليبران أو كونكور) لعرض جميع البدائل بنفس المادة الفعالة مرتّبة من الأرخص للأغلى'
                                  : 'اكتب الاسم بالعربي أو الإنجليزي أو المادة الفعالة أو اضغط أيقونة الكاميرا للبحث بالصورة',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: textMuted,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  // Clean recent searches section matching reference screenshot
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _alternativesMode
                                ? 'اضغط أي دواء لعرض بدائله فورًا'
                                : 'عمليات البحث الأخيرة',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: _alternativesMode
                                  ? const Color(0xFF10B981)
                                  : textPrimary,
                            ),
                          ),
                          if (!_alternativesMode)
                            TextButton(
                              onPressed: widget.storage.clearHistory,
                              child: const Text(
                                'مسح الكل',
                                style: TextStyle(
                                  color: AppPalette.danger,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...recent.take(12).map((item) {
                        if (item.drug != null) {
                          final d = item.drug!;
                          return Dismissible(
                            key: ValueKey('home_hist_${d.id}_${item.timestamp.millisecondsSinceEpoch}'),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => widget.storage.removeHistoryEntry(item),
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
                              isFavorite: widget.storage.isFavorite(d.id),
                              onTap: () => _alternativesMode
                                  ? _openAlternativesForDrug(d)
                                  : _openDetails(d, fromPhoto: item.fromPhoto),
                              onToggleFavorite: () => widget.storage.toggleFavorite(d),
                            ),
                          );
                        }
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: border),
                          ),
                          child: ListTile(
                            onTap: () => _runSearch(item.query, recordHistory: true),
                            leading: Icon(
                              item.fromPhoto ? Icons.camera_alt_rounded : Icons.history_rounded,
                              color: AppPalette.primaryBlue,
                              size: 21,
                            ),
                            title: Text(
                              item.query,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            trailing: IconButton(
                              icon: Icon(Icons.close_rounded, size: 18, color: textMuted),
                              onPressed: () => widget.storage.removeHistoryEntry(item),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                }

                if (_error != null && _results.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wifi_off_rounded, size: 48, color: AppPalette.danger),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: textPrimary)),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () => _runSearch(_activeQuery, recordHistory: false),
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (_loading && _results.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (_results.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _alternativesMode && _altSourceDrug != null
                            ? 'لا توجد بدائل أخرى مسجلة لـ "${_altSourceDrug!.displayName}" حاليًا.'
                            : 'لا توجد نتائج مطابقة لـ "$_activeQuery". جرّب كلمة أقصر أو الاسم الإنجليزي للدواء.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: textMuted, fontSize: 14.5),
                      ),
                    ),
                  );
                }

                final srcPrice = _alternativesMode ? _altSourceDrug?.priceValue : null;

                return Column(
                  children: [
                    if (_alternativesMode && _altSourceDrug != null)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0E3A2F)
                              : const Color(0xFFE6F9F1),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: const Color(0xFF10B981).withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.compare_arrows_rounded,
                                  color: Color(0xFF10B981),
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'بدائل: ${_altSourceDrug!.displayName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                ),
                                if (_altSourceDrug!.price.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        'EGP ${_altSourceDrug!.price}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (_altActiveLabel.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    'المادة الفعالة: ',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Expanded(
                                    child: Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        _altActiveLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.right,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? const Color(0xFF6EE7B7)
                                              : const Color(0xFF047857),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (_altSourceMatches.length > 1) ...[
                              const SizedBox(height: 8),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _altSourceMatches.map((m) {
                                    final selected = m.id == _altSourceDrug?.id;
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: selected
                                            ? null
                                            : () => _selectAltSourceDrug(m),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? const Color(0xFF10B981)
                                                : surface,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(
                                              color: selected
                                                  ? const Color(0xFF10B981)
                                                  : border,
                                            ),
                                          ),
                                          child: Text(
                                            m.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: selected
                                                  ? Colors.white
                                                  : textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _alternativesMode
                                  ? 'البدائل المتاحة (مرتّبة من الأرخص للأغلى)'
                                  : 'نتائج البحث عن: "$_activeQuery"',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: textMuted, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${_results.length} من $_totalResults',
                            style: TextStyle(
                              fontSize: 13,
                              color: _alternativesMode
                                  ? const Color(0xFF10B981)
                                  : AppPalette.primaryBlue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                        itemCount: _results.length + (_hasNext || _loading ? 1 : 0),
                        itemBuilder: (_, index) {
                          if (index >= _results.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 18),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final drug = _results[index];
                          final altPrice = drug.priceValue;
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
                                      'أوفر بـ ${saved == saved.roundToDouble() ? saved.toStringAsFixed(0) : saved.toStringAsFixed(2)} ج.م',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppPalette.takenFg,
                                      ),
                                    ),
                                  ),
                                ),
                              DrugCard(
                                drug: drug,
                                isFavorite: widget.storage.isFavorite(drug.id),
                                onTap: () => _openDetails(drug),
                                onToggleFavorite: () => widget.storage.toggleFavorite(drug),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
