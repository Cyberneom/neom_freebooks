import 'package:neom_core/domain/model/app_release_item.dart';
import 'package:neom_core/utils/enums/media_item_type.dart';
import 'package:neom_core/utils/enums/release_type.dart';

import '../../utils/constants/freebooks_constants.dart';

/// Identifies which open public-domain API provided a [PublicDomainBook].
enum PublicDomainSourceKind {
  openLibrary('open_library', 'Open Library'),
  internetArchive('internet_archive', 'Internet Archive'),
  wikimediaCommons('wikimedia_commons', 'Wikimedia Commons');

  final String id;
  final String displayName;

  const PublicDomainSourceKind(this.id, this.displayName);

  static PublicDomainSourceKind fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final value in PublicDomainSourceKind.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return PublicDomainSourceKind.internetArchive;
  }
}

/// Immutable representation of a public-domain PDF book retrieved from open APIs.
class PublicDomainBook {
  final String id;
  final String slug;
  final String title;
  final String author;
  final String description;
  final String coverUrl;
  final String pdfUrl;
  final String sourceUrl;
  final PublicDomainSourceKind source;
  final String sourceIdentifier;
  final List<String> iaCandidates;
  final String language;
  final List<String> categories;
  final int? publishedYear;
  final int pageCount;
  final int? fileSizeBytes;
  final String license;
  final bool supportsDirectCors;
  final int downloadCount;

  const PublicDomainBook({
    required this.id,
    required this.slug,
    required this.title,
    required this.author,
    this.description = '',
    this.coverUrl = '',
    this.pdfUrl = '',
    this.sourceUrl = '',
    required this.source,
    required this.sourceIdentifier,
    this.iaCandidates = const [],
    this.language = 'es',
    this.categories = const [],
    this.publishedYear,
    this.pageCount = 0,
    this.fileSizeBytes,
    this.license = 'Public Domain',
    this.supportsDirectCors = false,
    this.downloadCount = 0,
  });

  bool get hasResolvedPdf => pdfUrl.trim().isNotEmpty;

  String get formattedFileSize => fileSizeBytes != null && fileSizeBytes! > 0
      ? FreebooksConstants.formatBytes(fileSizeBytes!, 1)
      : '';

  /// Normalized key for cross-source deduplication.
  String get dedupKey {
    final normTitle = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ]+'), ' ')
        .trim();
    final normAuthor = author
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ]+'), ' ')
        .trim();
    return '$normTitle|$normAuthor';
  }

  PublicDomainBook copyWith({
    String? id,
    String? slug,
    String? title,
    String? author,
    String? description,
    String? coverUrl,
    String? pdfUrl,
    String? sourceUrl,
    PublicDomainSourceKind? source,
    String? sourceIdentifier,
    List<String>? iaCandidates,
    String? language,
    List<String>? categories,
    int? publishedYear,
    int? pageCount,
    int? fileSizeBytes,
    String? license,
    bool? supportsDirectCors,
    int? downloadCount,
  }) {
    return PublicDomainBook(
      id: id ?? this.id,
      slug: slug ?? this.slug,
      title: title ?? this.title,
      author: author ?? this.author,
      description: description ?? this.description,
      coverUrl: coverUrl ?? this.coverUrl,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      source: source ?? this.source,
      sourceIdentifier: sourceIdentifier ?? this.sourceIdentifier,
      iaCandidates: iaCandidates ?? this.iaCandidates,
      language: language ?? this.language,
      categories: categories ?? this.categories,
      publishedYear: publishedYear ?? this.publishedYear,
      pageCount: pageCount ?? this.pageCount,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      license: license ?? this.license,
      supportsDirectCors: supportsDirectCors ?? this.supportsDirectCors,
      downloadCount: downloadCount ?? this.downloadCount,
    );
  }

  /// Converts this public-domain book into an [AppReleaseItem] compatible with
  /// EMXI / `neom_books`'s `PDFViewerController` (`isRemote: true, isFree: true`)
  /// and `neom_tts` narration (`BookNarrationController`).
  AppReleaseItem toAppReleaseItem() {
    return AppReleaseItem(
      id: id,
      slug: slug,
      name: title,
      ownerName: author,
      description: description.isNotEmpty
          ? description
          : '$title — $author (${source.displayName}, $license)',
      imgUrl: coverUrl,
      previewUrl: pdfUrl,
      externalUrl: sourceUrl,
      language: language,
      categories: List<String>.from(categories),
      duration: pageCount > 0 ? pageCount : 0,
      publishedYear: publishedYear,
      metaOwner: '${source.displayName} · $license',
      type: ReleaseType.single,
      mediaType: MediaItemType.pdf,
      isRental: false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'slug': slug,
      'title': title,
      'author': author,
      'description': description,
      'coverUrl': coverUrl,
      'pdfUrl': pdfUrl,
      'sourceUrl': sourceUrl,
      'source': source.id,
      'sourceIdentifier': sourceIdentifier,
      'iaCandidates': iaCandidates,
      'language': language,
      'categories': categories,
      'publishedYear': publishedYear,
      'pageCount': pageCount,
      'fileSizeBytes': fileSizeBytes,
      'license': license,
      'supportsDirectCors': supportsDirectCors,
      'downloadCount': downloadCount,
    };
  }

  factory PublicDomainBook.fromJson(Map<String, dynamic> json) {
    return PublicDomainBook(
      id: (json['id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      coverUrl: (json['coverUrl'] ?? '').toString(),
      pdfUrl: (json['pdfUrl'] ?? '').toString(),
      sourceUrl: (json['sourceUrl'] ?? '').toString(),
      source: PublicDomainSourceKind.fromId(json['source']?.toString()),
      sourceIdentifier: (json['sourceIdentifier'] ?? '').toString(),
      iaCandidates: (json['iaCandidates'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      language: (json['language'] ?? 'es').toString(),
      categories: (json['categories'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      publishedYear: json['publishedYear'] is int
          ? json['publishedYear'] as int
          : int.tryParse(json['publishedYear']?.toString() ?? ''),
      pageCount: json['pageCount'] is int
          ? json['pageCount'] as int
          : int.tryParse(json['pageCount']?.toString() ?? '') ?? 0,
      fileSizeBytes: json['fileSizeBytes'] is int
          ? json['fileSizeBytes'] as int
          : int.tryParse(json['fileSizeBytes']?.toString() ?? ''),
      license: (json['license'] ?? 'Public Domain').toString(),
      supportsDirectCors: json['supportsDirectCors'] == true,
      downloadCount: json['downloadCount'] is int
          ? json['downloadCount'] as int
          : int.tryParse(json['downloadCount']?.toString() ?? '') ?? 0,
    );
  }
}
