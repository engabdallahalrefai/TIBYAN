# TIBYAN — On-demand Quran Page Data Strategy

**Status:** Approved product/architecture direction  
**Branch:** `feature/quran-engine-foundation`  
**Baseline:** `eedc9dbf34efb1a55ca4c1b91750789474ff09cf`  
**Edition:** KFGQPC Madani Mushaf, Hafs 'an Asim  
**Page-data release:** `data-v0.6.0`  
**Flutter package:** `qvp_flutter 0.11.0` (pinned in TIBYAN `pubspec.yaml`).

Compatibility finding (checked 7 December 2026):
- pub.dev currently lists `qvp_flutter 0.11.0` as the latest stable release; its minimum Dart SDK is 3.6.
- The matching Quran Engine tag `v0.11.0` declares Dart `>=3.6.0 <4.0.0` and Flutter `>=3.22.0`.
- TIBYAN declares Dart `^3.11.5`, and its committed lockfile records a Flutter package constraint of `>=3.41.0`. The declared SDK constraints are compatible.
- The earlier warning about pub.dev `0.7.0` requiring Dart 3.13 was based on stale package metadata and is superseded by the published `0.11.0` release.
- The user has run `flutter analyze` successfully and all 19 then-existing tests passed after resolving `qvp_flutter`. This confirms that the engine package is present in the local toolchain; an on-device QVP native-load/render test remains outstanding.
- The `v0.11.0` changelog states that iOS/macOS obtain the XCFramework at build time and verify its checksum; Android support is included in the package.

## 1. Product decision

TIBYAN must **not download all 604 Mushaf pages on installation or when a Surah is opened**.

The app downloads a page only when it is required by the learner's current reading/recitation activity. It may prepare the next likely page in the background, but it must not download the rest of a Surah merely because that Surah is selected.

The complete Mushaf archive is an optional explicit offline-download action, not the default onboarding or session behaviour.

This is an offline-first, demand-paged reader:
- First view of a page: fetch that page if it is not already cached.
- Subsequent view: load the verified local file.
- Current page: highest download priority.
- Next page in the active reading direction: prefetch at low priority.
- Other pages: do nothing until they are requested or explicitly included in a planned recitation assignment.

## 2. Confirmed source layout

Quran Engine separates its native renderer from page data. The Flutter package contains engine code, not the Mushaf page corpus. Page data is downloaded separately.

Pinned starting data source:

`https://cdn.quran.ws/qvp/v0.6.0/`

Data release:
- `data-v0.6.0`
- Edition: Hafs / KFGQPC Madani
- 604 individual `.qvp` page files
- 604 optional `.words.json` sidecars
- `atlas.qva` cross-page index
- 604 optional `.qvl` letter layers

Per-file endpoints:
- `manifest.json`
- `NNN.qvp`
- `NNN.words.json`
- `atlas.qva`
- `NNN.qvl` (where listed in that release's manifest)

The CDN publishes immutable versioned page URLs. Its manifest lists each file's size and SHA-256 digest. The CDN documentation says clients should fetch nearby pages and cache them; no full data set is required up front.

References:
- https://quran.ws/docs/build/offline/
- https://quran.ws/docs/reference/quran-engine/
- https://github.com/quran-ws/quran-engine/blob/v0.10.0/docs/CDN.md
- https://github.com/quran-ws/quran-engine/blob/v0.10.0/docs/DATA.md
- https://pub.dev/packages/qvp_flutter

Do not use a mutable `latest` URL in production. The app pins the edition and page-data release in its own configuration. Engine package version and data release version are independent version lines; upgrade them deliberately and test them together.

## 3. What should be downloaded for each page?

### Required for basic page rendering and Surah Focus

- `NNN.qvp`: required. It contains the page geometry, word records, ayah fragments, lines and decorations.

This file should be sufficient to render the printed page, resolve words by Surah/Ayah identity, identify page decorations and implement the initial Surah Focus spike.

The engine API exposes:
- `page.targetWords('surah:N')` for the words of a Surah present on the current page.
- `page.words` / `page.ayahs` / `page.lines` / `page.decorations`.
- `page.surahHeaders()` and `page.surahHeadersView()` for title geometry.
- decoration metadata for Surah banners, basmalah, ayah marks and page furniture.

Therefore Surah Focus should be built from semantic page data and the engine's own layout transform, not from manually authored page rectangles.

### Optional, fetched only when a feature needs it

- `NNN.words.json`: optional text sidecar with five forms per word. Fetch when TIBYAN needs the additional textual forms, richer copy/search/citation or a feature that explicitly requests them. Do not make it a prerequisite for drawing a page or calculating Surah Focus.
- `NNN.qvl`: optional letter layer. Fetch only when the user opens a feature that needs single-letter identification, hit testing, highlighting or letter-level Tajweed/recitation. Do not download all 604 letter layers by default.
- `atlas.qva`: small cross-page index for page/ayah/Surah/Juz/Hizb lookup. It can be fetched once when global navigation requires it. TIBYAN's existing `SurahInfo` already supplies the current Surah page ranges, so the atlas is not a blocker for the first page-rendering milestone.
- `ornaments.qvo`: optional ornament set. Defer unless TIBYAN deliberately adopts a separate ornament set. The original QVP page already carries its native decorations.

The whole `.qvl` corpus is about 8.3 MB, while a representative `.qvp` page is about 37.4 KB and its words sidecar about 4.2 KB. These are documented examples, not a hard maximum for every page.

## 4. Page download lifecycle

Implement a dedicated data layer. Widgets must not construct CDN URLs or download files directly.

Suggested components:

- `QuranDataConfig`: edition ID, data release, CDN base URL, supported asset kinds.
- `QuranDataManifestRepository`: retrieves and parses the pinned release manifest.
- `MushafPageRepository`: `ensurePageAvailable(pageNumber)`, loads QVP bytes from disk or downloads them.
- `QuranAssetDownloader`: HTTP transfer, retries, cancellation, bounded concurrency and progress.
- `QuranAssetCache`: local paths, verified metadata, cache eviction and storage accounting.
- `QvpPageLoader`: opens the verified bytes using `QvpEngine`, owns native page handles and disposes them safely.

Suggested state machine:

`notCached → queued → downloading → verifying → cached → loaded`

Failure states must distinguish:
- offline and not cached;
- HTTP/network failure;
- manifest entry missing;
- digest mismatch;
- invalid/corrupt QVP file;
- engine parse failure.

A retry must not expose a partial file to the renderer.

### Download algorithm

1. Resolve page number within 1..604 and the configured edition.
2. Check the local cache for the exact edition + data version + page + asset kind.
3. If file and verified digest metadata exist, load locally; do not contact the network.
4. Otherwise obtain the page's size and SHA-256 from the pinned manifest.
5. Download to a temporary file.
6. Validate HTTP status, expected size and SHA-256.
7. Validate the QVP magic/version and ask the engine to load it.
8. Atomically move it into the cache and persist its metadata.
9. Only then report the page as ready to the reader.

Use a single shared in-flight future per asset key. Two widgets requesting the same page must share one download and must not create duplicate files or network traffic.

The manifest itself may be refreshed according to upstream cache policy, but page-data URLs remain pinned to the selected data release. A changed manifest or new data release must not silently invalidate an active session.

## 5. Session-aware priority queue

A reading/recitation session creates page demand, not a bulk download of the whole Surah.

Priority order:

| Priority | Asset request | Behaviour |
|---|---|---|
| P0 | Current page | Required immediately; show a clear loading state until ready |
| P1 | Next page in the active reading direction | Prefetch one page after the current page is ready |
| P2 | Previous page in the current session | Optional prefetch when network and device resources permit |
| P3 | Explicitly assigned pages in an upcoming session | Download only when the user/supervisor chooses “prepare for offline use” |
| None | Other pages in the Surah or Mushaf | No automatic download |

Implementation rules:
- Start with one active page download; allow a small bounded prefetch concurrency only after measuring real devices.
- If the user navigates elsewhere, raise the new current page to P0 and cancel or deprioritise obsolete prefetch work.
- Determine next/previous using logical Mushaf page sequence and session navigation state, not assumptions about the physical left/right swipe direction.
- Avoid prefetch on metered/mobile data when the user disables it. The current requested page should still be downloadable according to the app's network policy.
- Never block the main isolate during HTTP, disk writes, digest calculation or file decoding.
- Report download progress only for the current/explicit user-requested task; background prefetch should remain unobtrusive.

## 6. Session preparation and assigned recitation

TIBYAN may later know a planned page range from the supervisor or a recitation task.

Add an explicit session-preparation operation:

`preparePagesForSession(pageNumbers)`

It should:
- deduplicate and validate the requested page numbers;
- download only those pages;
- show total bytes/progress and per-page state;
- allow cancellation;
- mark those files as pinned for that scheduled session;
- confirm that the session is ready for offline use.

Opening a Surah must not call this operation for every page. It is used only when a user or supervisor explicitly asks to prepare a defined task.

## 7. Cache and storage policy

Cache keys must include all data identity dimensions:

`editionId / dataVersion / pageNumber / assetKind`

Do not key only by page number. A future edition or corrected data release must never reuse an incompatible page file.

Store each asset with:
- edition ID;
- data release;
- page and asset kind;
- file size;
- SHA-256;
- download/verification timestamp;
- last-access timestamp;
- pin references (active or scheduled sessions).

Eviction:
- Never evict a page in the active session.
- Never evict a page explicitly pinned for an upcoming offline assignment.
- Prefer least-recently-used eviction for unpinned pages when storage pressure occurs.
- Keep user drawings, notes, reviews and page attempts in their own persistence layer. Evicting a downloaded QVP file must never delete teacher annotations or recitation history.
- If an evicted page is needed again, fetch it using the same pinned release.

Offer storage information and a user-controlled “remove downloaded page data” action. Do not silently clear active or pinned session files.

## 8. Offline and error behaviour

- Cached page: always render without network access.
- Uncached page while online: download and render after verification.
- Uncached page while offline: show an actionable offline message; do not show a blank page or claim the page is ready.
- Corrupt local file: quarantine/remove the corrupt page asset and re-fetch when online.
- CDN unavailable: continue using verified cached pages.
- App restart during a download: discard incomplete temporary files and resume by downloading again unless robust range-resume support has been tested.
- Network loss during background prefetch: stop quietly; the current page remains usable.
- Network loss while the user requests an uncached page: preserve navigation state and retry when the user chooses retry or connectivity returns.

The first page of an assignment should be fetched before the user enters the actual recitation interaction when possible. Do not begin a timed/graded recitation attempt with a blank or unverified page.

## 9. Integration with current TIBYAN code

Current code observations on `feature/surah-focus-foundation`:
- `MushafScreen` uses `Image.asset('assets/images/mushaf/pageNNN.png')`.
- The reader's `PageView.builder` is scoped to `startPage..endPage` for the selected Surah.
- Current page state is persisted.
- Drawing, erasing, notes, undo/redo, score validation and page attempts are implemented in `MushafScreen`.
- Drawing points are normalized against the full drawing widget, not QVP page units.

Do not replace `Image.asset` with a direct CDN-backed widget. Introduce a repository and a renderer boundary:

- `MushafPageSource` / `MushafPageRepository` provides a verified loaded page.
- `MushafPageRenderer` draws a QVP page and exposes its content/view transform.
- `MushafPageOverlay` hosts TIBYAN drawing and focus layers.
- `MushafScreen` coordinates page state and tools, but does not own network/cache logic.

The migration must preserve:
- existing per-page annotation data;
- normalized stroke interpretation or a tested adapter to the QVP view transform;
- undo/redo, eraser, note editing and annotation saving;
- score validation and recitation attempt lifecycle;
- last visited page and session state.

Keep PNG rendering as a temporary fallback until QVP rendering, annotations and Surah Focus all pass visual/functional parity. Do not delete PNG assets as part of the initial spike.

## 10. Surah Focus from QVP page semantics

For selected Surah N on page P:

1. Load P's verified QVP file.
2. Resolve `page.targetWords('surah:N')`.
3. Obtain word bands/bounds through the engine's page-to-view transform.
4. Obtain the title from the QVP Surah-header geometry.
5. Verify the basmalah decoration for the requested Surah when it is present.
6. Keep the title, basmalah and all words of N clear; dim content outside that semantic region.
7. Keep focus as a visual overlay only. It must not change drawing hit-testing, erase behaviour, scores or persistence.

Explicit exceptions and regression cases include Al-Fatihah (1) and At-Tawbah (9), which do not use the normal opening basmalah. Do not synthesize a basmalah for either.

The QVP page records decorations (including banners and basmalah) separately from words; the focus implementation must include the correct decorations explicitly. Do not assume `targetWords('surah:N')` includes decorations.

## 11. Compatibility spike and acceptance gates

Use a separate developer harness before switching the production renderer.

Test pages:
- 001 — Al-Fatihah / opening page.
- 002 — Al-Baqarah banner and basmalah.
- 187 — At-Tawbah start / no basmalah.
- 515 — shared Surah boundary already covered by TIBYAN's metadata tests.
- 604 — three short Surahs on one page.
- At least one ordinary mid-Surah page without a Surah banner.

Verify:
- QVP load and rendering with the pinned package/data versions.
- Current page downloads once; revisit loads locally without network.
- Two requests for one page share a single in-flight download.
- Prefetch is limited to the adjacent page and is cancellable/reprioritised.
- Offline behaviour for cached and uncached pages.
- SHA-256 and size mismatch reject the file.
- No network calls on a cache hit.
- Surah, ayah, word and decoration identity.
- Correct focus coverage including title and basmalah.
- Portrait/landscape, viewport resize, zoom and pan.
- Gesture arbitration with drawing mode.
- Existing annotations align and persist.
- Undo/redo, eraser, review scoring and page lifecycle remain unchanged.
- `flutter analyze`, `flutter test`, and Android/iOS builds pass.

Performance measurements:
- cold network page download bytes and latency;
- warm-cache page open time;
- memory retained for loaded native page handles;
- cache size after a long session;
- number of prefetched pages actually used versus discarded.

## 12. Non-goals

- No full 604-page download at installation.
- No automatic download of every page in an opened Surah.
- No 108 MB Quran SVG Elements archive on the device.
- No all-page QVL letter-layer download.
- No network dependency for pages already cached and verified.
- No direct network logic inside `MushafScreen`.
- No destructive replacement of existing PNG rendering or annotation storage before parity gates pass.

## 13. Implementation status — first QVP preview

The following code has been added to `feature/quran-engine-foundation`:

- `qvp_flutter: 0.11.0` is pinned in `pubspec.yaml`.
- Direct dependencies for `http`, `path_provider` and `crypto` support network transfer, app-support file storage and SHA-256 verification.
- `QuranPageManifest` parses the pinned release manifest and validates asset names, sizes, digests and the trusted CDN host.
- `QuranPageRepository` downloads only the requested `NNN.qvp` file, validates size and SHA-256, writes through a temporary file and atomically renames it into a cache keyed by edition and release.
- The manifest itself is cached. It is read from disk first so verified page-cache hits work offline without waiting for a network timeout.
- Concurrent requests for the same page share one in-flight future.
- `QuranEnginePreviewScreen` is an isolated developer screen. It starts at page 001, allows direct navigation to any page (including 604), and prefetches only the next page.
- The normal login-first application remains the default. The preview is enabled only by `--dart-define=TIBYAN_QVP_PREVIEW=true` in a debug run.
- Android's main manifest now has the INTERNET permission so page downloads can work in release builds too.
- Unit tests cover manifest validation, one-time download/cache behaviour, offline reopening and rejection of an incorrect digest.

**Not yet verified:** the new page repository tests and the native QVP renderer/download flow have not been run by the user yet. The previous 19 passing tests predate the new repository tests.

### Next local validation

1. Run `flutter pub get` to resolve the newly added direct dependencies and refresh `pubspec.lock`.
2. Run `dart format lib/features/mushaf/data/quran_page_manifest.dart lib/features/mushaf/data/quran_page_repository.dart lib/features/mushaf/screens/quran_engine_preview_screen.dart test/quran_page_manifest_test.dart test/quran_page_repository_test.dart`.
3. Run `flutter analyze` and `flutter test`.
4. Launch the preview with `flutter run --dart-define=TIBYAN_QVP_PREVIEW=true`.
5. Confirm page 001 renders and the status bar shows the data release and downloaded byte count.
6. Navigate directly to page 604, then close and reopen the app offline to confirm that cached pages render without a network request.
7. Only after these pass, add pages 002, 187 and 515 to the visual comparison, then begin Surah Focus implementation.

Do not add word sidecars, letter layers, atlas or ornaments to the initial page request. Do not wire the preview into the production Mushaf reader yet.

---

## Decision record

**Approved:** Demand-based page downloads. The user experience must load only the pages in use or explicitly prepared for a recitation task. The engine is a dependency; Mushaf page files are independent cacheable data. The complete Mushaf download is optional and never automatic.
