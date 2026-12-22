import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/drug.dart';

class LocalStorageService extends ChangeNotifier {
  static const String _favoritesKey = 'daleel_favorites_v1';
  static const String _historyKey = 'daleel_search_history_v1';
  static const int _maxHistoryItems = 60;

  List<Drug> _favorites = [];
  List<SearchHistoryItem> _history = [];
  bool _loaded = false;

  List<Drug> get favorites => List.unmodifiable(_favorites);
  List<SearchHistoryItem> get history => List.unmodifiable(_history);
  bool get loaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final favRaw = prefs.getString(_favoritesKey);
    if (favRaw != null && favRaw.isNotEmpty) {
      try {
        final list = jsonDecode(favRaw) as List;
        _favorites = list
            .whereType<Map<String, dynamic>>()
            .map(Drug.fromJson)
            .toList();
      } catch (_) {
        _favorites = [];
      }
    }

    final histRaw = prefs.getString(_historyKey);
    if (histRaw != null && histRaw.isNotEmpty) {
      try {
        final list = jsonDecode(histRaw) as List;
        _history = list
            .whereType<Map<String, dynamic>>()
            .map(SearchHistoryItem.fromJson)
            .where((e) => e.query.trim().isNotEmpty)
            .toList();
      } catch (_) {
        _history = [];
      }
    }

    _loaded = true;
    notifyListeners();
  }

  bool isFavorite(int drugId) => _favorites.any((d) => d.id == drugId);

  Future<void> toggleFavorite(Drug drug) async {
    final idx = _favorites.indexWhere((d) => d.id == drug.id);
    if (idx >= 0) {
      _favorites.removeAt(idx);
    } else {
      _favorites.insert(0, drug);
    }
    notifyListeners();
    await _persistFavorites();
  }

  Future<void> clearFavorites() async {
    _favorites.clear();
    notifyListeners();
    await _persistFavorites();
  }

  Future<void> addSearchHistory(
    String query, {
    bool fromPhoto = false,
    Drug? drug,
  }) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty && drug == null) return;
    final label = cleaned.isNotEmpty ? cleaned : drug!.displayName;

    if (drug != null) {
      _history.removeWhere((e) =>
          (e.drug != null && e.drug!.id == drug.id) ||
          (e.drug == null && e.query.toLowerCase() == label.toLowerCase()));
    } else {
      _history.removeWhere(
          (e) => e.drug == null && e.query.toLowerCase() == label.toLowerCase());
    }

    _history.insert(
      0,
      SearchHistoryItem(
        query: label,
        timestamp: DateTime.now(),
        fromPhoto: fromPhoto,
        drug: drug,
      ),
    );
    if (_history.length > _maxHistoryItems) {
      _history = _history.sublist(0, _maxHistoryItems);
    }
    notifyListeners();
    await _persistHistory();
  }

  Future<void> removeHistoryEntry(SearchHistoryItem item) async {
    _history.removeWhere((e) =>
        (item.drug != null && e.drug?.id == item.drug!.id) ||
        (item.drug == null && e.drug == null && e.query == item.query));
    notifyListeners();
    await _persistHistory();
  }

  Future<void> removeHistoryItem(String query) async {
    _history.removeWhere((e) => e.query == query);
    notifyListeners();
    await _persistHistory();
  }

  Future<void> clearHistory() async {
    _history.clear();
    notifyListeners();
    await _persistHistory();
  }

  Future<void> _persistFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _favoritesKey,
      jsonEncode(_favorites.map((d) => d.toJson()).toList()),
    );
  }

  Future<void> _persistHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode(_history.map((h) => h.toJson()).toList()),
    );
  }
}
