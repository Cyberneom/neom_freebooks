import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/public_domain_book.dart';
import '../../domain/use_cases/public_domain_pdf_source.dart';
import '../../utils/constants/freebooks_constants.dart';
import 'internet_archive_pdf_source.dart';

/// Open public-domain book source backed by Open Library (`openlibrary.org`).
///
/// Filters strictly for works with `ebook_access == 'public'`,
/// `public_scan_b == true`, and at least one Internet Archive scan identifier,
/// then resolves verified selectable-text `Text PDF` files through
/// [InternetArchivePdfSource].
class OpenLibraryPdfSource implements PublicDomainPdfSource {
  static const String _searchBaseUrl = 'https://openlibrary.org/search.json';
  static const String _fields =
      'key,title,author_name,ia,cover_i,language,subject,first_publish_year,public_scan_b,ebook_access,edition_count';

  final http.Client _client;
  final bool _ownsClient;
  final InternetArchivePdfSource _archiveSource;
  final bool _ownsArchiveSource;

  OpenLibraryPdfSource({
    http.Client? client,
    InternetArchivePdfSource? archiveSource,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _archiveSource = archiveSource ??
            InternetArchivePdfSource(client: client),
        _ownsArchiveSource = archiveSource == null;

  @override
  PublicDomainSourceKind get sourceKind => PublicDomainSourceKind.openLibrary;

  void dispose() {
    if (_ownsArchiveSource) {
      _archiveSource.dispose();
    }
    if (_ownsClient) {
      _client.close();
    }
  }

  @override
  Future<List<PublicDomainBook>> fetchFeatured({
    String language = 'es',
    String? categoryId,
    int page = 1,
    int limit = 16,
  }) {
    return searchBooks(
      PublicDomainQuery(
        query: '',
        categoryId: categoryId,
        language: language,
        page: page,
        limit: limit,
      ),
    );
  }

  @override
  Future<List<PublicDomainBook>> searchBooks(PublicDomainQuery query) async {
    final lang = FreebooksConstants.languageForCode(query.language);
    final category = FreebooksConstants.categoryById(query.categoryId);

    final parts = <String>[];
    final cleanQuery = query.query.trim();
    if (cleanQuery.isNotEmpty) {
      parts.add(cleanQuery);
    } else if (category != null) {
      parts.add('subject:${category.openLibrarySubject}');
    } else {
      parts.add('subject:literature');
    }
    parts.add('language:${lang.iso639_2}');

    final requestedLimit = (query.limit * 2).clamp(10, 50);
    final uri = Uri.parse(_searchBaseUrl).replace(
      queryParameters: {
        'q': parts.join(' '),
        'has_fulltext': 'true',
        'sort': cleanQuery.isEmpty ? 'editions' : 'relevance',
        'page': query.page.clamp(1, 50).toString(),
        'limit': requestedLimit.toString(),
        'fields': _fields,
      },
    );

    final response = await _client
        .get(uri, headers: FreebooksConstants.requestHeaders)
        .timeout(FreebooksConstants.apiTimeout);
    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final docs = decoded['docs'];
    if (docs is! List) return const [];

    final results = <PublicDomainBook>[];
    for (final raw in docs) {
      if (raw is! Map) continue;
      final book = _parseDoc(
        Map<String, dynamic>.from(raw),
        fallbackLanguage: lang.code,
        categoryId: category?.id,
      );
      if (book != null) {
        results.add(book);
        if (results.length >= query.limit) break;
      }
    }
    return results;
  }

  @override
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book) async {
    final candidates = <String>[
      ...book.iaCandidates,
      if (book.sourceIdentifier.isNotEmpty &&
          !book.sourceIdentifier.startsWith('/works/'))
        book.sourceIdentifier,
    ];

    final tried = <String>{};
    for (final iaId in candidates.take(6)) {
      final cleanId = iaId.trim();
      if (cleanId.isEmpty || !tried.add(cleanId)) continue;
      try {
        final resolved = await _archiveSource.resolvePdfForIdentifier(cleanId);
        if (resolved != null) {
          return book.copyWith(
            pdfUrl: resolved.pdfUrl,
            fileSizeBytes: resolved.fileSizeBytes ?? book.fileSizeBytes,
            pageCount:
                resolved.pageCount > 0 ? resolved.pageCount : book.pageCount,
            license:
                resolved.license.isNotEmpty ? resolved.license : book.license,
            description: book.description.isNotEmpty
                ? book.description
                : resolved.description,
          );
        }
      } catch (_) {
        // Try next public IA scan candidate for the same work.
      }
    }
    return null;
  }

  PublicDomainBook? _parseDoc(
    Map<String, dynamic> doc, {
    required String fallbackLanguage,
    String? categoryId,
  }) {
    final ebookAccess = (doc['ebook_access'] ?? '').toString().toLowerCase();
    final isPublicScan = doc['public_scan_b'] == true;
    if (ebookAccess != 'public' || !isPublicScan) return null;

    final rawIa = doc['ia'];
    if (rawIa is! List || rawIa.isEmpty) return null;
    final iaCandidates = _prioritizeIaCandidates(
      rawIa.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList(),
    );
    if (iaCandidates.isEmpty) return null;

    final title = (doc['title'] ?? '').toString().trim();
    if (title.isEmpty) return null;

    final key = (doc['key'] ?? '').toString().trim();
    final workId = key.replaceFirst('/works/', '').replaceAll('/', '_');
    final canonicalKey = workId.isNotEmpty ? workId : iaCandidates.first;

    final authors = (doc['author_name'] is List)
        ? (doc['author_name'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];
    final author = authors.isNotEmpty ? authors.first : '';

    final coverId = doc['cover_i'];
    final coverUrl = coverId is int && coverId > 0
        ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg'
        : 'https://archive.org/services/img/${Uri.encodeComponent(iaCandidates.first)}';

    final sourceUrl = key.startsWith('/')
        ? 'https://openlibrary.org$key'
        : 'https://archive.org/details/${Uri.encodeComponent(iaCandidates.first)}';

    final year = doc['first_publish_year'] is int
        ? doc['first_publish_year'] as int
        : int.tryParse((doc['first_publish_year'] ?? '').toString());
    final editionCount = doc['edition_count'] is int
        ? doc['edition_count'] as int
        : int.tryParse((doc['edition_count'] ?? '').toString()) ?? 0;

    final subjects = (doc['subject'] is List)
        ? (doc['subject'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .take(5)
            .toList()
        : <String>[];
    if (categoryId != null && !subjects.contains(categoryId)) {
      subjects.insert(0, categoryId);
    }

    return PublicDomainBook(
      id: 'pd_ol_$canonicalKey',
      slug: FreebooksConstants.slugify('$title-$canonicalKey'),
      title: title,
      author: author,
      coverUrl: coverUrl,
      sourceUrl: sourceUrl,
      source: PublicDomainSourceKind.openLibrary,
      sourceIdentifier: iaCandidates.first,
      iaCandidates: iaCandidates.take(6).toList(),
      language: fallbackLanguage,
      categories: subjects,
      publishedYear: year,
      license: 'Public Domain',
      supportsDirectCors: false,
      downloadCount: editionCount,
    );
  }

  /// Prioritizes direct public-domain scans over `bwb_*` / `isbn_*` lender scans.
  static List<String> _prioritizeIaCandidates(List<String> raw) {
    final preferred = <String>[];
    final secondary = <String>[];
    for (final id in raw) {
      final lower = id.toLowerCase();
      if (lower.startsWith('bwb_') || lower.startsWith('isbn_')) {
        secondary.add(id);
      } else {
        preferred.add(id);
      }
    }
    return [...preferred, ...secondary];
  }
}
