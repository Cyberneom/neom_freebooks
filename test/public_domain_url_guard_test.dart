import 'package:flutter_test/flutter_test.dart';
import 'package:neom_freebooks/neom_freebooks.dart';

void main() {
  group('PublicDomainUrlGuard', () {
    test('allows trusted HTTPS public-domain PDF URLs', () {
      expect(
        PublicDomainUrlGuard.isAllowedPublicDomainPdfUri(
          Uri.parse('https://ia801608.us.archive.org/19/items/quijote/quijote.pdf'),
        ),
        isTrue,
      );
      expect(
        PublicDomainUrlGuard.isAllowedPublicDomainPdfUri(
          Uri.parse('https://archive.org/download/quijote/quijote.pdf'),
        ),
        isTrue,
      );
      expect(
        PublicDomainUrlGuard.isAllowedPublicDomainPdfUri(
          Uri.parse('https://upload.wikimedia.org/wikipedia/commons/a/ab/Libro.pdf'),
        ),
        isTrue,
      );
    });

    test('blocks SSRF, non-HTTPS, non-PDF, private IPs, and untrusted hosts', () {
      final blocked = [
        'http://archive.org/download/x/x.pdf',
        'https://127.0.0.1/book.pdf',
        'https://localhost/book.pdf',
        'https://169.254.169.254/latest/meta-data/book.pdf',
        'https://192.168.1.10/secret.pdf',
        'https://10.0.0.1/secret.pdf',
        'https://172.16.0.5/secret.pdf',
        'https://[::1]/secret.pdf',
        'https://[::ffff:127.0.0.1]/secret.pdf',
        'https://user:pass@archive.org/download/x/x.pdf',
        'https://archive.org/download/x/../../etc/passwd.pdf',
        'https://archive.org/download/x/book.epub',
        'https://evil.example.com/book.pdf',
        'https://archive.org.evil.com/book.pdf',
      ];
      for (final raw in blocked) {
        expect(
          PublicDomainUrlGuard.isAllowedPublicDomainPdfUrl(raw),
          isFalse,
          reason: 'Expected URL to be blocked: $raw',
        );
      }
    });

    test('strips Wikimedia UTM tracking parameters cleanly', () {
      const raw =
          'https://upload.wikimedia.org/wikipedia/commons/4/42/Book.pdf?utm_source=commons.wikimedia.org&utm_campaign=imageinfo&utm_content=original';
      expect(
        PublicDomainUrlGuard.stripTrackingQueryParams(raw),
        'https://upload.wikimedia.org/wikipedia/commons/4/42/Book.pdf',
      );
    });

    test('enforces max PDF size ceiling and formats bytes safely', () {
      expect(PublicDomainUrlGuard.isAcceptableFileSize(1024), isTrue);
      expect(
        PublicDomainUrlGuard.isAcceptableFileSize(FreebooksConstants.maxPdfBytes),
        isTrue,
      );
      expect(
        PublicDomainUrlGuard.isAcceptableFileSize(
          FreebooksConstants.maxPdfBytes + 1,
        ),
        isFalse,
      );
      expect(PublicDomainUrlGuard.isAcceptableFileSize(0), isFalse);
      expect(PublicDomainUrlGuard.isAcceptableFileSize(-5), isFalse);

      expect(FreebooksConstants.formatBytes(0, 1), '0 B');
      expect(FreebooksConstants.formatBytes(-10, 1), '0 B');
      expect(FreebooksConstants.formatBytes(double.nan, 1), '0 B');
      expect(FreebooksConstants.formatBytes(1536, 1), '1.5 KB');
      expect(FreebooksConstants.formatBytes(2 * 1024 * 1024, 1), '2.0 MB');
    });
  });
}
