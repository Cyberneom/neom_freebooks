import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/public_domain_book.dart';
import '../../domain/use_cases/public_domain_pdf_source.dart';
import '../../utils/constants/freebooks_constants.dart';
import 'public_domain_url_guard.dart';

/// Open public-domain PDF source backed by Wikimedia Commons (`commons.wikimedia.org`).
///
/// Filters strictly for `mime == 'application/pdf'` files within the safe size
/// ceiling. PDFs served from `upload.wikimedia.org` expose native
/// `Access-Control-Allow-Origin: *`, enabling direct `pdf.js` + `neom_tts`
/// playback on Flutter Web without even needing a CORS proxy.
class WikimediaCommonsPdfSource implements PublicDomainPdfSource {
  static const String _apiUrl = 'https://commons.wikimedia.org/w/api.php';

  final http.Client _client;
  final bool _ownsClient;

  WikimediaCommonsPdfSource({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  @override
  PublicDomainSourceKind get sourceKind =>
      PublicDomainSourceKind.wikimediaCommons;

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

    final searchTerms = query.query.trim().isNotEmpty
        ? query.query.trim()
        : (category?.wikimediaQuery ?? _defaultQueryForLanguage(lang.code));

    final offset = ((query.page - 1).clamp(0, 20)) * query.limit.clamp(1, 25);
    final gsrLimit = (query.limit * 2).clamp(10, 40);

    final uri = Uri.parse(_apiUrl).replace(
      queryParameters: {
        'action': 'query',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrsearch': 'filetype:pdf $searchTerms',
        'gsrlimit': gsrLimit.toString(),
        'gsroffset': offset.toString(),
        'prop': 'imageinfo',
        'iiprop': 'url|size|mime|extmetadata',
        'iiurlwidth': '360',
        'format': 'json',
        'origin': '*',
      },
    );

    final response = await _client
        .get(uri, headers: FreebooksConstants.requestHeaders)
        .timeout(FreebooksConstants.apiTimeout);
    if (response.statusCode != 200) return const [];

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final queryObj = decoded['query'];
    if (queryObj is! Map<String, dynamic>) return const [];
    final pages = queryObj['pages'];
    if (pages is! Map<String, dynamic>) return const [];

    final results = <PublicDomainBook>[];
    for (final rawPage in pages.values) {
      if (rawPage is! Map) continue;
      final book = _parsePage(
        Map<String, dynamic>.from(rawPage),
        language: lang.code,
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
    if (book.hasResolvedPdf &&
        PublicDomainUrlGuard.isAllowedPublicDomainPdfUri(
          Uri.tryParse(book.pdfUrl),
        )) {
      return book;
    }
    return null;
  }

  PublicDomainBook? _parsePage(
    Map<String, dynamic> page, {
    required String language,
    String? categoryId,
  }) {
    final imageInfoList = page['imageinfo'];
    if (imageInfoList is! List || imageInfoList.isEmpty) return null;
    final info = imageInfoList.first is Map
        ? Map<String, dynamic>.from(imageInfoList.first as Map)
        : null;
    if (info == null) return null;

    final mime = (info['mime'] ?? '').toString().trim().toLowerCase();
    if (mime != 'application/pdf') return null;

    final rawUrl = (info['url'] ?? '').toString().trim();
    final pdfUrl = PublicDomainUrlGuard.stripTrackingQueryParams(rawUrl);
    if (!PublicDomainUrlGuard.isAllowedPublicDomainPdfUrl(pdfUrl)) return null;

    final size = info['size'] is int
        ? info['size'] as int
        : int.tryParse((info['size'] ?? '').toString());
    if (!PublicDomainUrlGuard.isAcceptableFileSize(size)) return null;

    final pageId = (page['pageid'] ?? '').toString().trim();
    final rawFileTitle = (page['title'] ?? '').toString().trim();
    final cleanTitle = _cleanCommonsTitle(rawFileTitle);
    if (cleanTitle.isEmpty) return null;

    final extMeta = info['extmetadata'] is Map
        ? Map<String, dynamic>.from(info['extmetadata'] as Map)
        : const <String, dynamic>{};

    final author = _extractMetaValue(extMeta, 'Artist') ??
        _extractMetaValue(extMeta, 'Author') ??
        '';
    final description = _extractMetaValue(extMeta, 'ImageDescription') ?? '';
    final license = _extractMetaValue(extMeta, 'LicenseShortName') ??
        'Public Domain';

    final rawThumb = (info['thumburl'] ?? '').toString().trim();
    final coverUrl = PublicDomainUrlGuard.stripTrackingQueryParams(rawThumb);
    final safeCover =
        PublicDomainUrlGuard.isAllowedCoverUrl(coverUrl) ? coverUrl : '';

    final sourceUrl = (info['descriptionurl'] ?? '').toString().trim();
    final year = _extractYear(
      _extractMetaValue(extMeta, 'DateTimeOriginal') ??
          _extractMetaValue(extMeta, 'DateTime') ??
          rawFileTitle,
    );
    final pageCount = info['pagecount'] is int
        ? info['pagecount'] as int
        : int.tryParse((info['pagecount'] ?? '').toString()) ?? 0;

    final canonicalId = pageId.isNotEmpty
        ? 'pd_wm_$pageId'
        : 'pd_wm_${FreebooksConstants.slugify(cleanTitle)}';

    return PublicDomainBook(
      id: canonicalId,
      slug: FreebooksConstants.slugify('$cleanTitle-$pageId'),
      title: cleanTitle,
      author: author,
      description: description,
      coverUrl: safeCover,
      pdfUrl: pdfUrl,
      sourceUrl: sourceUrl,
      source: PublicDomainSourceKind.wikimediaCommons,
      sourceIdentifier: rawFileTitle,
      language: language,
      categories: categoryId != null ? [categoryId] : const ['classics'],
      publishedYear: year,
      pageCount: pageCount,
      fileSizeBytes: size,
      license: license.isNotEmpty ? license : 'Public Domain',
      supportsDirectCors: true,
    );
  }

  static String _defaultQueryForLanguage(String langCode) {
    switch (langCode) {
      case 'en':
        return '(novel OR poems OR literature)';
      case 'fr':
        return '(roman OR poesie OR litterature)';
      case 'de':
        return '(roman OR gedichte OR literatur)';
      case 'es':
      default:
        return '(novela OR poesia OR cuentos OR quijote)';
    }
  }

  static String _cleanCommonsTitle(String rawTitle) {
    return rawTitle
        .replaceFirst(RegExp(r'^File:', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? _extractMetaValue(Map<String, dynamic> meta, String key) {
    final entry = meta[key];
    if (entry is! Map) return null;
    final raw = (entry['value'] ?? '').toString();
    final cleaned = raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  static int? _extractYear(String? text) {
    if (text == null || text.isEmpty) return null;
    final match = RegExp(r'\b(1[4-9]\d{2}|20[0-2]\d)\b').firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}
