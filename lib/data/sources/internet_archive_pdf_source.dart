import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/public_domain_book.dart';
import '../../domain/use_cases/public_domain_pdf_source.dart';
import '../../utils/constants/freebooks_constants.dart';
import 'public_domain_url_guard.dart';

/// Resolved direct PDF asset from an Internet Archive item's metadata.
class ResolvedArchivePdf {
  final String pdfUrl;
  final int? fileSizeBytes;
  final int pageCount;
  final String license;
  final String description;

  const ResolvedArchivePdf({
    required this.pdfUrl,
    this.fileSizeBytes,
    this.pageCount = 0,
    this.license = 'Public Domain',
    this.description = '',
  });
}

/// Open public-domain PDF source backed by Internet Archive (`archive.org`).
///
/// Queries strictly `mediatype:texts AND format:"Text PDF"` (so PDFs carry an
/// extractable text layer compatible with EMXI's `neom_tts` narration), excludes
/// borrow-only `inlibrary`/`printdisabled` collections, and resolves direct
/// `https://{server}{dir}/{file}.pdf` URLs (HTTP 200 without 302 redirects).
class InternetArchivePdfSource implements PublicDomainPdfSource {
  static const String _searchBaseUrl = 'https://archive.org/advancedsearch.php';
  static const String _metadataBaseUrl = 'https://archive.org/metadata';

  final http.Client _client;
  final bool _ownsClient;

  InternetArchivePdfSource({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  @override
  PublicDomainSourceKind get sourceKind =>
      PublicDomainSourceKind.internetArchive;

  void dispose() {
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

    final clauses = <String>[
      'mediatype:texts',
      'format:"Text PDF"',
      '-collection:inlibrary',
      '-collection:printdisabled',
      '(year:[* TO 1928] OR licenseurl:*publicdomain*)',
      'language:${lang.archiveLanguageClause}',
    ];

    final cleanQuery = _sanitizeLuceneTerms(query.query);
    if (cleanQuery.isNotEmpty) {
      clauses.add('(title:($cleanQuery) OR creator:($cleanQuery) OR subject:($cleanQuery))');
    } else if (category != null) {
      clauses.add(category.archiveQuery);
    } else {
      clauses.add(
        'subject:(literature OR fiction OR poetry OR philosophy OR history OR novela OR poesia OR filosofia OR cuentos)',
      );
    }

    final uri = Uri.parse(_searchBaseUrl).replace(
      queryParameters: {
        'q': clauses.join(' AND '),
        'fl[]': [
          'identifier',
          'title',
          'creator',
          'description',
          'language',
          'subject',
          'downloads',
          'year',
        ],
        'sort[]': cleanQuery.isNotEmpty ? 'downloads desc' : 'downloads desc',
        'rows': query.limit.clamp(1, 40).toString(),
        'page': query.page.clamp(1, 50).toString(),
        'output': 'json',
      },
    );

    final response = await _client
        .get(uri, headers: FreebooksConstants.requestHeaders)
        .timeout(FreebooksConstants.apiTimeout);
    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final responseObj = decoded['response'];
    if (responseObj is! Map<String, dynamic>) return const [];
    final docs = responseObj['docs'];
    if (docs is! List) return const [];

    final results = <PublicDomainBook>[];
    for (final raw in docs) {
      if (raw is! Map) continue;
      final book = _parseDoc(
        Map<String, dynamic>.from(raw),
        fallbackLanguage: lang.code,
        categoryId: category?.id,
      );
      if (book != null) results.add(book);
    }
    return results;
  }

  @override
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book) async {
    final identifier = book.sourceIdentifier.trim();
    if (identifier.isEmpty) return null;
    final resolved = await resolvePdfForIdentifier(identifier);
    if (resolved == null) return null;
    return book.copyWith(
      pdfUrl: resolved.pdfUrl,
      fileSizeBytes: resolved.fileSizeBytes ?? book.fileSizeBytes,
      pageCount: resolved.pageCount > 0 ? resolved.pageCount : book.pageCount,
      license: resolved.license.isNotEmpty ? resolved.license : book.license,
      description: book.description.isNotEmpty
          ? book.description
          : resolved.description,
    );
  }

  /// Queries `https://archive.org/metadata/{identifier}` and selects the best
  /// public, selectable-text `Text PDF` under [FreebooksConstants.maxPdfBytes].
  Future<ResolvedArchivePdf?> resolvePdfForIdentifier(String identifier) async {
    final cleanId = identifier.trim();
    if (cleanId.isEmpty ||
        cleanId.contains('/') ||
        cleanId.contains('..') ||
        cleanId.contains('?')) {
      return null;
    }

    final uri = Uri.parse('$_metadataBaseUrl/${Uri.encodeComponent(cleanId)}');
    final response = await _client
        .get(uri, headers: FreebooksConstants.requestHeaders)
        .timeout(FreebooksConstants.metadataTimeout);
    if (response.statusCode != 200) return null;

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;

    final metadata = decoded['metadata'] is Map
        ? Map<String, dynamic>.from(decoded['metadata'] as Map)
        : const <String, dynamic>{};

    // Never serve borrow-only / restricted items.
    final accessRestricted =
        (metadata['access-restricted-item'] ?? '').toString().toLowerCase();
    if (accessRestricted == 'true') return null;

    final collections = _asStringList(metadata['collection'])
        .map((c) => c.toLowerCase())
        .toSet();
    if (collections.contains('inlibrary') ||
        collections.contains('printdisabled')) {
      return null;
    }

    final filesRaw = decoded['files'];
    if (filesRaw is! List) return null;

    Map<String, dynamic>? bestPdf;
    int? bestSize;
    int bestPriority = 99;

    for (final item in filesRaw) {
      if (item is! Map) continue;
      final file = Map<String, dynamic>.from(item);
      final name = (file['name'] ?? '').toString().trim();
      final format = (file['format'] ?? '').toString().trim();
      final isPrivate =
          (file['private'] ?? '').toString().trim().toLowerCase() == 'true';

      if (isPrivate || name.isEmpty || !name.toLowerCase().endsWith('.pdf')) {
        continue;
      }

      // Strictly prefer `Text PDF` (selectable text for TTS).
      final isTextPdf = format.toLowerCase() == 'text pdf';
      final isStandardPdf = format.toLowerCase().contains('pdf');
      if (!isTextPdf && !isStandardPdf) continue;

      // Skip image-only / encrypted derivatives.
      if (name.toLowerCase().contains('_encrypted') ||
          name.toLowerCase().contains('_lcp')) {
        continue;
      }

      final size = int.tryParse((file['size'] ?? '').toString());
      if (!PublicDomainUrlGuard.isAcceptableFileSize(size)) continue;

      final priority = isTextPdf ? 0 : 1;
      final isBetter = bestPdf == null ||
          priority < bestPriority ||
          (priority == bestPriority &&
              size != null &&
              (bestSize == null || size < bestSize));
      if (isBetter) {
        bestPdf = file;
        bestSize = size;
        bestPriority = priority;
      }
    }

    if (bestPdf == null) return null;

    final fileName = (bestPdf['name'] ?? '').toString().trim();
    final encodedPath = fileName
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('/');

    final server = (decoded['server'] ?? decoded['d1'] ?? decoded['d2'] ?? '')
        .toString()
        .trim();
    final dir = (decoded['dir'] ?? '').toString().trim();

    String pdfUrl;
    if (server.isNotEmpty && dir.isNotEmpty && dir.startsWith('/')) {
      pdfUrl = 'https://$server$dir/$encodedPath';
    } else {
      pdfUrl =
          'https://archive.org/download/${Uri.encodeComponent(cleanId)}/$encodedPath';
    }

    final parsedPdfUri = Uri.tryParse(pdfUrl);
    if (!PublicDomainUrlGuard.isAllowedPublicDomainPdfUri(parsedPdfUri)) {
      return null;
    }

    final pageCount = int.tryParse(
          (metadata['imagecount'] ?? metadata['pages'] ?? '').toString(),
        ) ??
        0;
    final license = _firstString(metadata['rights']) ??
        _firstString(metadata['possible-copyright-status']) ??
        'Public Domain';
    final description = _stripHtml(_firstString(metadata['description']) ?? '');

    return ResolvedArchivePdf(
      pdfUrl: pdfUrl,
      fileSizeBytes: bestSize,
      pageCount: pageCount,
      license: license.isNotEmpty ? license : 'Public Domain',
      description: description,
    );
  }

  PublicDomainBook? _parseDoc(
    Map<String, dynamic> doc, {
    required String fallbackLanguage,
    String? categoryId,
  }) {
    final identifier = (doc['identifier'] ?? '').toString().trim();
    final title = _firstString(doc['title'])?.trim() ?? '';
    if (identifier.isEmpty || title.isEmpty) return null;

    final author = _firstString(doc['creator'])?.trim() ?? '';
    final description = _stripHtml(_firstString(doc['description']) ?? '');
    final year = int.tryParse((_firstString(doc['year']) ?? '').trim());
    final downloads = int.tryParse((doc['downloads'] ?? '').toString()) ?? 0;
    final subjects = _asStringList(doc['subject']).take(5).toList();
    if (categoryId != null && !subjects.contains(categoryId)) {
      subjects.insert(0, categoryId);
    }

    final coverUrl =
        'https://archive.org/services/img/${Uri.encodeComponent(identifier)}';
    final sourceUrl =
        'https://archive.org/details/${Uri.encodeComponent(identifier)}';

    return PublicDomainBook(
      id: 'pd_ia_$identifier',
      slug: FreebooksConstants.slugify('$title-$identifier'),
      title: title,
      author: author,
      description: description,
      coverUrl: coverUrl,
      sourceUrl: sourceUrl,
      source: PublicDomainSourceKind.internetArchive,
      sourceIdentifier: identifier,
      iaCandidates: [identifier],
      language: _normalizeLanguage(
        _firstString(doc['language']),
        fallback: fallbackLanguage,
      ),
      categories: subjects,
      publishedYear: year,
      license: 'Public Domain',
      supportsDirectCors: false,
      downloadCount: downloads,
    );
  }

  static String _sanitizeLuceneTerms(String raw) {
    return raw
        .replaceAll(RegExp(r'[\+\-\&\|\!\(\)\{\}\[\]\^"~\*\?:\\\/]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? _firstString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    if (value is List && value.isNotEmpty) {
      return value.first?.toString();
    }
    return value.toString();
  }

  static List<String> _asStringList(dynamic value) {
    if (value == null) return const [];
    if (value is List) {
      return value
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final single = value.toString().trim();
    return single.isEmpty ? const [] : [single];
  }

  static String _normalizeLanguage(String? raw, {required String fallback}) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value.startsWith('spa') || value.startsWith('es')) return 'es';
    if (value.startsWith('eng') || value.startsWith('en')) return 'en';
    if (value.startsWith('fre') ||
        value.startsWith('fra') ||
        value.startsWith('fr')) {
      return 'fr';
    }
    if (value.startsWith('ger') ||
        value.startsWith('deu') ||
        value.startsWith('de')) {
      return 'de';
    }
    return fallback;
  }

  static String _stripHtml(String input) {
    if (input.isEmpty) return '';
    return input
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
