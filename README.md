# neom_freebooks

Public-domain PDF book catalog module for Open Neom and EMXI.

## Highlights (v2.0.0)
- **Zero self-hosted PDF storage**: aggregates verified, selectable-text public-domain PDFs from multiple open internet APIs behind a pluggable `PublicDomainPdfSource` contract:
  - **Open Library** (`openlibrary.org/search.json`, filtered strictly to `ebook_access == "public"` & `public_scan_b == true`) with Internet Archive `Text PDF` resolution.
  - **Internet Archive** (`archive.org`, filtered strictly to `format:"Text PDF"` public-domain works with direct HTTP 200 host/dir resolution).
  - **Wikimedia Commons** (`commons.wikimedia.org/w/api.php`, filtered strictly to `mime == "application/pdf"` with native `Access-Control-Allow-Origin: *`).
- **Native EMXI PDF Reader + TTS integration**: maps each `PublicDomainBook` via `.toAppReleaseItem()` and launches `AppRouteConstants.readingPath(id, slug: slug)` with `arguments: [item, true, true]` (`isRemote: true`, `isFree: true`), unlocking full-document reading, `neom_tts` Neural/Local narration, last-page resume, and optional 3D Flipbook viewing without any dependency cycle on `neom_books`.
- **Hardened security**: anti-SSRF host/scheme/IP validation (`PublicDomainUrlGuard`), max file-size guard (`45 MiB`), and Hive CE local favorites/history persistence.
