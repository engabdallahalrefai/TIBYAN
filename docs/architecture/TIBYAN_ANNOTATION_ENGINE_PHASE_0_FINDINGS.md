# TIBYAN Annotation Engine — Phase 0 Findings

**Date:** 8 December 2026  
**Branch inspected:** `feature/quran-engine-foundation`  
**Specification:** `TIBYAN_ANNOTATION_ENGINE.md`  
**QVP source inspected:** `quran-ws/quran-engine`, tag `v0.11.0`  
**Scope:** static repository and API inspection only; no application code changed

---

## 1. Phase 0 outcome

The static inspection supports the proposed renderer-adapter architecture. QVP exposes enough semantic and layout-aware geometry to implement word-anchored annotations without persisting renderer coordinates.

Two important integration facts are now established:

1. `QvpPageView.onWordTap` already returns the tapped `QvpWordInfo` and its `QvpHit`; TIBYAN does not need to duplicate QVP's word-tap hit-testing path.
2. `QvpPage.hitAreasView()` returns rectangles in the current **layout viewport pixel** coordinate space. The separate `QvpViewController` transform then maps layout pixels into the page widget's local drawing coordinates.

The TIBYAN repository also already has a persistent, attempt-scoped drawing model and repository. It is part of recitation scoring/history and must not be reused as the generic store for bookmarks, study notes, or semantic Quran highlights.

**Phase 0 status:** repository and versioned QVP source inspection completed. Runtime geometry alignment is intentionally deferred to Phase 1. No Flutter build or tests were run because this phase made no application-code changes and the connected repository inspection cannot execute the user's local Windows project.

---

## 2. QVP 0.11.0 source findings

The upstream Flutter package manifest at tag `v0.11.0` declares package version `0.11.0`, Dart `>=3.6.0 <4.0.0`, and Flutter `>=3.22.0`. This matches the package version pinned by TIBYAN. The local source excerpts previously supplied for `page.dart` and `types.dart` match the relevant API signatures and documentation in that tag.

### 2.1 Word tap does not require a second hit test

In `packages/flutter/qvp_flutter/lib/src/page_view.dart`:

- `QvpWordTapCallback` is `void Function(QvpWordInfo word, QvpHit hit)`.
- `QvpPageView.onWordTap` receives the semantic word object and the hit result.
- The internal tap handler calls `_hitAt(d.localPosition)`, then invokes `onWordTap(page.words[h.word], h)` when a word is hit.
- `QvpPageView.onSelectionChanged` reports a list of page-local word indexes after QVP's built-in long-press selection.

**Implementation consequence:** use `onWordTap` as the primary tap-to-word integration. Translate the supplied `QvpWordInfo` into a TIBYAN-owned Quran reference immediately. Use `hitAreasView()` to render geometry, not to recreate a tap event that QVP already resolves.

If TIBYAN later needs a custom pointer-to-word route, use the verified coordinate mapper and then `hitTestView()`. Do not put a competing parent `GestureDetector` over QVP without an explicit gesture-arbitration design.

### 2.2 Coordinate spaces — now verified

QVP documents the controller transform as:

```text
view/widget-local px = offset + scale × layout-viewport px
```

The relevant package behaviour is:

| API / value | Coordinate space | Meaning |
|---|---|---|
| `hitAreas()` | Page units | Word hit areas in the page's page-unit frame |
| `hitAreasView()` | Layout viewport px | Word hit areas recomputed through the current layout, including reflow row partitioning |
| `hitTestView(x, y)` | Input is layout viewport px | Performs gap-aware word/decor hit testing through the current layout |
| `QvpViewController.toView(local)` | Widget-local → layout viewport px | Uses `page.viewToLayout(view, local.x, local.y)`; despite its name, it is the inverse camera mapping |
| `QvpViewController.view` | Layout → view transform | Holds scale and offsets used to draw page content |
| QVP painter | Layout/page geometry → widget-local | Applies the layout and placement, then applies controller offset and scale |

For a point or rectangle returned by `hitAreasView()`, the camera transform into the `QvpPageView` local coordinate space is therefore:

```text
widgetLocalX = controller.offsetX + controller.scale × layoutX
widgetLocalY = controller.offsetY + controller.scale × layoutY
```

For pointer input in `QvpPageView` local coordinates, use the inverse mapping:

```dart
final layoutPoint = controller.toView(widgetLocalPoint);
final hit = page.hitTestView(layoutPoint.dx, layoutPoint.dy);
```

This is the same route used internally by QVP's own `_hitAt` implementation.

**Critical rule:** do not apply the controller camera transform twice to `hitAreasView()`; do not treat its returned rectangles as already camera-scaled; and do not call `toView()` to transform an overlay rectangle from layout space to screen/widget space.

### 2.3 Layout and zoom lifecycle

The inspected `QvpPageView` implementation establishes:

- `LayoutBuilder` calls `_relayout(size)` when the viewport size changes, the layout configuration changes, or there is no current page layout.
- `_relayout` calls `page.layout(_spec(size))`, updates the view controller's viewport, and refreshes the internal layout state.
- `_fit` reads the current layout and places the page using `fitScale`, `fitX`, and `fitY`.
- In stepped/reflow zoom, a pinch may commit a new layout. The view then reads the new layout and calls `onZoomChanged`.
- `zoomToStep` and `setZoomMode` can also cause a new layout.
- Camera pan/zoom is a transform on top of the engine layout; it is not interchangeable with a reflow/layout change.

**Implementation consequence:** geometry cache invalidation must distinguish:
1. page-handle replacement;
2. layout/reflow revision;
3. camera transform changes;
4. overlay/widget size changes.

A camera-only change does not require asking the engine to recalculate semantic word regions; the overlay applies the updated controller transform. A reflow or relayout does require refreshing the layout-space word regions.

### 2.4 Word geometry

`QvpHitArea` contains:

- `word`: page-local word index;
- `line`: printed line index for printed page geometry, or row index for a reflowed `hitAreasView()` result;
- `x0/y0/x1/y1`: gap-aware hit rectangle;
- `inkX0/inkY0/inkX1/inkY1`: ink rectangle within the hit area.

Use hit bounds for interaction and ink bounds for tighter visual highlights. `line` is transient layout metadata and must never be persisted.

The adapter should map `area.word` to `page.words[area.word]`, then create a TIBYAN-owned `QuranWordRef(surah, ayah, word)`. Add validation that:
- the index is within `page.words`;
- the resolved `QvpWordInfo.index` equals the requested index;
- the resulting word key matches `surah:ayah:word`;
- all rectangle values are finite and dimensions are positive.

The mapping is a strong API-level expectation, but the Phase 1 diagnostic must validate it against loaded page data.

### 2.5 Resource ownership

The `QvpPageView` constructor documentation explicitly says that the view renders and lays out the `QvpPage`, but does not free it. The host owns the page handle's disposal. The existing TIBYAN preview follows this pattern by retaining the new page and disposing the previous page after the frame transition.

**Implementation consequence:** the future adapter must make page-handle ownership explicit. It must not keep geometry caches tied to a page after that page is disposed. Dispose the page only after the view has stopped using it.

### 2.6 Upstream source locations

The following are the version-pinned sources inspected:

- [QVP 0.11.0 package manifest](https://github.com/quran-ws/quran-engine/blob/v0.11.0/packages/flutter/qvp_flutter/pubspec.yaml)
- [QVP 0.11.0 page view / controller / tap handling / layout / painter](https://github.com/quran-ws/quran-engine/blob/v0.11.0/packages/flutter/qvp_flutter/lib/src/page_view.dart)
- [QVP 0.11.0 page hit areas / hit tests / word bounds / view anchor](https://github.com/quran-ws/quran-engine/blob/v0.11.0/packages/flutter/qvp_flutter/lib/src/page.dart)
- [QVP 0.11.0 public geometry types](https://github.com/quran-ws/quran-engine/blob/v0.11.0/packages/flutter/qvp_flutter/lib/src/types.dart)
- [QVP 0.11.0 changelog](https://github.com/quran-ws/quran-engine/blob/v0.11.0/packages/flutter/qvp_flutter/CHANGELOG.md)

---

## 3. TIBYAN repository findings

The following existing files were inspected on `feature/quran-engine-foundation`.

### 3.1 Existing annotation model

File: `lib/features/mushaf/models/page_annotation_model.dart`

The current `PageAnnotationModel` stores:

- annotation ID;
- `pageAttemptId`;
- annotation tool;
- recognized shape;
- normalized points;
- optional note;
- score deduction;
- display order;
- creation time.

`AnnotationPoint` validates each x/y coordinate to the inclusive range 0..1.

There is no Quran verse/word anchor in this model. The durable parent identity is a recitation page-attempt ID.

### 3.2 Existing database

File: `lib/core/database/app_database.dart`

- Database schema version is currently 2.
- `page_attempts` stores student, Surah, page, cycle, attempt number, status, score, and recitation type.
- `page_annotations` stores the drawing records and their JSON point list.
- `page_annotations.page_attempt_id` is a foreign key to `page_attempts.id` with `ON DELETE CASCADE`.
- An index exists on `page_annotations(page_attempt_id, display_order)`.

Deleting a recitation attempt therefore deletes its child annotations.

### 3.3 Existing repository semantics

File: `lib/features/mushaf/data/page_attempt_repository.dart`

- Saving an attempt occurs inside a SQLite transaction.
- The repository validates annotation ownership against the attempt ID.
- It calculates/validates the recitation score from annotation tools.
- On save, it deletes the existing annotation rows for that attempt and reinserts the supplied list.
- Finalized attempts are immutable; new drafts are created for subsequent attempts.

**Do not store general study highlights, bookmarks, or enduring Quran notes in this table.** Doing so would couple them to a recitation attempt, expose them to cascade deletion, and mix them with score deduction and snapshot replacement semantics.

### 3.4 Existing drawing implementation

File: `lib/features/mushaf/screens/mushaf_screen.dart`

The production screen currently owns most drawing orchestration:

- tool enum and stroke model are private to the screen;
- strokes are held in a per-page in-memory map during the active session;
- undo/redo are in-memory per-page snapshots, capped at 50 entries;
- drawing, erasing, shape recognition, note dialogs, score invalidation, and persistence are coordinated by the screen;
- persisted records are reconstructed back into private strokes;
- current page rendering uses PNG assets.

The drawing canvas uses a `LayoutBuilder` size for the drawing page. Pointer positions are normalized by that size. The image is painted with `BoxFit.contain` inside the same expanding stack, while the custom painter uses the full stack size.

This means the persisted coordinate frame is currently **the drawing widget's normalized bounds**, not a proven canonical Mushaf page frame. Depending on the widget/image aspect ratios, letterboxing may matter. Do not relabel existing points as canonical page coordinates and do not run an automatic coordinate migration as part of the QVP spike.

### 3.5 Production isolation

`MushafScreen` is the production reader and must remain untouched during Phases 0–6. The isolated `QuranEnginePreviewScreen` already owns its QVP engine/page/controller/repository lifecycle and is the correct place to validate the new adapter and overlay.

---

## 4. Architectural decisions after Phase 0

1. **Keep recitation attempt annotations separate.** Existing `PageAnnotationModel`, `page_annotations`, `PageAttemptRepository`, and `MushafScoringPolicy` remain responsible for the current recitation workflow.
2. **Add a distinct semantic study-annotation model and repository later.** It should have Quran references and independent lifecycle/ownership. Do not add it during Phase 1.
3. **Preserve legacy stroke coordinate semantics.** Existing normalized points are tied to the old drawing widget bounds. Do not reinterpret them as QVP page-space points.
4. **Keep spatial drawing disabled in reflow initially.** Semantic highlights can follow Quran identity through fresh `hitAreasView()` geometry; freehand marks cannot safely follow a reflow without a separate anchoring policy.
5. **Use QVP's word callback for taps.** Use hit-area geometry for rendering and only use custom hit testing if a later feature requires it.
6. **Use one transform authority.** Layout geometry is transformed into the page widget with the controller's forward transform. Pointer positions are transformed back using `controller.toView()`.
7. **Make page ownership explicit.** A `QvpPage` is disposed by the host, not by `QvpPageView`.

---

## 5. Phase 1 diagnostic plan

Phase 1 should add a developer-only diagnostic layer to `QuranEnginePreviewScreen` only.

### 5.1 Diagnostic display

- Draw hit rectangles in one debug style and ink rectangles in another.
- Draw or label a subset of `area.word` values.
- On word tap, display the `QvpWordInfo.wordKey`, `QvpHit.wordKey`, and page-local index.
- Provide a toggle to switch between hit bounds and ink bounds.
- Use `QvpViewController` notifications to keep the overlay in sync with camera changes.
- Refresh geometry when the page is relaid out or the zoom control commits reflow.
- Do not implement persistent annotations in this phase.

### 5.2 Diagnostic invariants

For every area on sampled pages:
- `area.word` is within `page.words`;
- `page.words[area.word].index == area.word`;
- the page word and hit-test word key agree;
- rectangles are finite and have positive width/height;
- ink bounds are consistent with the hit bounds;
- after camera pan/zoom, the overlay remains coincident with the same word;
- after reflow, the Quran reference stays the same while the visual row and rectangle may change.

### 5.3 Test pages

Use 001, 002, 187, 515, 604, and one ordinary mid-Surah page without a Surah banner.

### 5.4 Gesture safety

Do not wrap the QVP page with a competing drawing `GestureDetector` in this diagnostic. Begin with non-interactive geometry painting and QVP's own `onWordTap` callback. Any freehand or pointer-capture experiment needs a separately designed gesture ownership strategy.

---

## 6. Remaining questions / explicit blockers

These are runtime or local-environment questions, not reasons to redesign the domain model:

1. **Visual parity:** the diagnostic must prove the rectangle-to-ink alignment on the actual downloaded pages and actual target devices.
2. **Overlay attachment:** choose and test the least fragile way to place the overlay in the same local coordinate space as `QvpPageView`. It must react to controller notifications and page/layout invalidations without rebuilding the whole screen every frame.
3. **Reflow availability in the preview:** confirm the intended QVP zoom mode and a reproducible way to trigger a committed reflow on the preview device.
4. **Legacy image/canvas frame:** record the actual PNG page aspect ratio and the old drawing widget's displayed content rectangle before any future attempt to migrate existing strokes.
5. **Project test conventions:** Claude Code should inspect the actual test tree before adding tests; the paths guessed during remote inspection were not confirmed and must not be assumed.

No coordinate or annotation persistence implementation should proceed around these blockers.

---

## 7. Phase 0 gate

**Completed in this report:**
- inspected current annotation model, repository, page-attempt model, scoring policy, database schema/migrations, production drawing implementation, and isolated QVP preview;
- inspected version-pinned QVP 0.11.0 callback, controller, hit geometry, layout/reflow, painter, and ownership code;
- identified what must remain separate from the new semantic annotation system;
- defined the exact coordinate transform directions.

**Not done:**
- no application code changes;
- no DB migration;
- no local Windows build/test;
- no visual or device-level geometry validation.

**Next authorized phase:** Phase 1 — geometry validation spike, confined to `QuranEnginePreviewScreen`. Phase 1 must stop after reporting geometry alignment results and must not add persistence or touch `MushafScreen`.

**End of Phase 0 findings.**
