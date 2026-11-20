import 'dart:async';

import 'package:flutter/material.dart';
import 'package:neom_commons/utils/app_utilities.dart';
import 'package:neom_core/utils/constants/app_route_constants.dart';
import 'package:sint/sint.dart';

import '../data/implementations/freebooks_hive_store.dart';
import '../data/sources/aggregated_public_domain_source.dart';
import '../data/sources/public_domain_url_guard.dart';
import '../domain/models/public_domain_book.dart';
import '../domain/use_cases/public_domain_pdf_source.dart';
import '../utils/constants/freebooks_constants.dart';
import '../utils/constants/freebooks_translation_constants.dart';

typedef FreebooksNavigateCallback = Future<dynamic>? Function(
  String route, {
  dynamic arguments,
});

/// SINT controller coordinating the multi-API public-domain PDF catalog,
/// favorites/history persistence, and direct handoff to EMXI's PDF + TTS reader.
class FreebooksCatalogController extends SintController {
  final AggregatedPublicDomainSource _source;
  final FreebooksHiveStore _store;
  final FreebooksNavigateCallback _navigate;
  final bool autoLoad;

  FreebooksCatalogController({
    AggregatedPublicDomainSource? source,
    FreebooksHiveStore? store,
    FreebooksNavigateCallback? navigate,
    this.autoLoad = true,
  })  : _source = source ?? AggregatedPublicDomainSource.defaults(),
        _store = store ?? FreebooksHiveStore(),
        _navigate = navigate ?? _defaultNavigate;

  static Future<dynamic>? _defaultNavigate(String route, {dynamic arguments}) {
    return Sint.toNamed(route, arguments: arguments);
  }

  final TextEditingController searchController = TextEditingController();

  final RxList<PublicDomainBook> books = <PublicDomainBook>[].obs;
  final RxList<PublicDomainBook> favorites = <PublicDomainBook>[].obs;
  final RxList<PublicDomainBook> recentlyRead = <PublicDomainBook>[].obs;

  final RxBool isLoading = false.obs;
  final RxBool isLoadingMore = false.obs;
  final RxBool hasMore = true.obs;
  final RxBool showFavoritesOnly = false.obs;
  final RxString openingBookId = ''.obs;
  final RxString errorMessage = ''.obs;

  final RxString selectedLanguage = 'es'.obs;
  final RxnString selectedCategoryId = RxnString();
  final Rxn<PublicDomainSourceKind> selectedSource =
      Rxn<PublicDomainSourceKind>();
  final RxString searchQuery = ''.obs;

  int _currentPage = 1;
  int _loadGeneration = 0;
  Timer? _searchDebounce;

  @override
  void onInit() {
    super.onInit();
    unawaited(_loadLocalState());
    if (autoLoad) {
      unawaited(loadCatalog());
    }
  }

  @override
  void onClose() {
    _searchDebounce?.cancel();
    searchController.dispose();
    super.onClose();
  }

  Future<void> _loadLocalState() async {
    favorites.assignAll(await _store.loadFavorites());
    recentlyRead.assignAll(await _store.loadRecentlyRead());
    update([FreebooksConstants.pageIdCatalog, FreebooksConstants.pageIdDetail]);
  }

  /// Books currently visible in the main grid (respecting favorites view).
  List<PublicDomainBook> get visibleBooks =>
      showFavoritesOnly.value ? favorites.toList() : books.toList();

  bool isFavorite(String bookId) => favorites.any((b) => b.id == bookId);

  bool isOpeningBook(String bookId) => openingBookId.value == bookId;

  PublicDomainBook? findBookByIdOrSlug(String rawKey) {
    final needle = rawKey.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final list in [books, favorites, recentlyRead]) {
      for (final book in list) {
        if (book.id.toLowerCase() == needle ||
            book.slug.toLowerCase() == needle) {
          return book;
        }
      }
    }
    return null;
  }

  /// Fetches page 1 of the catalog for the active query, category, language, and source.
  Future<void> loadCatalog({bool bypassCache = false}) async {
    final generation = ++_loadGeneration;
    _currentPage = 1;
    isLoading.value = true;
    errorMessage.value = '';
    update([FreebooksConstants.pageIdCatalog]);

    try {
      final results = await _source.queryCatalog(
        PublicDomainQuery(
          query: searchQuery.value,
          categoryId: selectedCategoryId.value,
          language: selectedLanguage.value,
          page: _currentPage,
        ),
        sourceFilter: selectedSource.value,
        bypassCache: bypassCache,
      );
      if (generation != _loadGeneration) return;
      books.assignAll(results);
      hasMore.value = results.isNotEmpty;
    } catch (e) {
      if (generation != _loadGeneration) return;
      errorMessage.value = e.toString();
      books.clear();
      hasMore.value = false;
    } finally {
      if (generation == _loadGeneration) {
        isLoading.value = false;
        update([FreebooksConstants.pageIdCatalog]);
      }
    }
  }

  /// Appends the next page of results from the open public-domain APIs.
  Future<void> loadMore() async {
    if (isLoading.value || isLoadingMore.value || !hasMore.value) return;
    final generation = _loadGeneration;
    isLoadingMore.value = true;
    update([FreebooksConstants.pageIdCatalog]);

    try {
      final nextPage = _currentPage + 1;
      final more = await _source.queryCatalog(
        PublicDomainQuery(
          query: searchQuery.value,
          categoryId: selectedCategoryId.value,
          language: selectedLanguage.value,
          page: nextPage,
        ),
        sourceFilter: selectedSource.value,
      );
      if (generation != _loadGeneration) return;

      final existingIds = books.map((b) => b.id).toSet();
      final fresh = more.where((b) => existingIds.add(b.id)).toList();
      if (fresh.isEmpty) {
        hasMore.value = false;
      } else {
        _currentPage = nextPage;
        books.addAll(fresh);
      }
    } catch (_) {
      hasMore.value = false;
    } finally {
      if (generation == _loadGeneration) {
        isLoadingMore.value = false;
        update([FreebooksConstants.pageIdCatalog]);
      }
    }
  }

  void onSearchChanged(String value) {
    searchQuery.value = value;
    showFavoritesOnly.value = false;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(loadCatalog());
    });
  }

  void submitSearch(String value) {
    _searchDebounce?.cancel();
    searchQuery.value = value.trim();
    showFavoritesOnly.value = false;
    unawaited(loadCatalog());
  }

  void clearSearch() {
    _searchDebounce?.cancel();
    searchController.clear();
    if (searchQuery.value.isNotEmpty) {
      searchQuery.value = '';
      unawaited(loadCatalog());
    }
  }

  void selectCategory(String? categoryId) {
    showFavoritesOnly.value = false;
    if (selectedCategoryId.value == categoryId) return;
    selectedCategoryId.value = categoryId;
    unawaited(loadCatalog());
  }

  void selectLanguage(String languageCode) {
    showFavoritesOnly.value = false;
    if (selectedLanguage.value == languageCode) return;
    selectedLanguage.value = languageCode;
    unawaited(loadCatalog());
  }

  void selectSource(PublicDomainSourceKind? source) {
    showFavoritesOnly.value = false;
    if (selectedSource.value == source) return;
    selectedSource.value = source;
    unawaited(loadCatalog());
  }

  void toggleFavoritesView() {
    showFavoritesOnly.value = !showFavoritesOnly.value;
    update([FreebooksConstants.pageIdCatalog]);
  }

  Future<void> toggleFavorite(PublicDomainBook book) async {
    final wasFav = isFavorite(book.id);
    final updated = await _store.toggleFavorite(book);
    favorites.assignAll(updated);
    update([FreebooksConstants.pageIdCatalog, FreebooksConstants.pageIdDetail]);
    _notifySafely(
      wasFav
          ? FreebooksTranslationConstants.removedFromFavorites.tr
          : FreebooksTranslationConstants.addedToFavorites.tr,
    );
  }

  void openBookDetails(PublicDomainBook book) {
    _navigate(
      AppRouteConstants.freebookPath(book.id, slug: book.slug),
      arguments: [book],
    );
  }

  /// Lazily verifies & resolves a direct public-domain selectable-text PDF URL
  /// for [book] (using local Hive cache first to keep repeat opens instant).
  Future<PublicDomainBook?> resolveBookForReading(PublicDomainBook book) async {
    if (book.hasResolvedPdf &&
        PublicDomainUrlGuard.isAllowedPublicDomainPdfUrl(book.pdfUrl)) {
      return book;
    }

    final cached = await _store.getCachedResolvedBook(book.id);
    if (cached != null &&
        PublicDomainUrlGuard.isAllowedPublicDomainPdfUrl(cached.pdfUrl)) {
      _replaceBookInLists(cached);
      return cached;
    }

    final resolved = await _source.resolvePdf(book);
    if (resolved == null ||
        !resolved.hasResolvedPdf ||
        !PublicDomainUrlGuard.isAllowedPublicDomainPdfUrl(resolved.pdfUrl)) {
      return null;
    }

    await _store.cacheResolvedBook(resolved);
    _replaceBookInLists(resolved);
    return resolved;
  }

  /// Opens [book] inside EMXI's native PDF reader (`neom_books` `PDFViewerPage`)
  /// with `isRemote: true, isFree: true`, preserving EMXI's reading UI and
  /// unlocking full `neom_tts` narration without self-hosted storage.
  Future<bool> openBookForReading(PublicDomainBook book) async {
    if (openingBookId.value.isNotEmpty) return false;
    openingBookId.value = book.id;
    update([FreebooksConstants.pageIdCatalog, FreebooksConstants.pageIdDetail]);

    try {
      final resolved = await resolveBookForReading(book);
      if (resolved == null) {
        _notifySafely(FreebooksTranslationConstants.pdfUnavailable.tr);
        return false;
      }

      final recent = await _store.recordRecentlyOpened(resolved);
      recentlyRead.assignAll(recent);

      final releaseItem = resolved.toAppReleaseItem();
      await _navigate(
        AppRouteConstants.readingPath(releaseItem.id, slug: releaseItem.slug),
        arguments: [releaseItem, true, true],
      );
      return true;
    } catch (_) {
      _notifySafely(FreebooksTranslationConstants.pdfUnavailable.tr);
      return false;
    } finally {
      openingBookId.value = '';
      update([
        FreebooksConstants.pageIdCatalog,
        FreebooksConstants.pageIdDetail,
      ]);
    }
  }

  /// Opens [book] inside EMXI's 3D Flipbook reader (`/flipbook/reader`).
  Future<bool> openBookInFlipbook(PublicDomainBook book) async {
    if (openingBookId.value.isNotEmpty) return false;
    openingBookId.value = book.id;
    update([FreebooksConstants.pageIdCatalog, FreebooksConstants.pageIdDetail]);

    try {
      final resolved = await resolveBookForReading(book);
      if (resolved == null) {
        _notifySafely(FreebooksTranslationConstants.pdfUnavailable.tr);
        return false;
      }

      final recent = await _store.recordRecentlyOpened(resolved);
      recentlyRead.assignAll(recent);

      await _navigate(
        '/flipbook/reader',
        arguments: [resolved.pdfUrl, resolved.id],
      );
      return true;
    } catch (_) {
      _notifySafely(FreebooksTranslationConstants.pdfUnavailable.tr);
      return false;
    } finally {
      openingBookId.value = '';
      update([
        FreebooksConstants.pageIdCatalog,
        FreebooksConstants.pageIdDetail,
      ]);
    }
  }

  void _replaceBookInLists(PublicDomainBook updated) {
    final idx = books.indexWhere((b) => b.id == updated.id);
    if (idx >= 0) books[idx] = updated;
    final favIdx = favorites.indexWhere((b) => b.id == updated.id);
    if (favIdx >= 0) favorites[favIdx] = updated;
    final recIdx = recentlyRead.indexWhere((b) => b.id == updated.id);
    if (recIdx >= 0) recentlyRead[recIdx] = updated;
  }

  void _notifySafely(String message) {
    try {
      if (Sint.context != null) {
        AppUtilities.showSnackBar(message: message);
      }
    } catch (_) {
      // No UI overlay attached (e.g. headless unit tests).
    }
  }
}
