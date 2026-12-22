class Drug {
  final int id;
  final String name;
  final String arabic;
  final String active;
  final String company;
  final String price;
  final String oldPrice;
  final String barcode;
  final String barcodeValid;
  final String slug;
  final String units;
  final String description;
  final String uses;

  const Drug({
    required this.id,
    required this.name,
    required this.arabic,
    required this.active,
    required this.company,
    required this.price,
    required this.oldPrice,
    required this.barcode,
    required this.barcodeValid,
    required this.slug,
    required this.units,
    required this.description,
    required this.uses,
  });

  String get displayName => arabic.isNotEmpty ? arabic : name;

  String get imageUrl {
    final base = name.isNotEmpty ? name : arabic;
    final q = Uri.encodeQueryComponent('$base medicine box egypt');
    return 'https://tse2.mm.bing.net/th?q=$q&w=320&h=320&c=7&rs=1&p=0';
  }

  double? get priceValue => double.tryParse(price.trim());
  double? get oldPriceValue => double.tryParse(oldPrice.trim());

  bool get hasOldPrice {
    final p = priceValue;
    final old = oldPriceValue;
    return p != null && old != null && old > 0 && (p - old).abs() > 0.001;
  }

  factory Drug.fromJson(Map<String, dynamic> json) {
    return Drug(
      id: (json['id'] is num)
          ? (json['id'] as num).toInt()
          : int.tryParse('${json['id'] ?? 0}') ?? 0,
      name: (json['name'] ?? '').toString().trim(),
      arabic: (json['arabic'] ?? '').toString().trim(),
      active: (json['active'] ?? '').toString().trim(),
      company: (json['company'] ?? '').toString().trim(),
      price: (json['price'] ?? '').toString().trim(),
      oldPrice: (json['oldprice'] ?? json['oldPrice'] ?? '').toString().trim(),
      barcode: (json['barcode'] ?? '').toString().trim(),
      barcodeValid: (json['barcode_valid'] ?? json['barcodeValid'] ?? '').toString().trim(),
      slug: (json['slug'] ?? '').toString().trim(),
      units: (json['units'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      uses: (json['uses'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'arabic': arabic,
        'active': active,
        'company': company,
        'price': price,
        'oldprice': oldPrice,
        'barcode': barcode,
        'barcode_valid': barcodeValid,
        'slug': slug,
        'units': units,
        'description': description,
        'uses': uses,
      };
}

class DrugSearchResponse {
  final String query;
  final List<Drug> results;
  final int page;
  final int totalResults;
  final int totalPages;
  final bool hasNext;

  const DrugSearchResponse({
    required this.query,
    required this.results,
    required this.page,
    required this.totalResults,
    required this.totalPages,
    required this.hasNext,
  });
}

class SearchHistoryItem {
  final String query;
  final DateTime timestamp;
  final bool fromPhoto;
  final Drug? drug;

  const SearchHistoryItem({
    required this.query,
    required this.timestamp,
    this.fromPhoto = false,
    this.drug,
  });

  factory SearchHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawDrug = json['drug'];
    return SearchHistoryItem(
      query: (json['query'] ?? '').toString(),
      timestamp: DateTime.tryParse((json['timestamp'] ?? '').toString()) ?? DateTime.now(),
      fromPhoto: json['fromPhoto'] == true,
      drug: rawDrug is Map<String, dynamic> ? Drug.fromJson(rawDrug) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'query': query,
        'timestamp': timestamp.toIso8601String(),
        'fromPhoto': fromPhoto,
        if (drug != null) 'drug': drug!.toJson(),
      };
}
