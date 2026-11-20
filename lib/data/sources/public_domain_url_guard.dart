import '../../utils/constants/freebooks_constants.dart';

/// Hardened anti-SSRF and public-domain host validator for external PDF & cover URLs.
class PublicDomainUrlGuard {
  PublicDomainUrlGuard._();

  static const Set<String> allowedPdfHostSuffixes = {
    'archive.org',
    'upload.wikimedia.org',
  };

  static const Set<String> allowedMediaHostSuffixes = {
    'archive.org',
    'openlibrary.org',
    'upload.wikimedia.org',
  };

  static final RegExp _encodedTraversalOrNull = RegExp(
    r'(?:^|/)\.\.(?:/|$|\?|#)|%00|%2e%2e|%2e\.|\.%2e|%2f|%5c',
    caseSensitive: false,
  );

  static bool _hasUnsafeChars(String value) {
    for (int i = 0; i < value.length; i++) {
      final unit = value.codeUnitAt(i);
      if (unit <= 0x20 ||
          (unit >= 0x7F && unit <= 0x9F) ||
          unit == 0x061C ||
          (unit >= 0x200B && unit <= 0x200F) ||
          unit == 0x2028 ||
          unit == 0x2029 ||
          (unit >= 0x202A && unit <= 0x202E) ||
          (unit >= 0x2060 && unit <= 0x2069) ||
          unit == 0xFEFF) {
        return true;
      }
    }
    return false;
  }

  /// Validates that [uri] is a safe public `https` endpoint (anti-SSRF).
  static bool isSafePublicUri(Uri? uri, {bool requireHttps = true}) {
    if (uri == null || !uri.hasScheme) return false;
    final raw = uri.toString();
    if (raw.isEmpty ||
        raw.length > 4096 ||
        raw.contains('\\') ||
        _hasUnsafeChars(raw) ||
        _encodedTraversalOrNull.hasMatch(raw)) {
      return false;
    }

    final scheme = uri.scheme.toLowerCase();
    if (requireHttps ? scheme != 'https' : (scheme != 'https' && scheme != 'http')) {
      return false;
    }
    if (uri.userInfo.isNotEmpty) return false;

    var host = uri.host.trim().toLowerCase();
    if (host.startsWith('[') && host.endsWith(']') && host.length > 2) {
      host = host.substring(1, host.length - 1);
    }
    if (host.isEmpty ||
        !host.contains('.') ||
        host.endsWith('.') ||
        host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local') ||
        host.endsWith('.internal') ||
        host.endsWith('.lan') ||
        host.endsWith('.corp') ||
        host.endsWith('.home.arpa') ||
        host.endsWith('.onion')) {
      return false;
    }
    if (_isPrivateOrReservedIp(host)) return false;
    return true;
  }

  /// Validates raw string [rawUrl] before `Uri.tryParse` normalizes `..` segments.
  static bool isAllowedPublicDomainPdfUrl(String? rawUrl) {
    if (rawUrl == null) return false;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty ||
        trimmed.length > 4096 ||
        trimmed.contains('\\') ||
        _hasUnsafeChars(trimmed) ||
        _encodedTraversalOrNull.hasMatch(trimmed)) {
      return false;
    }
    return isAllowedPublicDomainPdfUri(Uri.tryParse(trimmed));
  }

  /// Validates that [uri] is both SSRF-safe AND hosted on a trusted public-domain
  /// PDF provider (`archive.org`, `*.archive.org`, `upload.wikimedia.org`).
  static bool isAllowedPublicDomainPdfUri(Uri? uri) {
    if (!isSafePublicUri(uri, requireHttps: true)) return false;
    final host = uri!.host.trim().toLowerCase();
    final matchesHost = allowedPdfHostSuffixes.any(
      (suffix) => host == suffix || host.endsWith('.$suffix'),
    );
    if (!matchesHost) return false;
    return uri.path.toLowerCase().endsWith('.pdf');
  }

  /// Validates that [rawUrl] is a safe cover/thumbnail URL on a trusted host.
  static bool isAllowedCoverUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return false;
    final uri = Uri.tryParse(rawUrl.trim());
    if (!isSafePublicUri(uri, requireHttps: true)) return false;
    final host = uri!.host.trim().toLowerCase();
    return allowedMediaHostSuffixes.any(
      (suffix) => host == suffix || host.endsWith('.$suffix'),
    );
  }

  /// Strips tracking parameters (such as Wikimedia `utm_*`) from a URL.
  static String stripTrackingQueryParams(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasQuery) return trimmed;
    final kept = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      final lower = key.toLowerCase();
      if (!lower.startsWith('utm_')) {
        kept[key] = value;
      }
    });
    if (kept.isEmpty) {
      return Uri(
        scheme: uri.scheme,
        userInfo: uri.userInfo,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: uri.path,
        fragment: uri.hasFragment ? uri.fragment : null,
      ).toString();
    }
    return uri.replace(queryParameters: kept).toString();
  }

  static bool isAcceptableFileSize(int? bytes) {
    if (bytes == null) return true;
    return bytes > 0 && bytes <= FreebooksConstants.maxPdfBytes;
  }

  static bool _isPrivateOrReservedIp(String host) {
    final ipv4Parts = host.split('.');
    if (ipv4Parts.length == 4 &&
        ipv4Parts.every((p) => p.isNotEmpty && int.tryParse(p) != null)) {
      final octets = ipv4Parts.map(int.parse).toList(growable: false);
      if (octets.any((o) => o < 0 || o > 255)) return true;
      final a = octets[0];
      final b = octets[1];
      if (a == 0 || a == 10 || a == 127) return true;
      if (a == 169 && b == 254) return true;
      if (a == 172 && b >= 16 && b <= 31) return true;
      if (a == 192 && b == 168) return true;
      if (a == 100 && b >= 64 && b <= 127) return true;
      if (a >= 224) return true;
      return false;
    }

    if (!host.contains(':') && RegExp(r'^[0-9.xX]+$').hasMatch(host)) {
      return true;
    }

    if (host.contains(':')) {
      final normalized = host.split('%').first;
      if (normalized == '::' ||
          normalized == '::1' ||
          normalized == '0:0:0:0:0:0:0:1') {
        return true;
      }
      if (normalized.startsWith('fc') ||
          normalized.startsWith('fd') ||
          normalized.startsWith('fe8') ||
          normalized.startsWith('fe9') ||
          normalized.startsWith('fea') ||
          normalized.startsWith('feb')) {
        return true;
      }
      if (normalized.startsWith('::ffff:')) {
        final tail = normalized.substring('::ffff:'.length);
        if (tail.contains('.')) return _isPrivateOrReservedIp(tail);
        final hexParts = tail.split(':');
        if (hexParts.length == 2) {
          final hi = int.tryParse(hexParts[0], radix: 16);
          final lo = int.tryParse(hexParts[1], radix: 16);
          if (hi == null || lo == null) return true;
          final dotted =
              '${(hi >> 8) & 0xff}.${hi & 0xff}.${(lo >> 8) & 0xff}.${lo & 0xff}';
          return _isPrivateOrReservedIp(dotted);
        }
        return true;
      }
      return true;
    }
    return false;
  }
}
