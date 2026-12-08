# TIBYAN Annotation Engine — Phase 1 Spike Implementation

**Date:** 8 December 2026  
**Branch:** feature/quran-engine-foundation  
**Phase:** 1 — Geometry validation spike  
**Status:** Diagnostic implementation committed; local Flutter/device validation pending

---

## 1. Scope implemented

The QVP geometry diagnostic is implemented in the developer-only preview flow. It does not add persistent annotations and does not touch the production Mushaf reader.

### Changed application files

1. **lib/features/mushaf/screens/quran_engine_preview_screen.dart**
   - Adds a geometry overlay above QvpPageView.
   - Reads page.hitAreasView() after the page view has completed layout.
   - Validates area-to-word mapping through QvpGeometryReport.
   - Draws the hit rectangle and ink rectangle in separate visual styles.
   - Listens to QvpViewController through CustomPainter(repaint: controller), so camera pan/zoom repaints the overlay without requiring a separate gesture detector.
   - Applies the same forward camera transform as the page painter: translate by offsetX/offsetY, then scale by controller.scale.
   - Refreshes layout-space geometry after page replacement, viewport-size changes, and onZoomChanged.
   - Uses the native QvpPageView.onWordTap callback to display the tapped surah:ayah:word key and verify it against the accompanying QvpHit.
   - Uses onSelectionChanged to display the Quran keys for QVP's long-press word selection.
   - Adds controls to toggle hit bounds, ink bounds, word-index labels, and the complete overlay.
   - Adds a Reflow-step control and a printed-page reset control.
   - Uses a fresh GlobalKey per page so a page turn creates a fresh QVP zoom state, preserving the preview's printed-layout-on-page-load behaviour.

2. **lib/features/mushaf/diagnostics/qvp_geometry_report.dart**
   - Adds an ephemeral, non-persisted report validating hit-area indexes and rectangles.
   - Checks invalid/out-of-range word indexes, index/list-position mismatches, non-finite or zero-sized hit rectangles, invalid ink rectangles, and duplicate word indexes.
   - Treats ink bounds outside hit bounds as a warning, not a mapping error: QVP defines hit rectangles from the line band and word-gap partition, while ink rectangles come from glyph bounds.
   - Produces validated mappings from QVP word indexes to Quran word keys.
   - Does not expose any QVP structure to a persistence model.

3. **test/qvp_geometry_report_test.dart**
   - Adds unit tests for valid semantic mapping and each geometry/index validation rule.

No changes were made to:
- MushafScreen;
- the existing recitation annotation model or page-attempt repository;
- the SQLite schema;
- PNG assets or production navigation;
- pubspec.yaml or dependency versions.

---

## 2. Diagnostic behaviour

### Overlay

- Blue outline: QVP gap-aware hit area.
- Orange translucent region/outline: QVP ink bounds.
- Optional labels: page-local QVP word indexes. Labels are thinned on dense pages to avoid obscuring the Mushaf.

The painter works from layout viewport coordinates and applies the controller camera transform. It does not call toView() on the area rectangles. Pointer hits remain owned by QVP's own QvpPageView recognizer; the diagnostic overlay is wrapped in IgnorePointer.

### Identity checks

For each hit area:
- area.word must be within page.words;
- page.words[area.word].index must equal area.word;
- hit bounds must be finite and have positive dimensions;
- ink bounds are checked independently and are drawn only when finite and positive;
- ink bounds may extend beyond hit bounds because QVP derives them independently from the line band and the glyph bounding box; this is counted as a warning, not a rejected word mapping;
- the index must not be repeated.

On a tap, the screen also compares QvpWordInfo.wordKey with QvpHit.wordKey.

The on-screen status line reports:
- total hit areas;
- validated mappings;
- structural geometry/index errors and visual-geometry warnings separately;
- active QVP zoom step;
- last tapped Quran key and whether the callback identities match;
- the current long-press selection keys.

### Reflow and camera synchronisation

- Camera pan/zoom: the painter listens directly to QvpViewController; cached layout rectangles are transformed on repaint.
- Reflow/layout change: onZoomChanged schedules a fresh hitAreasView() read after the frame.
- Viewport resize: the surrounding LayoutBuilder detects a changed viewport and schedules a fresh geometry read after QVP's relayout.
- Page switch: geometry, tap diagnostics, and selection diagnostics are cleared; the fresh page's areas are read after its view layout.
- Old page handles are still disposed only after the new page has been attached and the frame has advanced.

---

## 3. Local validation — required before Phase 1 can be accepted

The repository connector did not report any GitHub Actions workflow runs or commit status checks for the spike commits. The remote source update therefore does not prove that the Dart code compiles or that the native renderer aligns visually.

Run these commands from the local TIBYAN PowerShell terminal:

~~~powershell
dart format lib/features/mushaf/diagnostics/qvp_geometry_report.dart lib/features/mushaf/screens/quran_engine_preview_screen.dart test/qvp_geometry_report_test.dart

flutter test test/qvp_geometry_report_test.dart
flutter analyze
flutter test
~~~

Then launch the developer preview:

~~~powershell
flutter run --dart-define=TIBYAN_QVP_PREVIEW=true
~~~

Do not run a production-reader migration or add persistence as part of this validation.

---

## 4. Manual visual test matrix

Use the following pages, plus one ordinary mid-Surah page without a Surah banner:

| Page | Reason |
|---:|---|
| 001 | Opening page / Al-Fatihah |
| 002 | Surah banner and basmalah |
| 187 | At-Tawbah opening context |
| 515 | Shared Surah boundary |
| 604 | Multiple short Surahs on one page |

For each page:

1. Confirm that the diagnostic reports a non-zero number of areas.
2. Confirm that invalid indexes, index mismatches, invalid hit rectangles, and duplicates are zero. Review invalid-ink and ink-outside-hit counters as visual warnings; they must not suppress an otherwise valid word/hit-area mapping.
3. Enable word-index labels and verify that rectangles surround the intended words.
4. Tap several words in different lines and verify the displayed Quran key.
5. Long-press and drag across several words; verify the selection count and Quran keys.
6. Pan the page and confirm both hit and ink bounds remain attached to their words.
7. Pinch-zoom in magnify/stepped mode and confirm the overlay remains aligned.
8. Use Reflow + through the available steps. Confirm the rows change and that the hit/ink rectangles are refreshed for the new rows.
9. Return to the printed-page layout and confirm printed geometry is restored.
10. Resize the app window or rotate the device and confirm the overlay is recomputed and aligned.

### Expected result

- The QVP hit-area count and validated mapping count should be equal.
- All structural geometry/index error counters should remain zero. Visual ink-bound warnings may be non-zero and are reported separately.
- The tap callback key should agree with the corresponding QvpHit.wordKey.
- The overlay should be visually coincident with the same Quran word after camera movement and after every completed reflow.
- The long-press selection should continue to be handled by QVP, without gesture interception by the diagnostic layer.

If any count is non-zero or a rectangle visibly drifts, capture the page number, current zoom step, status line, and screenshot. Do not continue to Phase 2 until the failure is understood.

---

## 5. Known limitations

- This report records a diagnostic implementation, not a successful device validation.
- Geometry validation tests are authored but were not executed in the remote repository environment.
- Native QVP rendering, word-rectangle alignment, real pan/zoom, viewport resizing, and reflow still require local device/window verification.
- The test only validates the adapter's pure index/rectangle rules; it does not load a native QVP page.
- The current page preview has no persistent annotation storage or freehand annotation tools. This is intentional.
- Page-spatial drawing remains out of scope, especially while reflow is active.

---

## 6. Phase 1 acceptance gate

Phase 1 is **not yet accepted**.

Accept it only after:
- dart format completes;
- the new geometry report test passes;
- flutter analyze passes;
- the full flutter test suite passes;
- visual checks pass on the representative pages;
- tap and long-press identity checks pass;
- pan, zoom, reflow, return-to-printed-layout, and viewport-resize checks pass.

**Next phase after approval:** Phase 2 — renderer-neutral contracts. Do not implement persistence or semantic overlay features until Phase 1 is accepted.

**End of Phase 1 spike implementation report.**
