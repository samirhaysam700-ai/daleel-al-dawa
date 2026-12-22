import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/drug.dart';

class DrugApiService {
  static const String _baseUrl = 'https://eg-drugs-api.mahmoudfalous.workers.dev';

  static final RegExp _barcodeRegex = RegExp(r'^\d{8,14}$');

  static const Set<String> _noiseWords = {
    'tablets', 'tablet', 'tab', 'tabs', 'capsules', 'capsule', 'caps', 'cap',
    'syrup', 'cream', 'gel', 'ointment', 'drops', 'injection', 'ampoule', 'vial',
    'sachet', 'sachets', 'suppository', 'suspension', 'solution', 'spray', 'lotion',
    'oral', 'film', 'coated', 'fc', 'pack', 'box', 'strip', 'blister', 'bottle',
    'pharma', 'pharmaceutical', 'pharmaceuticals', 'industries', 'egypt', 'cairo',
    'store', 'below', 'keep', 'reach', 'children', 'dose', 'dosage', 'each',
    'contains', 'for', 'use', 'only', 'with', 'and', 'the', 'plus', 'extra',
    'forte', 'retard', 'sr', 'xr', 'er', 'mr', 'cr', 'usp', 'bp', 'ep', 'mg', 'ml',
    'gm', 'mcg', 'iu', 'mfg', 'exp', 'batch', 'lot', 'price', 'egp', 'le',
    'أقراص', 'اقراص', 'قرص', 'كبسولات', 'كبسولة', 'شراب', 'كريم', 'جل', 'مرهم',
    'نقط', 'حقن', 'أمبول', 'امبول', 'أكياس', 'اكياس', 'لبوس', 'معلق', 'محلول',
    'يحفظ', 'بعيدا', 'الأطفال', 'الاطفال', 'تحت', 'درجة', 'حرارة', 'للاستعمال',
    'شركة', 'مصر', 'للأدوية', 'للادوية', 'مجم', 'مل', 'جم', 'سعر', 'جنيه',
  };

  Future<DrugSearchResponse> searchDrugs(
    String rawQuery, {
    int page = 1,
    int limit = 20,
  }) async {
    final query = rawQuery.replaceAll('%', '').trim();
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

    final uri = Uri.parse('$_baseUrl/v1/search').replace(
      queryParameters: {
        'q': query,
        'page': '$page',
        'limit': '$limit',
      },
    );

    final resp = await http.get(uri, headers: {
      'Accept': 'application/json',
      'User-Agent': 'DaleelAlDawa/1.0',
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

  Future<Drug?> lookupByBarcode(String barcode) async {
    final clean = barcode.replaceAll(RegExp(r'[^0-9A-Za-z-]'), '');
    if (clean.isEmpty) return null;

    final uri = Uri.parse('$_baseUrl/v1/barcode/$clean');
    final resp = await http.get(uri, headers: {
      'Accept': 'application/json',
      'User-Agent': 'DaleelAlDawa/1.0',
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

  /// Extracts ranked Egyptian drug name candidates from PP-OCRv5 recognized text.
  /// Prioritizes barcodes (13-digit EAN starting with 622), then prominent English/Arabic
  /// brand tokens while filtering packaging noise.
  static List<String> extractMedicineCandidates(String ocrText) {
    final candidates = <String>[];
    final seen = <String>{};

    void add(String value) {
      final cleaned = value.trim().replaceAll(RegExp(r'^[-_.,:;()]+|[-_.,:;()]+$'), '');
      final key = cleaned.toLowerCase();
      if (cleaned.length < 3 || seen.contains(key)) return;
      if (_noiseWords.contains(key)) return;
      seen.add(key);
      candidates.add(cleaned);
    }

    // 1. Check for EAN barcode numbers first
    for (final m in RegExp(r'\b\d{12,14}\b').allMatches(ocrText)) {
      add(m.group(0)!);
    }

    // 2. Extract prominent Latin words (medicine brand names are usually Latin on Egyptian boxes)
    for (final m in RegExp(r'[A-Za-z][A-Za-z0-9\-]{2,}').allMatches(ocrText)) {
      final token = m.group(0)!;
      if (RegExp(r'^\d+(mg|ml|gm|mcg)$', caseSensitive: false).hasMatch(token)) {
        continue;
      }
      add(token);
    }

    // 3. Extract Arabic words
    for (final m in RegExp(r'[\u0621-\u064A]{3,}').allMatches(ocrText)) {
      add(m.group(0)!);
    }

    return candidates.take(12).toList();
  }
}
