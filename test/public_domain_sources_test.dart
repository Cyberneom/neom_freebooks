import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neom_freebooks/neom_freebooks.dart';

void main() {
  group('InternetArchivePdfSource', () {
    test('queries Text PDF public-domain items and resolves direct server URL', () async {
      Uri? capturedSearchUri;
      final client = MockClient((request) async {
        if (request.url.path.contains('advancedsearch.php')) {
          capturedSearchUri = request.url;
          return http.Response(
            jsonEncode({
              'response': {
                'docs': [
                  {
                    'identifier': 'elquijote1905',
                    'title': 'Don Quijote de la Mancha',
                    'creator': 'Miguel de Cervantes',
                    'description': '<p>Edición clásica de dominio público.</p>',
                    'language': 'spa',
                    'subject': ['Novela', 'Clásicos'],
                    'downloads': 54000,
                    'year': '1905',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/metadata/elquijote1905')) {
          return http.Response(
            jsonEncode({
              'server': 'ia801608.us.archive.org',
              'dir': '/19/items/elquijote1905',
              'metadata': {
                'imagecount': '412',
                'rights': 'Public Domain Mark 1.0',
                'collection': ['americana'],
              },
              'files': [
                {
                  'name': 'elquijote1905_raw.pdf',
                  'format': 'Image Container PDF',
                  'size': '12000000',
                },
                {
                  'name': 'elquijote1905_encrypted.pdf',
                  'format': 'Text PDF',
                  'size': '5000000',
                },
                {
                  'name': 'elquijote1905_large.pdf',
                  'format': 'Text PDF',
                  'size': '30000000',
                },
                {
                  'name': 'elquijote1905.pdf',
                  'format': 'Text PDF',
                  'size': '8400000',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final source = InternetArchivePdfSource(client: client);
      final results = await source.searchBooks(
        const PublicDomainQuery(query: 'Quijote', language: 'es'),
      );

      expect(capturedSearchUri?.queryParameters['q'], contains('format:"Text PDF"'));
      expect(capturedSearchUri?.queryParameters['q'], contains('-collection:inlibrary'));
      expect(results, hasLength(1));
      expect(results.first.title, 'Don Quijote de la Mancha');
      expect(results.first.author, 'Miguel de Cervantes');
      expect(results.first.description, 'Edición clásica de dominio público.');

      final resolved = await source.resolvePdf(results.first);
      expect(resolved, isNotNull);
      expect(
        resolved!.pdfUrl,
        'https://ia801608.us.archive.org/19/items/elquijote1905/elquijote1905.pdf',
      );
      expect(resolved.pageCount, 412);
      expect(resolved.fileSizeBytes, 8400000);
      expect(resolved.license, 'Public Domain Mark 1.0');
    });

    test('rejects access-restricted and inlibrary items during resolution', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'server': 'ia800100.us.archive.org',
            'dir': '/1/items/restricted_scan',
            'metadata': {
              'access-restricted-item': 'true',
              'collection': ['inlibrary'],
            },
            'files': [
              {
                'name': 'restricted_scan.pdf',
                'format': 'Text PDF',
                'size': '4000000',
              },
            ],
          }),
          200,
        );
      });

      final source = InternetArchivePdfSource(client: client);
      final resolved = await source.resolvePdfForIdentifier('restricted_scan');
      expect(resolved, isNull);
    });
  });

  group('OpenLibraryPdfSource', () {
    test('strictly filters public scans and falls back across IA candidates', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'openlibrary.org') {
          return http.Response(
            jsonEncode({
              'docs': [
                {
                  'key': '/works/OL1W',
                  'title': 'Borrow Only Book',
                  'author_name': ['Some Author'],
                  'ia': ['borrow_only_1'],
                  'ebook_access': 'borrowable',
                  'public_scan_b': false,
                },
                {
                  'key': '/works/OL2W',
                  'title': 'The Picture of Dorian Gray',
                  'author_name': ['Oscar Wilde'],
                  'ia': ['bwb_restricted_01', 'doriangray_public_02'],
                  'cover_i': 14314858,
                  'first_publish_year': 1890,
                  'ebook_access': 'public',
                  'public_scan_b': true,
                  'edition_count': 240,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/metadata/doriangray_public_02')) {
          return http.Response(
            jsonEncode({
              'server': 'ia801009.us.archive.org',
              'dir': '/13/items/doriangray_public_02',
              'metadata': {'imagecount': '256'},
              'files': [
                {
                  'name': 'doriangray_public_02.pdf',
                  'format': 'Text PDF',
                  'size': '9200000',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final source = OpenLibraryPdfSource(client: client);
      final results = await source.fetchFeatured(language: 'en');

      expect(results, hasLength(1));
      expect(results.first.title, 'The Picture of Dorian Gray');
      // Non-bwb_ scan must be prioritized first.
      expect(results.first.iaCandidates.first, 'doriangray_public_02');
      expect(
        results.first.coverUrl,
        'https://covers.openlibrary.org/b/id/14314858-L.jpg',
      );

      final resolved = await source.resolvePdf(results.first);
      expect(resolved, isNotNull);
      expect(
        resolved!.pdfUrl,
        'https://ia801009.us.archive.org/13/items/doriangray_public_02/doriangray_public_02.pdf',
      );
      expect(resolved.pageCount, 256);
    });
  });

  group('WikimediaCommonsPdfSource', () {
    test('keeps only valid application/pdf files under size limit with direct CORS', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '101': {
                  'pageid': 101,
                  'title': 'File:Ignored_Scan.djvu',
                  'imageinfo': [
                    {
                      'mime': 'image/vnd.djvu',
                      'size': 2000000,
                      'url':
                          'https://upload.wikimedia.org/wikipedia/commons/0/0a/Ignored_Scan.djvu',
                    },
                  ],
                },
                '102': {
                  'pageid': 102,
                  'title': 'File:Too_Huge_Book.pdf',
                  'imageinfo': [
                    {
                      'mime': 'application/pdf',
                      'size': FreebooksConstants.maxPdfBytes + 1000,
                      'url':
                          'https://upload.wikimedia.org/wikipedia/commons/0/0a/Too_Huge_Book.pdf',
                    },
                  ],
                },
                '103': {
                  'pageid': 103,
                  'title': 'File:Azul_-_Ruben_Dario_(1888).pdf',
                  'imageinfo': [
                    {
                      'mime': 'application/pdf',
                      'size': 4200000,
                      'url':
                          'https://upload.wikimedia.org/wikipedia/commons/3/3e/Azul_-_Ruben_Dario_%281888%29.pdf?utm_source=commons.wikimedia.org',
                      'thumburl':
                          'https://upload.wikimedia.org/wikipedia/commons/thumb/3/3e/Azul.pdf/page1-360px.jpg?utm_source=commons',
                      'descriptionurl':
                          'https://commons.wikimedia.org/wiki/File:Azul_-_Ruben_Dario_(1888).pdf',
                      'extmetadata': {
                        'Artist': {'value': '<span>Rubén Darío</span>'},
                        'LicenseShortName': {'value': 'Public domain'},
                        'ImageDescription': {'value': 'Obra modernista.'},
                      },
                    },
                  ],
                },
              },
            },
          }),
          200,
        );
      });

      final source = WikimediaCommonsPdfSource(client: client);
      final results = await source.searchBooks(
        const PublicDomainQuery(query: 'Ruben Dario', language: 'es'),
      );

      expect(results, hasLength(1));
      final book = results.first;
      expect(book.title, 'Azul - Ruben Dario (1888)');
      expect(book.author, 'Rubén Darío');
      expect(book.publishedYear, 1888);
      expect(book.supportsDirectCors, isTrue);
      expect(
        book.pdfUrl,
        'https://upload.wikimedia.org/wikipedia/commons/3/3e/Azul_-_Ruben_Dario_%281888%29.pdf',
      );
      expect(book.coverUrl, isNot(contains('utm_source')));
    });
  });

  group('AggregatedPublicDomainSource', () {
    test('isolates failing sources, deduplicates works, and interleaves results', () async {
      final failingSource = _StubSource(
        PublicDomainSourceKind.openLibrary,
        onQuery: (_) => throw Exception('API 503'),
      );
      final archiveSource = _StubSource(
        PublicDomainSourceKind.internetArchive,
        onQuery: (_) async => const [
          PublicDomainBook(
            id: 'pd_ia_1',
            slug: 'quijote-1',
            title: 'Don Quijote',
            author: 'Miguel de Cervantes',
            source: PublicDomainSourceKind.internetArchive,
            sourceIdentifier: 'quijote1',
            iaCandidates: ['quijote1'],
          ),
        ],
      );
      final wikiSource = _StubSource(
        PublicDomainSourceKind.wikimediaCommons,
        onQuery: (_) async => const [
          PublicDomainBook(
            id: 'pd_wm_dup',
            slug: 'quijote-wm',
            title: 'Don Quijote',
            author: 'Miguel de Cervantes',
            source: PublicDomainSourceKind.wikimediaCommons,
            sourceIdentifier: 'File:Don_Quijote.pdf',
          ),
          PublicDomainBook(
            id: 'pd_wm_2',
            slug: 'azul',
            title: 'Azul',
            author: 'Rubén Darío',
            source: PublicDomainSourceKind.wikimediaCommons,
            sourceIdentifier: 'File:Azul.pdf',
          ),
        ],
      );

      final aggregated = AggregatedPublicDomainSource(
        sources: [failingSource, archiveSource, wikiSource],
      );

      final books = await aggregated.queryCatalog(
        const PublicDomainQuery(language: 'es'),
      );
      expect(books.map((b) => b.id).toList(), ['pd_ia_1', 'pd_wm_2']);
    });
  });
}

class _StubSource implements PublicDomainPdfSource {
  @override
  final PublicDomainSourceKind sourceKind;
  final Future<List<PublicDomainBook>> Function(PublicDomainQuery query) onQuery;

  _StubSource(this.sourceKind, {required this.onQuery});

  @override
  Future<List<PublicDomainBook>> fetchFeatured({
    String language = 'es',
    String? categoryId,
    int page = 1,
    int limit = 16,
  }) =>
      onQuery(
        PublicDomainQuery(
          language: language,
          categoryId: categoryId,
          page: page,
          limit: limit,
        ),
      );

  @override
  Future<List<PublicDomainBook>> searchBooks(PublicDomainQuery query) =>
      onQuery(query);

  @override
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book) async => book;
}
