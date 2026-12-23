import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../models/drug.dart';
import 'ocr_service.dart';

class AlternativesSearchResult {
  final Drug sourceDrug;
  final String activeLabel;
  final String searchQueryUsed;
  final List<Drug> alternatives;
  final int page;
  final int totalResults;
  final bool hasNext;
  final bool usedFallback;

  const AlternativesSearchResult({
    required this.sourceDrug,
    required this.activeLabel,
    required this.searchQueryUsed,
    required this.alternatives,
    required this.page,
    required this.totalResults,
    required this.hasNext,
    this.usedFallback = false,
  });
}

class DrugApiService {
  static const String _baseUrl = 'https://eg-drugs-api.mahmoudfalous.workers.dev';

  static final RegExp _barcodeRegex = RegExp(r'^\d{8,14}$');

  /// Single words that are purely packaging/form noise when standing alone.
  /// NOTE: Deliberately excludes brand modifiers like 'plus', 'back', 'extra',
  /// 'forte', 'max', 'pro', 'cold', 'flu' so multi-word names like
  /// "Hair Plus Back" or "Panadol Extra" stay 100% intact!
  static const Set<String> _noiseWords = {
    'tablets', 'tablet', 'tab', 'tabs', 'capsules', 'capsule', 'caps', 'cap',
    'syrup', 'cream', 'gel', 'ointment', 'drops', 'injection', 'ampoule', 'vial',
    'sachet', 'sachets', 'suppository', 'suspension', 'solution', 'spray', 'lotion',
    'scalp', 'shampoo', 'foam', 'wash', 'cleanser', 'serum', 'soap', 'bar',
    'oral', 'topical', 'external', 'internal', 'film', 'coated', 'fc', 'pack',
    'box', 'strip', 'blister', 'bottle', 'tube', 'jar', 'pharma',
    'pharmaceutical', 'pharmaceuticals', 'industries', 'egypt', 'cairo',
    'store', 'below', 'keep', 'reach', 'children', 'dose', 'dosage', 'each',
    'contains', 'for', 'use', 'only', 'men', 'women', 'adults', 'kids',
    'with', 'and', 'the', 'from', 'under', 'dry', 'place', 'usp', 'bp', 'ep',
    'mg', 'ml', 'gm', 'mcg', 'iu', 'mfg', 'exp', 'batch', 'lot', 'price',
    'egp', 'le', 'new', 'original', 'made',
    'أقراص', 'اقراص', 'قرص', 'كبسولات', 'كبسولة', 'شراب', 'كريم', 'جل', 'مرهم',
    'لوشن', 'فوم', 'شامبو', 'نقط', 'حقن', 'أمبول', 'امبول', 'أكياس', 'اكياس',
    'لبوس', 'معلق', 'محلول', 'بخاخ', 'يحفظ', 'بعيدا', 'الأطفال', 'الاطفال',
    'تحت', 'درجة', 'حرارة', 'للاستعمال', 'الظاهري', 'الخارجي', 'للرجال',
    'للنساء', 'فقط', 'شركة', 'مصر', 'للأدوية', 'للادوية', 'مجم', 'مل', 'جم',
    'سعر', 'جنيه', 'متناول', 'عن', 'في', 'من', 'على',
  };

  /// Boilerplate multi-word packaging lines to skip completely as brand titles.
  static const List<String> _boilerplateSubstrings = [
    'for external use',
    'for internal use',
    'for men only',
    'for women only',
    'for oral use',
    'keep out of reach',
    'store below',
    'store at',
    'do not exceed',
    'read the leaflet',
    'consult your doctor',
    'scalp lotion',
    'hair lotion',
    'film coated',
    'coated tablet',
    'hard gelatin',
    'each tablet contains',
    'each capsule contains',
    'each ml contains',
    'active ingredient',
    'manufactured by',
    'produced by',
    'للاستعمال الخارجي',
    'للاستعمال الظاهري',
    'يحفظ بعيدا',
    'يحفظ في مكان',
    'للرجال فقط',
    'للنساء فقط',
    'إنتاج شركة',
    'انتاج شركة',
  ];

  Future<DrugSearchResponse> _rawSearch(
    String query, {
    int page = 1,
    int limit = 20,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/search').replace(
      queryParameters: {
        'q': query,
        'page': '$page',
        'limit': '$limit',
      },
    );

    final resp = await http.get(uri, headers: {
      'Accept': 'application/json',
      'Cache-Control': 'no-cache',
      'User-Agent': 'DaleelAlDawa/2.4',
    }).timeout(const Duration(seconds: 18));

    if (resp.statusCode != 200) {
      throw Exception('تعذّر الاتصال بقاعدة البيانات (${resp.statusCode})');
    }

    final map = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final rawList = (map['results'] as List?) ?? const [];
    final drugs = rawList
        .whereType<Map<String, dynamic>>()
        .map(Drug.fromJson)
        .toList();
    final pag = (map['pagination'] as Map<String, dynamic>?) ?? const {};

    return DrugSearchResponse(
      query: query,
      results: drugs,
      page: (pag['page'] as num?)?.toInt() ?? page,
      totalResults: (pag['total_results'] as num?)?.toInt() ?? drugs.length,
      totalPages: (pag['total_pages'] as num?)?.toInt() ?? 1,
      hasNext: pag['has_next'] == true,
    );
  }

  /// Smart search supporting barcodes, exact phrases, AND hyphen/spacing
  /// variations (e.g., searching "Hair Plus Back" automatically finds
  /// "hair plus-back 5% lotion"!).
  Future<DrugSearchResponse> searchDrugs(
    String rawQuery, {
    int page = 1,
    int limit = 20,
  }) async {
    final query = rawQuery
        .replaceAll('%', '')
        .replaceAll(RegExp(r'[—–_]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (query.isEmpty) {
      return const DrugSearchResponse(
        query: '',
        results: [],
        page: 1,
        totalResults: 0,
        totalPages: 0,
        hasNext: false,
      );
    }

    if (_barcodeRegex.hasMatch(query) && page == 1) {
      final byBarcode = await lookupByBarcode(query);
      if (byBarcode != null) {
        return DrugSearchResponse(
          query: query,
          results: [byBarcode],
          page: 1,
          totalResults: 1,
          totalPages: 1,
          hasNext: false,
        );
      }
    }

    final primary = await _rawSearch(query, page: page, limit: limit);
    if (primary.results.isNotEmpty || page > 1) {
      return primary;
    }

    // Smart multi-word fallback for hyphenated or slightly different DB spellings
    final words = query.split(' ').where((w) => w.isNotEmpty).toList();
    if (words.length >= 2) {
      final variants = <String>{};

      // e.g. "Hair Plus Back" -> "Hair Plus-Back", "Hair-Plus Back", "Hair-Plus-Back"
      if (words.length == 3) {
        variants.add('${words[0]} ${words[1]}-${words[2]}');
        variants.add('${words[0]}-${words[1]} ${words[2]}');
        variants.add('${words[0]}-${words[1]}-${words[2]}');
      } else if (words.length == 2) {
        variants.add('${words[0]}-${words[1]}');
      }

      for (final v in variants) {
        try {
          final resp = await _rawSearch(v, page: 1, limit: limit);
          if (resp.results.isNotEmpty) {
            return DrugSearchResponse(
              query: query,
              results: resp.results,
              page: resp.page,
              totalResults: resp.totalResults,
              totalPages: resp.totalPages,
              hasNext: resp.hasNext,
            );
          }
        } catch (_) {}
      }

      // Broaden with first 2 words (or first word) and rank results that match all words!
      final prefixQueries = <String>[
        if (words.length >= 3) '${words[0]} ${words[1]}',
        words.firstWhere((w) => w.length >= 3 && !_noiseWords.contains(w.toLowerCase()),
            orElse: () => words.first),
      ];

      final normTokens = words
          .map((w) => w.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0621-\u064a]'), ''))
          .where((w) => w.length >= 2)
          .toList();

      for (final pq in prefixQueries.toSet()) {
        if (pq.length < 3) continue;
        try {
          final broad = await _rawSearch(pq, page: 1, limit: 40);
          if (broad.results.isEmpty) continue;

          final exactAll = <Drug>[];
          final partial = <Drug>[];
          for (final d in broad.results) {
            final hay = '${d.name} ${d.arabic} ${d.active}'
                .toLowerCase()
                .replaceAll(RegExp(r'[-_/]+'), ' ');
            final matchedCount = normTokens.where((t) => hay.contains(t)).length;
            if (matchedCount == normTokens.length) {
              exactAll.add(d);
            } else if (matchedCount >= math.max(1, normTokens.length - 1)) {
              partial.add(d);
            }
          }

          final ranked = exactAll.isNotEmpty ? exactAll : partial;
          if (ranked.isNotEmpty) {
            return DrugSearchResponse(
              query: query,
              results: ranked.take(limit).toList(),
              page: 1,
              totalResults: ranked.length,
              totalPages: 1,
              hasNext: false,
            );
          }
        } catch (_) {}
      }
    }

    return primary;
  }

  /// Extracts normalized individual active ingredients from a drug's active field.
  static List<String> extractActiveIngredients(String active) {
    final cleaned = active
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\b\d+(\.\d+)?\s*(%|mg|ml|gm|g|mcg|iu)\b', caseSensitive: false), ' ')
        .trim();
    if (cleaned.isEmpty) return const [];
    final parts = cleaned
        .split(RegExp(r'[+,/&;]+'))
        .map((p) => p.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((p) => p.length >= 3)
        .toList();
    return parts;
  }

  /// Extracts a clean base token from the drug name when active ingredient is missing
  /// (e.g. "noradrenaline 2mg/ml 50 amp (vitaris)" -> "noradrenaline").
  static String buildFallbackQueryForDrug(Drug drug) {
    final source = drug.name.isNotEmpty ? drug.name : drug.arabic;
    var cleaned = source
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\b\d+(\.\d+)?\s*(%|mg|ml|gm|g|mcg|iu|tab|tabs|cap|caps|amp|vial|مجم|مل|جم|قرص|اقراص|أقراص|امبولة|أمبولة)?\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'[^\p{L}\s\-]+', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final tokens = cleaned
        .split(' ')
        .map((t) => t.trim())
        .where((t) => t.length >= 3 && !_noiseWords.contains(t.toLowerCase()))
        .toList();
    if (tokens.isEmpty) return drug.displayName;
    return tokens.first;
  }

  /// Searches real alternatives for a drug:
  /// 1) Exact active ingredient match (excluding the exact same drug ID).
  /// 2) Smart fallback for parenthetical or multi-ingredient actives.
  /// 3) Clean name-based fallback if the DB record has an empty active field.
  Future<AlternativesSearchResult> searchAlternatives(
    Drug drug, {
    int page = 1,
    int limit = 25,
    String? overrideQuery,
  }) async {
    final activeRaw = drug.active.trim();
    final activeLabel = activeRaw.isNotEmpty
        ? activeRaw
        : buildFallbackQueryForDrug(drug);

    // Continuation page for an already-selected query
    if (page > 1 && overrideQuery != null && overrideQuery.isNotEmpty) {
      final resp = await _rawSearch(overrideQuery, page: page, limit: limit);
      final filtered = resp.results.where((d) => d.id != drug.id).toList();
      return AlternativesSearchResult(
        sourceDrug: drug,
        activeLabel: activeLabel,
        searchQueryUsed: overrideQuery,
        alternatives: filtered,
        page: resp.page,
        totalResults: math.max(0, resp.totalResults - 1),
        hasNext: resp.hasNext && filtered.isNotEmpty,
      );
    }

    // 1. Primary exact active ingredient search
    if (activeRaw.isNotEmpty) {
      final exact = await _rawSearch(activeRaw, page: 1, limit: limit);
      final exactAlts = exact.results.where((d) => d.id != drug.id).toList();
      if (exactAlts.length >= 2 || exact.hasNext) {
        return AlternativesSearchResult(
          sourceDrug: drug,
          activeLabel: activeRaw,
          searchQueryUsed: activeRaw,
          alternatives: exactAlts,
          page: 1,
          totalResults: math.max(exactAlts.length, exact.totalResults - (exact.results.any((d) => d.id == drug.id) ? 1 : 0)),
          hasNext: exact.hasNext,
        );
      }

      // 2. Smart fallback: cleaned active without parentheses & component overlap
      final parts = extractActiveIngredients(activeRaw);
      final collected = <int, Drug>{};
      for (final d in exactAlts) {
        collected[d.id] = d;
      }

      final cleanedJoined = parts.join('+');
      if (cleanedJoined.isNotEmpty &&
          cleanedJoined.toLowerCase() != activeRaw.toLowerCase()) {
        try {
          final rClean = await _rawSearch(cleanedJoined, page: 1, limit: limit);
          for (final d in rClean.results) {
            if (d.id != drug.id) collected[d.id] = d;
          }
        } catch (_) {}
      }

      if (collected.length < 3 && parts.isNotEmpty) {
        // Search using the most specific active components and rank by overlap
        final sortedParts = List<String>.from(parts)
          ..sort((a, b) => b.length.compareTo(a.length));
        for (final part in sortedParts.take(2)) {
          try {
            final rPart = await _rawSearch(part, page: 1, limit: 40);
            for (final d in rPart.results) {
              if (d.id != drug.id) collected[d.id] = d;
            }
          } catch (_) {}
        }
      }

      if (collected.isNotEmpty) {
        final lowerParts = parts.map((p) => p.toLowerCase()).toList();
        final ranked = collected.values.toList()
          ..sort((a, b) {
            final aAct = a.active.toLowerCase();
            final bAct = b.active.toLowerCase();
            final aExact = aAct == activeRaw.toLowerCase() ? 1 : 0;
            final bExact = bAct == activeRaw.toLowerCase() ? 1 : 0;
            if (aExact != bExact) return bExact.compareTo(aExact);
            final aHits = lowerParts.where((p) => aAct.contains(p)).length;
            final bHits = lowerParts.where((p) => bAct.contains(p)).length;
            if (aHits != bHits) return bHits.compareTo(aHits);
            final ap = a.priceValue ?? 999999;
            final bp = b.priceValue ?? 999999;
            return ap.compareTo(bp);
          });
        return AlternativesSearchResult(
          sourceDrug: drug,
          activeLabel: activeRaw,
          searchQueryUsed: activeRaw,
          alternatives: ranked,
          page: 1,
          totalResults: ranked.length,
          hasNext: false,
          usedFallback: exactAlts.length < ranked.length,
        );
      }

      return AlternativesSearchResult(
        sourceDrug: drug,
        activeLabel: activeRaw,
        searchQueryUsed: activeRaw,
        alternatives: exactAlts,
        page: 1,
        totalResults: exactAlts.length,
        hasNext: false,
      );
    }

    // 3. Fallback when drug.active is empty (e.g., Noradrenaline)
    final fallbackQ = buildFallbackQueryForDrug(drug);
    final resp = await searchDrugs(fallbackQ, page: 1, limit: limit);
    final alts = resp.results.where((d) => d.id != drug.id).toList();
    return AlternativesSearchResult(
      sourceDrug: drug,
      activeLabel: fallbackQ,
      searchQueryUsed: fallbackQ,
      alternatives: alts,
      page: 1,
      totalResults: math.max(alts.length, resp.totalResults - (resp.results.any((d) => d.id == drug.id) ? 1 : 0)),
      hasNext: resp.hasNext && alts.isNotEmpty,
      usedFallback: true,
    );
  }

  /// Fetches the latest live drug record & price directly from the API by ID
  /// so cached history/favorites entries never stay stuck on outdated prices.
  Future<Drug?> getDrugById(int id) async {
    if (id <= 0) return null;
    final uri = Uri.parse('$_baseUrl/v1/drugs/$id');
    final resp = await http.get(uri, headers: {
      'Accept': 'application/json',
      'Cache-Control': 'no-cache',
      'User-Agent': 'DaleelAlDawa/2.4',
    }).timeout(const Duration(seconds: 15));

    if (resp.statusCode != 200) return null;
    final map = jsonDecode(utf8.decode(resp.bodyBytes));
    if (map is Map<String, dynamic>) {
      if (map['drug'] is Map<String, dynamic>) {
        return Drug.fromJson(map['drug'] as Map<String, dynamic>);
      }
      if (map.containsKey('id') || map.containsKey('name')) {
        return Drug.fromJson(map);
      }
    }
    return null;
  }

  Future<Drug?> lookupByBarcode(String barcode) async {
    final clean = barcode.replaceAll(RegExp(r'[^0-9A-Za-z-]'), '');
    if (clean.isEmpty) return null;

    final uri = Uri.parse('$_baseUrl/v1/barcode/$clean');
    final resp = await http.get(uri, headers: {
      'Accept': 'application/json',
      'User-Agent': 'DaleelAlDawa/2.0',
    }).timeout(const Duration(seconds: 15));

    if (resp.statusCode == 404) return null;
    if (resp.statusCode != 200) return null;

    final map = jsonDecode(utf8.decode(resp.bodyBytes));
    if (map is Map<String, dynamic>) {
      if (map['drug'] is Map<String, dynamic>) {
        return Drug.fromJson(map['drug'] as Map<String, dynamic>);
      }
      if (map.containsKey('id') || map.containsKey('name')) {
        return Drug.fromJson(map);
      }
    }
    return null;
  }

  static bool _containsArabic(String s) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(s);

  static bool _isBoilerplateLine(String lineLower) {
    for (final phrase in _boilerplateSubstrings) {
      if (lineLower.contains(phrase)) return true;
    }
    final words = lineLower
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return true;
    // If EVERY word in the line is a pure noise/dosage-form word -> skip
    final meaningful = words.where((w) {
      final clean = w.replaceAll(RegExp(r'[^a-z\u0621-\u064a]'), '');
      return clean.length >= 2 && !_noiseWords.contains(clean);
    }).toList();
    return meaningful.isEmpty;
  }

  /// Cleans an OCR visual line into a searchable full brand phrase (preserving
  /// multi-word names like "Hair Plus Back" intact instead of splitting them!).
  static String _cleanLineToPhrase(String raw) {
    var s = raw
        .replaceAll(RegExp(r'[—–_~|=•*#@™®©]+'), ' ')
        .replaceAll(RegExp(r'\b\d+(\.\d+)?\s*(%|mg|ml|gm|g|mcg|iu|مجم|مل|جم)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s\-]+', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Trim leading/trailing hyphens or pure numbers
    s = s.replaceAll(RegExp(r'^[\-\d\s]+|[\-\s]+$'), '').trim();
    // Strip trailing dosage-form words like "lotion", "tablets", "cream" if preceded by brand words
    final tokens = s.split(' ').where((t) => t.isNotEmpty).toList();
    while (tokens.length > 1 && _noiseWords.contains(tokens.last.toLowerCase())) {
      tokens.removeLast();
    }
    while (tokens.length > 1 && _noiseWords.contains(tokens.first.toLowerCase())) {
      tokens.removeAt(0);
    }
    return tokens.join(' ').trim();
  }

  /// Extracts ranked Egyptian drug name candidates from PP-OCRv5 recognized text & boxes.
  /// Keeps FULL multi-word brand names together (e.g. "Hair Plus Back" as #1!)
  /// ranked by visual prominence (largest font height * confidence), followed by
  /// secondary phrases/active ingredients (e.g. "Minoxidil"), and single tokens last.
  static List<String> extractMedicineCandidates(
    String ocrText, {
    List<OcrTextBox> boxes = const [],
  }) {
    final candidates = <String>[];
    final seen = <String>{};

    void add(String value) {
      final cleaned = value
          .replaceAll('%', '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .replaceAll(RegExp(r'^[-_.,:;()]+|[-_.,:;()]+$'), '')
          .trim();
      final key = cleaned.toLowerCase();
      if (cleaned.length < 3 || seen.contains(key)) return;
      if (!_barcodeRegex.hasMatch(cleaned)) {
        if (_noiseWords.contains(key)) return;
        if (_isBoilerplateLine(key)) return;
      }
      seen.add(key);
      candidates.add(cleaned);
    }

    // 1. Check for 12-14 digit EAN barcodes first
    for (final m in RegExp(r'\b\d{12,14}\b').allMatches(ocrText)) {
      add(m.group(0)!);
    }

    // 2. Group OcrTextBoxes into visual lines and rank by prominence (largest text first!)
    final rankedLines = <({String text, double score})>[];
    if (boxes.isNotEmpty) {
      final sorted = List<OcrTextBox>.from(boxes)
        ..sort((a, b) => (a.y + a.h * 0.5).compareTo(b.y + b.h * 0.5));
      final rows = <List<OcrTextBox>>[];
      for (final b in sorted) {
        final cy = b.y + b.h * 0.5;
        var placed = false;
        for (final row in rows) {
          final avgCy =
              row.map((e) => e.y + e.h * 0.5).reduce((a, c) => a + c) / row.length;
          final avgH =
              row.map((e) => e.h).reduce((a, c) => a + c) / row.length;
          final minH = math.max(0.004, math.min(avgH, b.h));
          final maxH = math.max(avgH, b.h);
          if ((maxH / minH) < 2.25 && (cy - avgCy).abs() < avgH * 0.60) {
            row.add(b);
            placed = true;
            break;
          }
        }
        if (!placed) rows.add([b]);
      }

      for (final row in rows) {
        final isArabic = row.any((b) => _containsArabic(b.text));
        row.sort((a, b) => isArabic
            ? (b.x + b.w).compareTo(a.x + a.w)
            : a.x.compareTo(b.x));
        final lineText = row.map((e) => e.text.trim()).where((s) => s.isNotEmpty).join(' ');
        final avgH = row.map((e) => e.h).reduce((a, c) => a + c) / row.length;
        final avgConf =
            row.map((e) => e.confidence).reduce((a, c) => a + c) / row.length;
        // Biggest font height & highest confidence wins (e.g. "Hair Plus Back"!)
        final prominence = avgH * (0.4 + avgConf);
        rankedLines.add((text: lineText, score: prominence));
      }
      rankedLines.sort((a, b) => b.score.compareTo(a.score));
    }

    // 3. Add FULL visual lines first (e.g. "Hair Plus Back", "Minoxidil")
    for (final rl in rankedLines) {
      final phrase = _cleanLineToPhrase(rl.text);
      if (phrase.isNotEmpty && phrase.split(' ').length <= 5) {
        add(phrase);
      }
    }

    // 4. Also add cleaned lines from raw ocrText (in case boxes wasn't passed)
    for (final rawLine in ocrText.split('\n')) {
      final phrase = _cleanLineToPhrase(rawLine);
      if (phrase.isNotEmpty && phrase.split(' ').length <= 5) {
        add(phrase);
      }
    }

    // 5. Add 2-word prefixes of long multi-word phrases (e.g. "Hair Plus")
    final existingPhrases = List<String>.from(candidates);
    for (final p in existingPhrases) {
      final parts = p.split(' ');
      if (parts.length >= 3) {
        add('${parts[0]} ${parts[1]}');
      }
    }

    // 6. Add distinctive single words (length >= 5, e.g. "Minoxidil") as backup chips
    for (final m in RegExp(r'[A-Za-z][A-Za-z\-]{4,}').allMatches(ocrText)) {
      final token = m.group(0)!;
      if (RegExp(r'^\d+(mg|ml|gm|mcg)$', caseSensitive: false).hasMatch(token)) {
        continue;
      }
      add(token);
    }
    for (final m in RegExp(r'[\u0621-\u064A]{4,}').allMatches(ocrText)) {
      add(m.group(0)!);
    }

    return candidates.take(10).toList();
  }
}
