import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:neom_commons/app_flavour.dart';
import 'package:neom_commons/ui/theme/app_color.dart';
import 'package:neom_commons/ui/theme/app_theme.dart';
import 'package:neom_commons/ui/widgets/web_responsive_grid.dart';
import 'package:sint/sint.dart';

import '../domain/models/public_domain_book.dart';
import '../utils/constants/freebooks_constants.dart';
import '../utils/constants/freebooks_translation_constants.dart';
import 'freebooks_catalog_controller.dart';
import 'widgets/freebook_card.dart';

/// Public-domain PDF book catalog page matching EMXI's `DigitalLibraryHomePage`
/// layout on Mobile, Desktop, and Web (with optional injected [sidebar]).
class FreebooksHomePage extends StatelessWidget {
  final Widget? sidebar;

  const FreebooksHomePage({super.key, this.sidebar});

  @override
  Widget build(BuildContext context) {
    final isWebWide = kIsWeb && MediaQuery.of(context).size.width > 900;

    return SintBuilder<FreebooksCatalogController>(
      id: FreebooksConstants.pageIdCatalog,
      init: Sint.isRegistered<FreebooksCatalogController>()
          ? null
          : FreebooksCatalogController(),
      builder: (controller) {
        final scaffold = Scaffold(
          backgroundColor: AppFlavour.getBackgroundColor(),
          appBar: isWebWide
              ? null
              : AppBar(
                  backgroundColor: AppColor.surfaceElevated,
                  elevation: 0,
                  title: Text(
                    FreebooksTranslationConstants.catalogTitle.tr,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  actions: [
                    Obx(
                      () => IconButton(
                        tooltip: FreebooksTranslationConstants.favorites.tr,
                        icon: Icon(
                          controller.showFavoritesOnly.value
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: controller.showFavoritesOnly.value
                              ? Colors.pinkAccent
                              : Colors.white70,
                        ),
                        onPressed: controller.toggleFavoritesView,
                      ),
                    ),
                  ],
                ),
          body: Container(
            decoration: AppTheme.appBoxDecoration,
            height: AppTheme.fullHeight(context),
            child: RefreshIndicator(
              onRefresh: () => controller.loadCatalog(bypassCache: true),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isWebWide ? 24 : 14,
                        vertical: 16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(context, controller, isWebWide),
                          const SizedBox(height: 14),
                          _buildSearchBar(controller),
                          const SizedBox(height: 12),
                          _buildLanguageAndSourceBar(controller, isWebWide),
                          const SizedBox(height: 10),
                          _buildCategoryBar(controller, isWebWide),
                          Obx(() {
                            if (controller.recentlyRead.isEmpty ||
                                controller.showFavoritesOnly.value) {
                              return const SizedBox.shrink();
                            }
                            return _buildRecentlyOpenedShelf(controller);
                          }),
                          const SizedBox(height: 16),
                          _buildCatalogBody(context, controller),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        if (isWebWide && sidebar != null) {
          return Row(
            children: [
              sidebar!,
              Expanded(child: scaffold),
            ],
          );
        }
        return scaffold;
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    FreebooksCatalogController controller,
    bool isWebWide,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.public_rounded,
                    color: AppColor.bondiBlue,
                    size: isWebWide ? 28 : 22,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      FreebooksTranslationConstants.catalogTitle.tr,
                      style: TextStyle(
                        fontSize: isWebWide ? 28 : 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColor.bondiBlue.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColor.bondiBlue.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      FreebooksTranslationConstants.pdfTtsReady.tr,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColor.bondiBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                FreebooksTranslationConstants.catalogSubtitle.tr,
                style: TextStyle(fontSize: 13, color: Colors.grey[400]),
              ),
            ],
          ),
        ),
        if (isWebWide)
          Obx(
            () => _buildPillChip(
              label:
                  '${FreebooksTranslationConstants.favorites.tr} (${controller.favorites.length})',
              icon: controller.showFavoritesOnly.value
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              isSelected: controller.showFavoritesOnly.value,
              onTap: controller.toggleFavoritesView,
            ),
          ),
      ],
    );
  }

  Widget _buildSearchBar(FreebooksCatalogController controller) {
    return TextField(
      controller: controller.searchController,
      onChanged: controller.onSearchChanged,
      onSubmitted: controller.submitSearch,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: FreebooksTranslationConstants.searchHint.tr,
        hintStyle: TextStyle(color: Colors.grey[500], fontSize: 14),
        prefixIcon: Icon(Icons.search_rounded, color: AppColor.bondiBlue),
        suffixIcon: Obx(
          () => controller.searchQuery.value.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: controller.clearSearch,
                )
              : const SizedBox.shrink(),
        ),
        filled: true,
        fillColor: AppColor.surfaceElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColor.bondiBlue, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildLanguageAndSourceBar(
    FreebooksCatalogController controller,
    bool isWebWide,
  ) {
    return Obx(() {
      final chips = <Widget>[
        ...FreebooksConstants.supportedLanguages.map(
          (lang) => _buildPillChip(
            label: lang.label,
            isSelected: controller.selectedLanguage.value == lang.code,
            onTap: () => controller.selectLanguage(lang.code),
          ),
        ),
        const SizedBox(width: 6),
        _buildPillChip(
          label: FreebooksTranslationConstants.allSources.tr,
          isSelected: controller.selectedSource.value == null,
          onTap: () => controller.selectSource(null),
        ),
        ...PublicDomainSourceKind.values.map(
          (src) => _buildPillChip(
            label: src.displayName,
            isSelected: controller.selectedSource.value == src,
            onTap: () => controller.selectSource(src),
          ),
        ),
      ];

      if (isWebWide) {
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: chips,
        );
      }

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: chips
              .map(
                (chip) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: chip,
                ),
              )
              .toList(),
        ),
      );
    });
  }

  Widget _buildCategoryBar(
    FreebooksCatalogController controller,
    bool isWebWide,
  ) {
    return Obx(() {
      final chips = <Widget>[
        _buildPillChip(
          label: FreebooksTranslationConstants.allCategories.tr,
          isSelected: controller.selectedCategoryId.value == null &&
              !controller.showFavoritesOnly.value,
          onTap: () => controller.selectCategory(null),
        ),
        ...FreebooksConstants.categories.map(
          (cat) => _buildPillChip(
            label: cat.translationKey.tr,
            isSelected: controller.selectedCategoryId.value == cat.id &&
                !controller.showFavoritesOnly.value,
            onTap: () => controller.selectCategory(cat.id),
          ),
        ),
      ];

      if (isWebWide) {
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: chips,
        );
      }

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: chips
              .map(
                (chip) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: chip,
                ),
              )
              .toList(),
        ),
      );
    });
  }

  Widget _buildRecentlyOpenedShelf(FreebooksCatalogController controller) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            FreebooksTranslationConstants.recentlyRead.tr,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: controller.recentlyRead.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final book = controller.recentlyRead[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => controller.openBookForReading(book),
                  child: Container(
                    width: 240,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColor.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColor.bondiBlue.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.menu_book_rounded,
                          color: AppColor.bondiBlue,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                book.author.isNotEmpty
                                    ? book.author
                                    : book.source.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey[400],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogBody(
    BuildContext context,
    FreebooksCatalogController controller,
  ) {
    return Obx(() {
      if (controller.isLoading.value && !controller.showFavoritesOnly.value) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 64),
          child: Center(child: CircularProgressIndicator()),
        );
      }

      final items = controller.visibleBooks;
      if (items.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 56),
          child: Center(
            child: Column(
              children: [
                Icon(
                  controller.showFavoritesOnly.value
                      ? Icons.favorite_border_rounded
                      : Icons.library_books_outlined,
                  size: 48,
                  color: Colors.grey[600],
                ),
                const SizedBox(height: 12),
                Text(
                  controller.showFavoritesOnly.value
                      ? FreebooksTranslationConstants.noFavorites.tr
                      : FreebooksTranslationConstants.noResults.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[400], fontSize: 15),
                ),
                if (!controller.showFavoritesOnly.value) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => controller.loadCatalog(bypassCache: true),
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(FreebooksTranslationConstants.retry.tr),
                  ),
                ],
              ],
            ),
          ),
        );
      }

      final width = MediaQuery.of(context).size.width;
      final columns = WebResponsiveGrid.getColumnCount(
        width,
        mobileColumns: 2,
        tabletColumns: 3,
        desktopColumns: 5,
        wideDesktopColumns: 6,
      );

      return Column(
        children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 0.56,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final book = items[index];
              return FreebookCard(
                book: book,
                isFavorite: controller.isFavorite(book.id),
                isLoadingPdf: controller.isOpeningBook(book.id),
                onTap: () => controller.openBookDetails(book),
                onReadNow: () => controller.openBookForReading(book),
                onToggleFavorite: () => controller.toggleFavorite(book),
              );
            },
          ),
          if (!controller.showFavoritesOnly.value && controller.hasMore.value)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: controller.isLoadingMore.value
                  ? const CircularProgressIndicator()
                  : OutlinedButton.icon(
                      onPressed: controller.loadMore,
                      icon: const Icon(Icons.expand_more_rounded),
                      label: Text(FreebooksTranslationConstants.loadMore.tr),
                    ),
            ),
        ],
      );
    });
  }

  Widget _buildPillChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? AppColor.bondiBlue75 : AppColor.surfaceElevated,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? AppColor.bondiBlue : Colors.grey[700]!,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: isSelected ? Colors.white : Colors.grey[300],
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Colors.white : Colors.grey[300],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
