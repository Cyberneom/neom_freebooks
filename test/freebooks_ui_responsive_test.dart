import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neom_core/domain/model/app_release_item.dart';
import 'package:neom_core/utils/constants/app_route_constants.dart';
import 'package:neom_freebooks/neom_freebooks.dart';
import 'package:sint/sint.dart';

void main() {
  const sampleBook = PublicDomainBook(
    id: 'pd_wm_99',
    slug: 'azul-ruben-dario',
    title: 'Azul',
    author: 'Rubén Darío',
    description: 'Clásico del modernismo hispanoamericano en dominio público.',
    pdfUrl:
        'https://upload.wikimedia.org/wikipedia/commons/3/3e/Azul_-_Ruben_Dario.pdf',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Azul_-_Ruben_Dario.pdf',
    source: PublicDomainSourceKind.wikimediaCommons,
    sourceIdentifier: 'File:Azul_-_Ruben_Dario.pdf',
    language: 'es',
    categories: ['poetry', 'classics'],
    publishedYear: 1888,
    pageCount: 164,
    fileSizeBytes: 2600000,
    license: 'Public Domain',
    supportsDirectCors: true,
  );

  tearDown(() {
    Sint.reset();
  });

  testWidgets('FreebooksHomePage renders cleanly on mobile (390x844) and launches EMXI PDF+TTS reader', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final navigated = <(String, dynamic)>[];
    final controller = FreebooksCatalogController(
      source: AggregatedPublicDomainSource(
        sources: [_StaticSource(const [sampleBook])],
      ),
      store: FreebooksHiveStore(useMemoryOnly: true),
      autoLoad: false,
      navigate: (route, {arguments}) {
        navigated.add((route, arguments));
        return null;
      },
    );
    Sint.put<FreebooksCatalogController>(controller);
    await controller.loadCatalog();

    await tester.pumpWidget(
      SintMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('es', 'MX'),
        home: const FreebooksHomePage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dominio Público'), findsWidgets);
    expect(find.text('Azul'), findsWidgets);
    expect(find.text('Rubén Darío'), findsOneWidget);
    expect(find.text('PDF · TTS'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Book card + "Leer" button should be visible above the fold on mobile!
    await tester.ensureVisible(find.text('Leer'));
    await tester.tap(find.text('Leer'));
    await tester.pumpAndSettle();

    expect(navigated, hasLength(1));
    expect(
      navigated.first.$1,
      AppRouteConstants.readingPath(sampleBook.id, slug: sampleBook.slug),
    );
    final args = navigated.first.$2 as List<dynamic>;
    expect(args[0], isA<AppReleaseItem>());
    expect(args[1], isTrue);
    expect(args[2], isTrue);
  });

  testWidgets('FreebooksHomePage renders cleanly on desktop/web wide viewport (1280x900)', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = FreebooksCatalogController(
      source: AggregatedPublicDomainSource(
        sources: [_StaticSource(const [sampleBook])],
      ),
      store: FreebooksHiveStore(useMemoryOnly: true),
      autoLoad: false,
    );
    Sint.put<FreebooksCatalogController>(controller);
    await controller.loadCatalog();

    await tester.pumpWidget(
      SintMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('es', 'MX'),
        home: const FreebooksHomePage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Azul'), findsWidgets);
    expect(find.text('Wikimedia Commons'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FreebookDetailPage renders cleanly on wide viewport and launches PDF+TTS and Flipbook', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final navigated = <(String, dynamic)>[];
    final controller = FreebooksCatalogController(
      source: AggregatedPublicDomainSource(
        sources: [_StaticSource(const [sampleBook])],
      ),
      store: FreebooksHiveStore(useMemoryOnly: true),
      autoLoad: false,
      navigate: (route, {arguments}) {
        navigated.add((route, arguments));
        return null;
      },
    );
    Sint.put<FreebooksCatalogController>(controller);

    await tester.pumpWidget(
      SintMaterialApp(
        translations: _TestTranslations(),
        locale: const Locale('es', 'MX'),
        home: const FreebookDetailPage(initialBook: sampleBook),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Leer PDF y Escuchar (TTS)'), findsOneWidget);
    expect(find.text('Abrir en Flipbook'), findsOneWidget);
    expect(find.text('Dominio Público · Gratis'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Leer PDF y Escuchar (TTS)'));
    await tester.pumpAndSettle();
    expect(navigated, hasLength(1));
    expect(
      navigated.first.$1,
      AppRouteConstants.readingPath(sampleBook.id, slug: sampleBook.slug),
    );

    await tester.tap(find.text('Abrir en Flipbook'));
    await tester.pumpAndSettle();
    expect(navigated, hasLength(2));
    expect(navigated.last.$1, '/flipbook/reader');
  });
}

class _StaticSource implements PublicDomainPdfSource {
  final List<PublicDomainBook> _items;
  _StaticSource(this._items);

  @override
  PublicDomainSourceKind get sourceKind =>
      PublicDomainSourceKind.wikimediaCommons;

  @override
  Future<List<PublicDomainBook>> fetchFeatured({
    String language = 'es',
    String? categoryId,
    int page = 1,
    int limit = 16,
  }) async =>
      _items;

  @override
  Future<List<PublicDomainBook>> searchBooks(PublicDomainQuery query) async =>
      _items;

  @override
  Future<PublicDomainBook?> resolvePdf(PublicDomainBook book) async => book;
}

class _TestTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
        'es_MX': FreebooksEsTranslations.values,
        'en_US': FreebooksEnTranslations.values,
      };
}
