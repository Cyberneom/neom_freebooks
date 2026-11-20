import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Curated category descriptor for public-domain PDF discovery.
class FreebooksCategory {
  final String id;
  final String translationKey;
  final String openLibrarySubject;
  final String archiveQuery;
  final String wikimediaQuery;

  const FreebooksCategory({
    required this.id,
    required this.translationKey,
    required this.openLibrarySubject,
    required this.archiveQuery,
    required this.wikimediaQuery,
  });
}

/// Language option supported by the multi-API public-domain catalog.
class FreebooksLanguage {
  final String code;
  final String iso639_2;
  final String label;
  final String archiveLanguageClause;

  const FreebooksLanguage({
    required this.code,
    required this.iso639_2,
    required this.label,
    required this.archiveLanguageClause,
  });
}

class FreebooksConstants {
  FreebooksConstants._();

  static const String pageIdCatalog = 'freebooksCatalog';
  static const String pageIdDetail = 'freebookDetail';

  /// Safe ceiling below `FileDownloader.maxDownloadBytes` (50 MiB).
  static const int maxPdfBytes = 45 * 1024 * 1024;

  static const Duration apiTimeout = Duration(seconds: 12);
  static const Duration metadataTimeout = Duration(seconds: 10);
  static const Duration cacheTtl = Duration(minutes: 10);

  static const String userAgent =
      'OpenNeom-Freebooks/2.0 (https://emxi.org; public-domain PDF catalog)';

  /// Avoids custom headers on Flutter Web (`BrowserClient`) so requests stay
  /// CORS-simple GETs without triggering forbidden-header warnings or OPTIONS
  /// preflights. Attaches a descriptive `User-Agent` on Mobile/Desktop.
  static Map<String, String> get requestHeaders =>
      kIsWeb ? const {} : const {'User-Agent': userAgent};

  static const List<FreebooksLanguage> supportedLanguages = [
    FreebooksLanguage(
      code: 'es',
      iso639_2: 'spa',
      label: 'Español',
      archiveLanguageClause: '(spa OR Spanish OR Español)',
    ),
    FreebooksLanguage(
      code: 'en',
      iso639_2: 'eng',
      label: 'English',
      archiveLanguageClause: '(eng OR English)',
    ),
    FreebooksLanguage(
      code: 'fr',
      iso639_2: 'fre',
      label: 'Français',
      archiveLanguageClause: '(fre OR fra OR French)',
    ),
    FreebooksLanguage(
      code: 'de',
      iso639_2: 'ger',
      label: 'Deutsch',
      archiveLanguageClause: '(ger OR deu OR German)',
    ),
  ];

  static FreebooksLanguage languageForCode(String? code) {
    final normalized = (code ?? 'es').trim().toLowerCase();
    for (final lang in supportedLanguages) {
      if (lang.code == normalized || lang.iso639_2 == normalized) {
        return lang;
      }
    }
    return supportedLanguages.first;
  }

  static const List<FreebooksCategory> categories = [
    FreebooksCategory(
      id: 'classics',
      translationKey: 'freebooksCategoryClassics',
      openLibrarySubject: 'classics',
      archiveQuery: 'subject:(classics OR literature OR literatura OR clasicos)',
      wikimediaQuery: '(novela OR poesia OR literatura OR quijote)',
    ),
    FreebooksCategory(
      id: 'fiction',
      translationKey: 'freebooksCategoryFiction',
      openLibrarySubject: 'fiction',
      archiveQuery: 'subject:(fiction OR novel OR novela OR cuentos)',
      wikimediaQuery: '(novela OR cuentos OR novel)',
    ),
    FreebooksCategory(
      id: 'poetry',
      translationKey: 'freebooksCategoryPoetry',
      openLibrarySubject: 'poetry',
      archiveQuery: 'subject:(poetry OR poesia OR poems OR versos)',
      wikimediaQuery: '(poesia OR poemas OR poems)',
    ),
    FreebooksCategory(
      id: 'philosophy',
      translationKey: 'freebooksCategoryPhilosophy',
      openLibrarySubject: 'philosophy',
      archiveQuery: 'subject:(philosophy OR filosofia OR ethics OR etica)',
      wikimediaQuery: '(filosofia OR philosophy OR ensayo)',
    ),
    FreebooksCategory(
      id: 'history',
      translationKey: 'freebooksCategoryHistory',
      openLibrarySubject: 'history',
      archiveQuery: 'subject:(history OR historia OR chronicles OR cronicas)',
      wikimediaQuery: '(historia OR history OR cronica)',
    ),
    FreebooksCategory(
      id: 'science',
      translationKey: 'freebooksCategoryScience',
      openLibrarySubject: 'science',
      archiveQuery: 'subject:(science OR ciencia OR astronomy OR physics)',
      wikimediaQuery: '(ciencia OR astronomy OR physics)',
    ),
  ];

  static FreebooksCategory? categoryById(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    final normalized = id.trim().toLowerCase();
    for (final cat in categories) {
      if (cat.id == normalized) return cat;
    }
    return null;
  }

  static String formatBytes(num bytes, int decimals) {
    if (bytes.isNaN || bytes.isInfinite || bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    final i = (math.log(bytes) / math.log(1024))
        .floor()
        .clamp(0, suffixes.length - 1);
    final value = bytes / math.pow(1024, i);
    final digits = i == 0 ? 0 : decimals.clamp(0, 3);
    return '${value.toStringAsFixed(digits)} ${suffixes[i]}';
  }

  static String slugify(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[áàäâ]'), 'a')
        .replaceAll(RegExp(r'[éèëê]'), 'e')
        .replaceAll(RegExp(r'[íìïî]'), 'i')
        .replaceAll(RegExp(r'[óòöô]'), 'o')
        .replaceAll(RegExp(r'[úùüû]'), 'u')
        .replaceAll('ñ', 'n')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (cleaned.isEmpty) return 'book';
    return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
  }
}
