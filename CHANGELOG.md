# Changelog

## 2.0.0
- Replaced legacy EPUB / Provider / ObjectDB / Dio / xml2json stack with SINT + `http` + `hive_ce_flutter`.
- Added pluggable multi-API public-domain PDF catalog (`OpenLibraryPdfSource`, `InternetArchivePdfSource`, `WikimediaCommonsPdfSource`, and `AggregatedPublicDomainSource`).
- Added `PublicDomainBook.toAppReleaseItem()` handoff to EMXI's PDF reader (`AppRouteConstants.reading` with `isFree: true`) for full reading and `neom_tts` narration without self-hosted storage or dependency on `neom_books`.
- Preserved and hardened anti-SSRF URL validation in `PublicDomainUrlGuard`.
