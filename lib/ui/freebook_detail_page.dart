import 'package:flutter/material.dart';
import 'package:neom_commons/app_flavour.dart';
import 'package:neom_commons/ui/theme/app_color.dart';
import 'package:neom_commons/ui/theme/app_theme.dart';
import 'package:neom_commons/ui/widgets/images/handled_cached_network_image.dart';
import 'package:sint/sint.dart';

import '../domain/models/public_domain_book.dart';
import '../utils/constants/freebooks_constants.dart';
import '../utils/constants/freebooks_translation_constants.dart';
import 'freebooks_catalog_controller.dart';

/// Detail screen for a public-domain PDF book with direct launch into EMXI's
/// PDF + Neural TTS reader (`AppRouteConstants.reading`) and 3D Flipbook.
class FreebookDetailPage extends StatefulWidget {
  final PublicDomainBook? initialBook;

  const FreebookDetailPage({super.key, this.initialBook});

  @override
  State<FreebookDetailPage> createState() => _FreebookDetailPageState();
}

class _FreebookDetailPageState extends State<FreebookDetailPage> {
  late final FreebooksCatalogController _controller;
  PublicDomainBook? _book;

  @override
  void initState() {
    super.initState();
    _controller = Sint.isRegistered<FreebooksCatalogController>()
        ? Sint.find<FreebooksCatalogController>()
        : Sint.put(FreebooksCatalogController(autoLoad: false));

    if (widget.initialBook != null) {
      _book = widget.initialBook;
    } else if (Sint.arguments is List &&
        (Sint.arguments as List).isNotEmpty &&
        (Sint.arguments as List).first is PublicDomainBook) {
      _book = (Sint.arguments as List).first as PublicDomainBook;
    } else if (Sint.arguments is PublicDomainBook) {
      _book = Sint.arguments as PublicDomainBook;
    } else if ((Sint.routeParam ?? '').isNotEmpty) {
      _book = _controller.findBookByIdOrSlug(Sint.routeParam!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return SintBuilder<FreebooksCatalogController>(
      id: FreebooksConstants.pageIdDetail,
      builder: (controller) {
        if (book == null) {
          return Scaffold(
            backgroundColor: AppFlavour.getBackgroundColor(),
            appBar: AppBar(
              backgroundColor: AppColor.surfaceElevated,
              title: Text(FreebooksTranslationConstants.catalogTitle.tr),
            ),
            body: Center(
              child: Text(
                FreebooksTranslationConstants.noResults.tr,
                style: TextStyle(color: Colors.grey[400]),
              ),
            ),
          );
        }

        final activeBook =
            controller.findBookByIdOrSlug(book.id) ?? book;
        final isFav = controller.isFavorite(activeBook.id);
        final isOpening = controller.isOpeningBook(activeBook.id);

        return Scaffold(
          backgroundColor: AppFlavour.getBackgroundColor(),
          appBar: AppBar(
            backgroundColor: AppColor.surfaceElevated,
            elevation: 0,
            title: Text(
              activeBook.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            actions: [
              IconButton(
                tooltip: FreebooksTranslationConstants.favorites.tr,
                icon: Icon(
                  isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isFav ? Colors.pinkAccent : Colors.white70,
                ),
                onPressed: () => controller.toggleFavorite(activeBook),
              ),
            ],
          ),
          body: Container(
            decoration: AppTheme.appBoxDecoration,
            height: AppTheme.fullHeight(context),
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth > 680;
                        final cover = _buildCover(activeBook, isWide);
                        final details = _buildDetails(
                          activeBook,
                          controller,
                          isOpening,
                        );
                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              cover,
                              const SizedBox(width: 28),
                              Expanded(child: details),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(child: cover),
                            const SizedBox(height: 20),
                            details,
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCover(PublicDomainBook book, bool isWide) {
    final width = isWide ? 240.0 : 190.0;
    final height = width * 1.45;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: height,
        child: book.coverUrl.isNotEmpty
            ? HandledCachedNetworkImage(
                book.coverUrl,
                fit: BoxFit.cover,
                enableFullScreen: false,
              )
            : Container(
                color: AppColor.surfaceElevated,
                child: Icon(
                  Icons.auto_stories_rounded,
                  size: 64,
                  color: AppColor.bondiBlue,
                ),
              ),
      ),
    );
  }

  Widget _buildDetails(
    PublicDomainBook book,
    FreebooksCatalogController controller,
    bool isOpening,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildBadge(
              Icons.public_rounded,
              FreebooksTranslationConstants.publicDomainBadge.tr,
              AppColor.bondiBlue,
            ),
            _buildBadge(
              Icons.record_voice_over_rounded,
              FreebooksTranslationConstants.pdfTtsReady.tr,
              Colors.tealAccent,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          book.title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          book.author.isNotEmpty
              ? book.author
              : FreebooksTranslationConstants.unknownAuthor.tr,
          style: TextStyle(fontSize: 16, color: Colors.grey[300]),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColor.bondiBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isOpening
                  ? null
                  : () => controller.openBookForReading(book),
              icon: isOpening
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.menu_book_rounded),
              label: Text(
                isOpening
                    ? FreebooksTranslationConstants.resolvingPdf.tr
                    : FreebooksTranslationConstants.readAndListen.tr,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: AppColor.bondiBlue),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isOpening
                  ? null
                  : () => controller.openBookInFlipbook(book),
              icon: const Icon(Icons.auto_stories_outlined),
              label: Text(FreebooksTranslationConstants.openFlipbook.tr),
            ),
          ],
        ),
        const SizedBox(height: 22),
        _buildMetadataGrid(book),
        if (book.description.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            book.description,
            style: TextStyle(
              fontSize: 14,
              height: 1.55,
              color: Colors.grey[300],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMetadataGrid(PublicDomainBook book) {
    final rows = <(String, String)>[
      (FreebooksTranslationConstants.sourceLabel.tr, book.source.displayName),
      (FreebooksTranslationConstants.licenseLabel.tr, book.license),
      (
        FreebooksTranslationConstants.languageLabel.tr,
        FreebooksConstants.languageForCode(book.language).label,
      ),
      if (book.publishedYear != null)
        (FreebooksTranslationConstants.yearLabel.tr, '${book.publishedYear}'),
      if (book.pageCount > 0)
        (FreebooksTranslationConstants.pagesLabel.tr, '${book.pageCount}'),
      if (book.formattedFileSize.isNotEmpty)
        (FreebooksTranslationConstants.sizeLabel.tr, book.formattedFileSize),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColor.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 12,
        children: rows
            .map(
              (entry) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.$1,
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.$2,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildBadge(IconData icon, String label, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
