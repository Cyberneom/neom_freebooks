import 'dart:async';

import 'package:http/http.dart' as http;

import '../../domain/models/public_domain_book.dart';
import '../../domain/use_cases/public_domain_pdf_source.dart';
import '../../utils/constants/freebooks_constants.dart';
import 'internet_archive_pdf_source.dart';
import 'open_library_pdf_source.dart';
import 'wikimedia_commons_pdf_source.dart';

class _CachedResult {
  final List<PublicDomainBook> books;
  final DateTime cachedAt;

  const _CachedResult(this.books, this.cachedAt);
}

/// Multi-API orchestrator that queries multiple open public-domain PDF APIs in
/// parallel, isolates individual source failures, deduplicates overlapping
/// works, and delegates lazy PDF URL verification to the owning source.
class AggregatedPublicDomainSource {
  final List<PublicDomainPdfSource> sources;
  final Duration cacheTtl;
  final Map<String, _CachedResult> _cache = {};

  AggregatedPublicDomainSource({
    required this.sources,
    this.cacheTtl = FreebooksConstants.cacheTtl,
  });

  /// Builds the default zero-storage stack: Open Library + Internet Archive +
  /// Wikimedia Commons sharing a single HTTP client.
  factory AggregatedPublicDomainSource.defaults({http.Client? client}) {
    final archiveSource = InternetArchivePdfSource(client: client);
    final openLibrarySource = OpenLibraryPdfSource(
      client: client,
      archiveSource: archiveSource,
    );
    final wikimediaSource = WikimediaCommonsPdfSource(client: client);
    return AggregatedPublicDomainSource(
      sources: [
        openLibrarySource,
        archiveSource,
        wikimediaSource,
      ],
    );
  }

  void clearCache() => _cache.clear();

  /// Queries all enabled [sources] (or a single [sourceFilter]) concurrently.
  Future<List<PublicDomainBook>> queryCatalog(
    PublicDomainQuery query, {
    PublicDomainSourceKind? sourceFilter,
    bool bypassCache = false,
  }) async {
    final activeSources = sourceFilter == null
        ? sources
        : sources.where((s) => s.sourceKind == sourceFilter).toList();
    if (activeSources.isEmpty) return const [];

    final key = '${sourceFilter?.id ?? 'all'}|${query.cacheKey}';
    if (!bypassCache) {
      final cached = _cache[key];
      if (cached != null &&
          DateTime.now().difference(cached.cachedAt) < cacheTtl) {
        return cached.books;
      }
    }

    final perSourceLimit = activeSources.length == 1
        ? query.limit
        : ((query.limit / activeSources.length).ceil() + 4).clamp(6, 20);
    final subQuery = PublicDomainQuery(
      query: query.query,
      categoryId: query.categoryId,
      language: query.language,
      page: query.page,
      limit: perSourceLimit,
    );

    final buckets = await Future.wait<List<PublicDomainBook>>(
      activeSources.map((source) async {
        try {
          if (subQuery.hasSearchText) {
            return await source.searchBooks(subQuery);
          }
          return await source.fetchFeatured(
            language: subQuery.language,
            categoryId: subQuery.categoryId,
            page: subQuery.page,
            limit: subQuery.limit,
          );
        } catch (_) {
          // Fault-isolated: one degraded external API never breaks the catalog.
          return const <PublicDomainBook>[];
        }
      }),
    );

    final merged = _interleaveAndDeduplicate(buckets);
    _cache[key] = _CachedResult(merged, DateTime.now());
    return merged;
  }

  /// Resolves a verified direct PDF URL for [book] using its originating source.
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book) async {
    for (final source in sources) {
      if (source.sourceKind == book.source) {
        return source.resolvePdf(book);
      }
    }
    if (book.hasResolvedPdf) return book;
    return null;
  }

  static List<PublicDomainBook> _interleaveAndDeduplicate(
    List<List<PublicDomainBook>> buckets,
  ) {
    final seenIds = <String>{};
    final seenIaIds = <String>{};
    final seenDedupKeys = <String>{};
    final merged = <PublicDomainBook>[];

    final maxLen = buckets.fold<int>(
      0,
      (prev, list) => list.length > prev ? list.length : prev,
    );

    for (var i = 0; i < maxLen; i++) {
      for (final bucket in buckets) {
        if (i >= bucket.length) continue;
        final candidate = bucket[i];
        if (!seenIds.add(candidate.id)) continue;

        final iaKey = candidate.iaCandidates.isNotEmpty
            ? candidate.iaCandidates.first.toLowerCase()
            : '';
        if (iaKey.isNotEmpty && !seenIaIds.add(iaKey)) continue;

        final dedupKey = candidate.dedupKey;
        if (dedupKey != '|' && !seenDedupKeys.add(dedupKey)) continue;

        merged.add(candidate);
      }
    }
    return merged;
  }
}
