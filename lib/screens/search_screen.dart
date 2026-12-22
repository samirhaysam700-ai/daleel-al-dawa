import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/drug.dart';
import '../services/drug_api_service.dart';
import '../services/local_storage_service.dart';
import '../services/ocr_service.dart';
import '../widgets/drug_card.dart';
import '../widgets/drug_details_sheet.dart';

class SearchScreen extends StatefulWidget {
  final LocalStorageService storage;
  final ValueNotifier<String?> externalQuery;

  const SearchScreen({
    super.key,
    required this.storage,
    required this.externalQuery,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final DrugApiService _api = DrugApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final ImagePicker _picker = ImagePicker();

  static const List<String> _quickChips = [
    'Concor',
    'Panadol',
    'Augmentin',
    'Cataflam',
    'باراسيتامول',
    'Antinal',
    'Alphintern',
  ];

  List<Drug> _results = [];
  String _activeQuery = '';
  int _page = 1;
  int _totalResults = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _error;
  int _requestId = 0;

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
    _runSearch('concor', recordHistory: false);
  }

  @override
  void dispose() {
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

  Future<void> _runSearch(
    String rawQuery, {
    bool recordHistory = true,
    bool fromPhoto = false,
  }) async {
    final q = rawQuery.replaceAll('%', '').trim();
    if (q.isEmpty) return;

    final reqId = ++_requestId;
    _searchCtrl.text = q;

    setState(() {
      _activeQuery = q;
      _page = 1;
      _results = [];
      _totalResults = 0;
      _hasNext = false;
      _loading = true;
      _error = null;
    });

    if (recordHistory) {
      widget.storage.addSearchHistory(q, fromPhoto: fromPhoto);
    }

    try {
      final resp = await _api.searchDrugs(q, page: 1, limit: 20);
      if (!mounted || reqId != _requestId) return;
      setState(() {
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
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF141C27),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'البحث بصورة علبة الدواء',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'استخراج النص العربي والإنجليزي محليًا بدقة عالية (PP-OCRv5)',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF93A3B8)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(ctx, ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('تصوير بالكاميرا'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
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
              _scanStatus = 'تحميل نموذج الذكاء الاصطناعي لمرة واحدة ($mbDone / $mbAll MB)...';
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
      final candidates = DrugApiService.extractMedicineCandidates(ocr.text);
      if (candidates.isEmpty) {
        setState(() {
          _scanning = false;
          _scanStatus = 'لم يتم العثور على اسم دواء واضح في الصورة، جرّب إضاءة أوضح.';
        });
        return;
      }

      // Try candidates in order until one yields results from the Egyptian drug DB
      String bestQuery = candidates.first;
      for (final cand in candidates.take(4)) {
        try {
          final check = await _api.searchDrugs(cand, page: 1, limit: 1);
          if (check.results.isNotEmpty) {
            bestQuery = cand;
            break;
          }
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _scanning = false;
        _ocrCandidates = candidates;
        _scanStatus = 'تم استخراج النص من الصورة — اضغط أي كلمة للبحث بها:';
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
          onSearchAlternatives: (active) => _runSearch(active, recordHistory: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SafeArea(
      child: Column(
        children: [
          // Top header & search bar
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0C1118),
              border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.07))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [cs.primary, const Color(0xFF38BDF8)]),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(Icons.medication_rounded, color: Color(0xFF04201C), size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'دليل الدواء',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                          ),
                          Text(
                            'أكثر من 27,600 دواء مصري بالأسعار',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF93A3B8)),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _scanning ? null : _pickAndScanPhoto,
                      icon: const Icon(Icons.camera_alt_rounded, size: 18),
                      label: const Text('بالصورة', style: TextStyle(fontWeight: FontWeight.w800)),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (v) => _runSearch(v, recordHistory: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم (عربي/إنجليزي)، المادة الفعالة أو الباركود...',
                    hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xFF93A3B8)),
                    filled: true,
                    fillColor: const Color(0xFF1C2635),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF14B8A6)),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_searchCtrl.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 19),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          ),
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: IconButton.filled(
                            icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                            onPressed: () => _runSearch(_searchCtrl.text, recordHistory: true),
                          ),
                        ),
                      ],
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _quickChips.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 7),
                    itemBuilder: (_, i) {
                      final chip = _quickChips[i];
                      final selected = _activeQuery.toLowerCase() == chip.toLowerCase();
                      return ChoiceChip(
                        label: Text(chip, style: const TextStyle(fontSize: 12.5)),
                        selected: selected,
                        onSelected: (_) => _runSearch(chip, recordHistory: true),
                        visualDensity: VisualDensity.compact,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // OCR Scan Result Banner
          if (_scanning || _scannedImagePath != null)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFF141C27),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_scannedImagePath != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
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
                                color: Color(0xFF38BDF8),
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
                          icon: const Icon(Icons.close_rounded, size: 19, color: Colors.white54),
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

          // Status line
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _activeQuery.isEmpty ? 'ابدأ البحث عن دواء' : 'نتائج: "$_activeQuery"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF93A3B8)),
                  ),
                ),
                if (_results.isNotEmpty)
                  Text(
                    '${_results.length} من $_totalResults دواء',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF5EEAD4)),
                  ),
              ],
            ),
          ),

          // Results list
          Expanded(
            child: AnimatedBuilder(
              animation: widget.storage,
              builder: (_, __) {
                if (_error != null && _results.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wifi_off_rounded, size: 48, color: Color(0xFFF43F5E)),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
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
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'لا توجد نتائج مطابقة. جرّب كلمة أقصر أو الاسم الإنجليزي للدواء.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF93A3B8)),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 28),
                  itemCount: _results.length + (_hasNext || _loading ? 1 : 0),
                  itemBuilder: (_, index) {
                    if (index >= _results.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final drug = _results[index];
                    return DrugCard(
                      drug: drug,
                      isFavorite: widget.storage.isFavorite(drug.id),
                      onTap: () => _openDetails(drug),
                      onToggleFavorite: () => widget.storage.toggleFavorite(drug),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
