import '../models/public_domain_book.dart';

/// Query parameters for open public-domain PDF catalogs.
class PublicDomainQuery {
  final String query;
  final String? categoryId;
  final String language;
  final int page;
  final int limit;

  const PublicDomainQuery({
    this.query = '',
    this.categoryId,
    this.language = 'es',
    this.page = 1,
    this.limit = 16,
  });

  bool get hasSearchText => query.trim().isNotEmpty;

  String get cacheKey =>
      '${language.toLowerCase()}|${categoryId ?? ''}|${query.trim().toLowerCase()}|$page|$limit';
}

/// Pluggable contract for any open public-domain PDF API source.
abstract class PublicDomainPdfSource {
  PublicDomainSourceKind get sourceKind;

  /// Fetches curated / popular public-domain PDF books for the given language
  /// and optional category.
  Future<List<PublicDomainBook>> fetchFeatured({
    String language = 'es',
    String? categoryId,
    int page = 1,
    int limit = 16,
  });

  /// Searches open public-domain PDF books matching [query].
  Future<List<PublicDomainBook>> searchBooks(PublicDomainQuery query);

  /// Resolves a direct, verified `https` selectable-text PDF URL (and updated
  /// metadata like page count and file size) for [book].
  /// Returns `null` if no valid public-domain PDF is available for this item.
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book);
}
