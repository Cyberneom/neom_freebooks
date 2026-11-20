import 'package:flutter_test/flutter_test.dart';
import 'package:neom_core/domain/model/app_release_item.dart';
import 'package:neom_core/utils/constants/app_route_constants.dart';
import 'package:neom_core/utils/enums/media_item_type.dart';
import 'package:neom_freebooks/neom_freebooks.dart';

void main() {
  group('PublicDomainBook model & AppReleaseItem bridge', () {
    test('maps cleanly to AppReleaseItem for EMXI PDF + TTS reader', () {
      const book = PublicDomainBook(
        id: 'pd_ol_OL123W',
        slug: 'pedro-paramo-public-test',
        title: 'Platero y yo',
        author: 'Juan Ramón Jiménez',
        description: 'Elegía andaluza en dominio público.',
        coverUrl: 'https://covers.openlibrary.org/b/id/999-L.jpg',
        pdfUrl: 'https://ia801608.us.archive.org/19/items/platero/platero.pdf',
        sourceUrl: 'https://openlibrary.org/works/OL123W',
        source: PublicDomainSourceKind.openLibrary,
        sourceIdentifier: 'platero',
        iaCandidates: ['platero'],
        language: 'es',
        categories: ['poetry', 'classics'],
        publishedYear: 1914,
        pageCount: 184,
        fileSizeBytes: 3400000,
        license: 'Public Domain',
      );

      final item = book.toAppReleaseItem();
      expect(item.id, book.id);
      expect(item.slug, book.slug);
      expect(item.name, 'Platero y yo');
      expect(item.ownerName, 'Juan Ramón Jiménez');
      expect(item.previewUrl, book.pdfUrl);
      expect(item.imgUrl, book.coverUrl);
      expect(item.language, 'es');
      expect(item.duration, 184);
      expect(item.publishedYear, 1914);
      expect(item.mediaType, MediaItemType.pdf);
      expect(item.isRental, isFalse);
      expect(item.metaOwner, 'Open Library · Public Domain');

      final roundTripped = PublicDomainBook.fromJson(book.toJson());
      expect(roundTripped.id, book.id);
      expect(roundTripped.pdfUrl, book.pdfUrl);
      expect(roundTripped.source, PublicDomainSourceKind.openLibrary);
      expect(roundTripped.iaCandidates, ['platero']);
    });
  });

  group('FreebooksCatalogController & FreebooksHiveStore', () {
    test('loads catalog, toggles favorites, resolves PDF, and opens EMXI reader with isFree=true', () async {
      final navigatedCalls = <(String, dynamic)>[];
      const unresolvedBook = PublicDomainBook(
        id: 'pd_ia_quijote',
        slug: 'don-quijote',
        title: 'Don Quijote de la Mancha',
        author: 'Miguel de Cervantes',
        source: PublicDomainSourceKind.internetArchive,
        sourceIdentifier: 'quijote',
        iaCandidates: ['quijote'],
        language: 'es',
      );

      final source = AggregatedPublicDomainSource(
        sources: [
          _FakePdfSource(
            PublicDomainSourceKind.internetArchive,
            books: const [unresolvedBook],
            resolvedPdfUrl:
                'https://ia801608.us.archive.org/19/items/quijote/quijote.pdf',
            resolvedPageCount: 380,
          ),
        ],
      );

      final store = FreebooksHiveStore(useMemoryOnly: true);
      final controller = FreebooksCatalogController(
        source: source,
        store: store,
        autoLoad: false,
        navigate: (route, {arguments}) {
          navigatedCalls.add((route, arguments));
          return null;
        },
      );

      await controller.loadCatalog();
      expect(controller.books, hasLength(1));
      expect(controller.books.first.hasResolvedPdf, isFalse);

      await controller.toggleFavorite(unresolvedBook);
      expect(controller.isFavorite(unresolvedBook.id), isTrue);

      final opened = await controller.openBookForReading(unresolvedBook);
      expect(opened, isTrue);
      expect(controller.recentlyRead, hasLength(1));
      expect(controller.recentlyRead.first.hasResolvedPdf, isTrue);

      expect(navigatedCalls, hasLength(1));
      expect(
        navigatedCalls.first.$1,
        AppRouteConstants.readingPath(
          unresolvedBook.id,
          slug: unresolvedBook.slug,
        ),
      );
      final args = navigatedCalls.first.$2 as List<dynamic>;
      expect(args, hasLength(3));
      expect(args[0], isA<AppReleaseItem>());
      final releaseItem = args[0] as AppReleaseItem;
      expect(
        releaseItem.previewUrl,
        'https://ia801608.us.archive.org/19/items/quijote/quijote.pdf',
      );
      expect(releaseItem.duration, 380);
      expect(args[1], isTrue); // isRemote
      expect(args[2], isTrue); // isFree (100% unlocked + TTS + no NUPALE)

      // Opening in Flipbook uses cached resolved PDF immediately.
      final openedFlipbook = await controller.openBookInFlipbook(unresolvedBook);
      expect(openedFlipbook, isTrue);
      expect(navigatedCalls, hasLength(2));
      expect(navigatedCalls.last.$1, '/flipbook/reader');
      expect(navigatedCalls.last.$2, [
        'https://ia801608.us.archive.org/19/items/quijote/quijote.pdf',
        unresolvedBook.id,
      ]);

      controller.onClose();
    });

    test('refuses to open books with unsafe or unresolvable PDF URLs', () async {
      final navigatedCalls = <(String, dynamic)>[];
      const badBook = PublicDomainBook(
        id: 'pd_ia_bad',
        slug: 'bad-book',
        title: 'Unsafe Book',
        author: 'Nobody',
        pdfUrl: 'http://127.0.0.1/internal.pdf',
        source: PublicDomainSourceKind.internetArchive,
        sourceIdentifier: 'bad',
      );

      final source = AggregatedPublicDomainSource(
        sources: [
          _FakePdfSource(
            PublicDomainSourceKind.internetArchive,
            books: const [badBook],
            resolvedPdfUrl: 'http://127.0.0.1/internal.pdf',
          ),
        ],
      );

      final controller = FreebooksCatalogController(
        source: source,
        store: FreebooksHiveStore(useMemoryOnly: true),
        autoLoad: false,
        navigate: (route, {arguments}) {
          navigatedCalls.add((route, arguments));
          return null;
        },
      );

      final opened = await controller.openBookForReading(badBook);
      expect(opened, isFalse);
      expect(navigatedCalls, isEmpty);
      controller.onClose();
    });
  });

  group('Routes & 4-locale translation parity', () {
    test('registers /freebooks and /freebooks/:bookId routes', () {
      final routeNames = FreebooksRoutes.routes.map((r) => r.name).toSet();
      expect(routeNames, contains(AppRouteConstants.freebooks));
      expect(routeNames, contains(AppRouteConstants.freebookDetails));
    });

    test('all 4 translation tables share exact key parity', () {
      final esKeys = FreebooksEsTranslations.values.keys.toSet();
      final enKeys = FreebooksEnTranslations.values.keys.toSet();
      final frKeys = FreebooksFrTranslations.values.keys.toSet();
      final deKeys = FreebooksDeTranslations.values.keys.toSet();

      expect(esKeys, isNotEmpty);
      expect(enKeys, equals(esKeys));
      expect(frKeys, equals(esKeys));
      expect(deKeys, equals(esKeys));
    });
  });
}

class _FakePdfSource implements PublicDomainPdfSource {
  @override
  final PublicDomainSourceKind sourceKind;
  final List<PublicDomainBook> books;
  final String resolvedPdfUrl;
  final int resolvedPageCount;

  _FakePdfSource(
    this.sourceKind, {
    required this.books,
    required this.resolvedPdfUrl,
    this.resolvedPageCount = 0,
  });

  @override
  Future<List<PublicDomainBook>> fetchFeatured({
    String language = 'es',
    String? categoryId,
    int page = 1,
    int limit = 16,
  }) async =>
      books;

  @override
  Future<List<PublicDomainBook>> searchBooks(PublicDomainQuery query) async =>
      books;

  @override
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book) async =>
      book.copyWith(
        pdfUrl: resolvedPdfUrl,
        pageCount: resolvedPageCount,
      );
}
