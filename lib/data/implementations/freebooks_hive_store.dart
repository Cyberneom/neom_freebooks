import 'dart:convert';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../../domain/models/public_domain_book.dart';

/// Lightweight local persistence for public-domain favorites, recently opened
/// books, and resolved PDF metadata using Hive CE (with automatic in-memory
/// fallback when running headless or in unit tests).
class FreebooksHiveStore {
  static const String _boxName = 'neom_freebooks_v2';
  static const String _favoritesKey = 'favorites';
  static const String _recentKey = 'recent';
  static const String _resolvedPrefix = 'pdf_';
  static const int _maxRecentItems = 30;

  final bool useMemoryOnly;
  final Map<String, String> _memory = {};
  Box<String>? _box;

  FreebooksHiveStore({this.useMemoryOnly = false});

  Future<Box<String>?> _openBox() async {
    if (useMemoryOnly) return null;
    if (_box != null && _box!.isOpen) return _box;
    try {
      if (Hive.isBoxOpen(_boxName)) {
        _box = Hive.box<String>(_boxName);
      } else {
        _box = await Hive.openBox<String>(_boxName);
      }
      return _box;
    } catch (_) {
      // Fallback to in-memory storage if Hive wasn't initialized yet.
      return null;
    }
  }

  Future<String?> _readString(String key) async {
    final box = await _openBox();
    if (box != null) return box.get(key);
    return _memory[key];
  }

  Future<void> _writeString(String key, String value) async {
    final box = await _openBox();
    if (box != null) {
      await box.put(key, value);
    } else {
      _memory[key] = value;
    }
  }

  Future<List<PublicDomainBook>> loadFavorites() => _loadBookList(_favoritesKey);

  Future<List<PublicDomainBook>> loadRecentlyRead() => _loadBookList(_recentKey);

  Future<List<PublicDomainBook>> toggleFavorite(PublicDomainBook book) async {
    final current = await loadFavorites();
    final idx = current.indexWhere((b) => b.id == book.id);
    if (idx >= 0) {
      current.removeAt(idx);
    } else {
      current.insert(0, book);
    }
    await _saveBookList(_favoritesKey, current);
    return current;
  }

  Future<List<PublicDomainBook>> recordRecentlyOpened(
    PublicDomainBook book,
  ) async {
    final current = await loadRecentlyRead();
    current.removeWhere((b) => b.id == book.id);
    current.insert(0, book);
    if (current.length > _maxRecentItems) {
      current.removeRange(_maxRecentItems, current.length);
    }
    await _saveBookList(_recentKey, current);
    return current;
  }

  Future<void> cacheResolvedBook(PublicDomainBook book) async {
    if (!book.hasResolvedPdf) return;
    await _writeString('$_resolvedPrefix${book.id}', jsonEncode(book.toJson()));
  }

  Future<PublicDomainBook?> getCachedResolvedBook(String bookId) async {
    final raw = await _readString('$_resolvedPrefix$bookId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final book = PublicDomainBook.fromJson(decoded);
        return book.hasResolvedPdf ? book : null;
      }
    } catch (_) {}
    return null;
  }

  Future<List<PublicDomainBook>> _loadBookList(String key) async {
    final raw = await _readString(key);
    if (raw == null || raw.isEmpty) return <PublicDomainBook>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <PublicDomainBook>[];
      return decoded
          .whereType<Map>()
          .map((m) => PublicDomainBook.fromJson(Map<String, dynamic>.from(m)))
          .where((b) => b.id.isNotEmpty && b.title.isNotEmpty)
          .toList();
    } catch (_) {
      return <PublicDomainBook>[];
    }
  }

  Future<void> _saveBookList(String key, List<PublicDomainBook> books) async {
    final encoded = jsonEncode(books.map((b) => b.toJson()).toList());
    await _writeString(key, encoded);
  }
}
