# TIBYAN — Annotation Engine Architecture and Implementation Specification

**Status:** Approved architecture direction; implementation not started  
**Date:** 8 December 2026  
**Target branch:** `feature/quran-engine-foundation`  
**Current renderer spike:** `QuranEnginePreviewScreen`  
**QVP package:** `qvp_flutter 0.11.0`  
**Quran edition:** Hafs / KFGQPC Madani Mushaf  
**Related architecture:** `docs/architecture/QURAN_ENGINE_FOUNDATION.md`

---

## 1. Purpose

This document defines the architecture and staged implementation plan for TIBYAN's annotation, selection, highlighting, note, bookmark, and freehand-drawing capabilities over the Quran page renderer.

The immediate goal is **not** to replace the production Mushaf reader or to implement every annotation tool at once. The immediate goal is to establish a renderer-independent annotation model and prove that the current QVP renderer can provide reliable word geometry under the layouts TIBYAN intends to support.

The implementation must preserve TIBYAN's ability to replace QVP in the future without migrating or losing user annotations.

### 1.1 Required outcomes

1. Resolve a Quran word or verse to its current rendered geometry.
2. Keep semantic annotations attached to Quran identity when the viewport, zoom, page layout, or renderer changes.
3. Support printed-page layout and QVP reflow without confusing their coordinate systems.
4. Support page-attached freehand annotations where a stable page coordinate frame exists.
5. Keep persistence independent from QVP classes, native handles, page indexes, and screen pixels.
6. Keep the existing production Mushaf reader untouched until explicit parity and migration gates pass.
7. Make QVP a replaceable implementation behind an adapter boundary.

### 1.2 Non-goals for the first implementation

- Replacing `MushafScreen` or its current rendering path.
- Migrating or deleting existing PNG assets.
- Migrating existing annotations or changing their current storage schema.
- Implementing Tajweed classification, recitation scoring changes, or Quran text search.
- Persisting QVP-native structures or QVP-specific geometry.
- Supporting page-coordinate freehand drawing in reflow mode before a valid mapping strategy is proven.
- Adding a new database dependency before the existing persistence stack has been inspected.

---

## 2. Current verified QVP capabilities

The following findings were inspected in the installed `qvp_flutter 0.11.0` package source. Treat these as the current integration contract, not as a guarantee that future QVP versions retain identical APIs.

### 2.1 Semantic page data

A loaded `QvpPage` exposes:

- `page.words`
- `page.ayahs`
- `page.lines`
- `page.decorations`
- `page.findWord(surah, ayah, word)`
- `page.wordKey(index)`
- `page.targetWords(target)`
- `page.surahHeaders()` and `page.surahHeadersView()`

A `QvpWordInfo` contains a page-local index and Quran identity fields including `surah`, `ayah`, and `word`. The word component is one-based within the ayah. It also exposes `wordKey` in the form `surah:ayah:word` and `ayahKey` in the form `surah:ayah`.

**Persistence rule:** use the Quran identity fields, not the page-local word index, as the durable semantic reference.

### 2.2 Word hit areas

The package defines:

```dart
final class QvpHitArea {
  final int word, line;
  final double x0, y0, x1, y1;
  final double inkX0, inkY0, inkX1, inkY1;
}
```

The package documentation states:

- `word` is the word index.
- `line` is the printed-line index for `hitAreas()`.
- For `hitAreasView()` on a reflowed page, `line` carries the row index instead.
- `x0/y0/x1/y1` describe the gap-aware hit box.
- `inkX0/inkY0/inkX1/inkY1` describe the ink box inside that hit box.
- `hitAreas()` returns page-unit geometry.
- `hitAreasView()` computes the partition through the current layout in viewport pixels. It is not merely a transformed copy of `hitAreas()`: the engine recalculates the areas because words have different neighbours after reflow.

This gives the adapter two different geometries for each rendered word:

| Geometry | Intended use |
|---|---|
| Hit bounds | Touch, selection, cursor targeting, and forgiving pointer interaction |
| Ink bounds | Tighter word highlighting and ink-aware visual effects |

The `line` value is ephemeral presentation metadata. Never persist it or use it as a Quran identity.

### 2.3 Hit testing

`QvpPage.hitTestView(viewX, viewY)` returns a nullable `QvpHit`. The page enriches the result with:

- `word` index
- `path`, `decoration`, and `line` indexes
- `distance` and `isExact`
- `wordKey` and `ayahKey`, when a word was hit

The API documentation says `distance` is in page units and `isExact` indicates whether the pointer was inside an outline rather than only inside a bounding box.

Use this for resolving a pointer interaction to a Quran word when its coordinate contract has been verified. Do not infer that its input coordinate is identical to Flutter widget-local coordinates.

### 2.4 View anchoring

`QvpPage.viewAnchor(...)` accepts a word index, normalized anchor coordinates, a target position, and viewport dimensions, and returns a `QvpView`. It is an engine facility for retaining a word anchor while adjusting the view. It is not a persistence format and must not be used as a substitute for the annotation coordinate mapper.

### 2.5 Important coordinate distinction — must remain explicit

The available API signatures establish that `hitAreasView()` returns geometry in the current page layout's viewport coordinate space. However, it takes no `QvpView` or `QvpViewController` argument. Therefore the adapter must **not assume** that these rectangles already include the controller's current pan/zoom transform or Flutter ancestor transforms.

The renderer integration must verify and explicitly model these layers:

1. **Page geometry:** page/word coordinates supplied by QVP.
2. **Layout transform:** the current printed or reflowed page layout.
3. **View/camera transform:** QVP view scale and offsets controlled by `QvpViewController`.
4. **Flutter widget transform:** padding, alignment, widget-local positioning, and any ancestor transforms.

There must be one authoritative mapping path between these spaces. Do not independently approximate the transform in the annotation painter, hit testing, and gesture layer.

The same caution applies to `hitTestView()`: inspect how `QvpPageView` calls it and verify the required input coordinate space before wiring application gestures to it.

---

## 3. Architectural principles

### 3.1 Semantic identity is the primary anchor

A word-level annotation is attached to a Quran reference:

```text
QuranWordRef = (surah, ayah, word)
QuranVerseRef = (surah, ayah)
```

A page-local QVP word index is only a short-lived lookup key for the currently loaded page. It is not durable identity.

This allows a semantic annotation to be resolved again after:
- page reload;
- app restart;
- cache eviction;
- renderer replacement;
- a new QVP page handle;
- viewport resize;
- printed/reflow layout changes.

### 3.2 Persistence must not depend on the renderer

The persistence/domain layer must not import:
- `qvp_flutter`;
- `QvpPage`, `QvpWordInfo`, `QvpHitArea`, `QvpHit`, `QvpView`, or `QvpPlacement`;
- native handles or FFI types;
- Flutter `Offset`, `Rect`, `Canvas`, or widget state;
- screen pixels, current zoom, scroll offsets, or rendered line indexes.

Renderer-specific data is translated into application-owned value objects at the adapter boundary.

### 3.3 Rendering geometry is ephemeral

Resolved rectangles and current word positions are rebuilt from the active renderer whenever its geometry changes. They must not be treated as canonical stored annotation data.

### 3.4 Separate semantic and spatial annotations

There are two different classes of annotation:

**Semantic annotations** are anchored to Quran identity: verse, word, or Quran range. Examples: word/verse highlights, bookmarks, verse notes, and semantic selection.

**Spatial annotations** are anchored to a specific printed page coordinate frame. Examples: freehand strokes, circles, arrows, and margin marks.

Do not force one anchor model to represent both classes.

### 3.5 Do not silently move spatial ink during reflow

A freehand mark drawn at a physical location on a printed Mushaf page has no guaranteed equivalent position after the text is reflowed into different rows.

For the first release:
- semantic annotations must work in printed and reflow layouts;
- page-spatial drawings are supported only when the renderer exposes the canonical fixed-page coordinate frame;
- page-spatial drawing tools must be disabled or clearly unavailable while reflow is active;
- existing spatial marks must not be projected approximately onto reflowed content;
- the UI may offer the relevant semantic notes separately while in reflow mode.

A future reflow-aware drawing feature would require a separate product decision and a tested semantic/line anchoring model.

---

## 4. Target architecture

Keep the system separated into the following logical layers. They may initially live in fewer physical Dart files; do not create excessive abstractions without a concrete caller.

```text
Presentation
  Annotation toolbar / selection UI
  Annotation overlay painter
  Gesture coordination
          |
          v
Application
  Annotation commands and queries
  Selection state
  Geometry invalidation / synchronization
          |
          +--------------------------+
          |                          |
          v                          v
Domain                      Renderer Adapter Contract
  Annotation models           Rendered word geometry
  Quran references            Hit testing
  Anchor types                Page coordinate mapping
  Validation rules            Renderer lifecycle/events
          |                          |
          v                          v
Persistence                  QVP Renderer Adapter
  Repository                  QvpPage / QvpPageView
  Local serialization         QvpHitArea / QvpHit
  Schema versioning            QvpViewController
```

### 4.1 Domain layer

Owns:
- stable Quran reference types;
- annotation records and anchor variants;
- annotation validation;
- serialization-compatible values;
- domain-level annotation operations.

It must remain independent from QVP and Flutter UI types.

### 4.2 Application layer

Owns:
- creating, updating, deleting, and querying annotations;
- resolving a semantic annotation against the active page;
- coordinating active selection and tool mode;
- handling geometry invalidation events;
- deciding which annotations are currently renderable.

It must not own native QVP handles.

### 4.3 Renderer adapter contract

Exposes renderer-neutral information needed by the annotation system:

- current page identity;
- semantic word identity for a renderer word index;
- current visible word regions;
- pointer-to-word resolution;
- current layout mode;
- page coordinate frame and page-point mapping when supported;
- geometry/lifecycle notifications.

The contract should expose application-owned immutable models, not QVP classes.

### 4.4 QVP adapter

The QVP implementation is the only annotation integration layer allowed to import `qvp_flutter`.

It is responsible for:
- reading page semantic data;
- calling `hitAreasView()` and translating its results;
- mapping each QVP word index to `page.words[index]` and a stable Quran reference;
- using QVP hit-testing only after its coordinate input has been verified;
- mapping between layout, camera, and overlay coordinate spaces;
- invalidating geometry after page/layout changes;
- observing page and native-handle lifetime correctly.

### 4.5 Overlay renderer

Draws application-owned resolved annotations above the Mushaf. It must share the same authoritative transform as the page renderer, or use a tested mapper that produces exactly equivalent screen geometry.

The overlay must not modify the underlying QVP page or its native drawing data.

---

## 5. Domain model specification

The following are conceptual contracts. Claude Code must inspect the project's existing naming conventions and persistence patterns before creating concrete Dart types. Do not duplicate existing Quran reference or annotation models.

### 5.1 Stable Quran references

Minimum semantic value types:

```dart
class QuranVerseRef {
  final int surah;
  final int ayah;
}

class QuranWordRef {
  final int surah;
  final int ayah;
  final int word;
}
```

Validation:
- Surah is within the supported Quran range.
- Ayah is valid for the specified Surah.
- Word is positive and valid when resolved against Quran word data.
- A Quran word reference must never contain a QVP page-local index.

A semantic range should have explicit start/end references and a documented inclusive/exclusive rule. Prefer inclusive Quran word endpoints for user-visible selection ranges, and normalize ordering before persistence.

### 5.2 Annotation anchor variants

Use a typed anchor variant rather than a loose collection of nullable fields.

**Semantic anchor**
- verse reference, word reference, or normalized Quran range;
- independent of Mushaf page number and renderer geometry.

**Page-spatial anchor**
- Mushaf edition identifier;
- printed page number;
- coordinate-frame identifier/version;
- normalized points in the canonical page frame.

Do not store page-layout row, screen position, zoom, pan, or QVP path indexes.

### 5.3 Annotation record

At minimum, a persisted annotation needs:
- stable annotation ID;
- schema version;
- annotation kind;
- anchor variant;
- creation and update timestamps;
- display/style attributes;
- optional user text;
- optional grouping or source metadata when required by existing product features.

Recommended initial kinds:
- highlight;
- bookmark;
- note;
- freehand stroke.

Do not create separate storage models for each highlight color. Color and style are attributes of the annotation.

### 5.4 Spatial stroke format

Persist spatial points as normalized coordinates in the canonical fixed-page frame, not Flutter pixels or QVP layout pixels.

Conceptually:

```text
SpatialStroke
  pageNumber
  editionId
  coordinateFrameVersion
  points: [{x: 0..1, y: 0..1}, ...]
  brushStyle
```

Brush thickness must also be expressed relative to the canonical frame (or in another explicitly documented page-relative unit), not as the current on-screen pixel width.

The adapter must provide a validated canonical page frame and bidirectional mapping before spatial persistence is implemented. Do not infer that `QvpWordInfo.x0..y1` alone describes the full physical page frame.

### 5.5 Persistence and migration

- Inspect the current persistence implementation before selecting tables or files.
- Reuse the existing database/storage abstraction where appropriate.
- Add a schema version and explicit serialization for anchor variants.
- Keep annotation data separate from the QVP page cache.
- Evicting a downloaded QVP page must never delete user annotations.
- A page-data release upgrade must not silently rewrite semantic anchors.
- Spatial annotations must retain their coordinate-frame version. If the frame changes incompatibly, mark them as requiring migration/review rather than silently shifting them.

---

## 6. Renderer-neutral geometry contracts

The renderer adapter should translate QVP geometry into immutable application-owned records.

A conceptual word region:

```text
RenderedWordRegion
  QuranWordRef reference
  Rect hitBounds
  Rect inkBounds
  int? visualRow
```

The actual implementation may use Flutter geometry types inside the presentation/adapter boundary, but those types must not leak into the domain or serialized data.

### 6.1 Geometry invariants

For every resolved word region:
- the semantic reference is valid;
- hit and ink rectangles are finite;
- rectangles have positive width and height;
- the ink rectangle lies within or is consistent with its hit rectangle according to QVP output;
- the visual row is ephemeral and may change after reflow;
- the Quran reference remains stable across layout changes.

### 6.2 Word-index mapping

The QVP API describes `QvpHitArea.word` as a word index. The adapter must verify against actual loaded pages that:

```dart
final wordInfo = page.words[hitArea.word];
```

resolves the intended word.

Do not rely only on index naming. Add assertions/tests that compare the resulting reference to the hit-test word key or another QVP semantic identity where available.

Out-of-range word indexes must be rejected and surfaced to diagnostics; never silently map them to another word.

### 6.3 Hit area versus ink geometry

Use hit bounds for:
- touch and pointer hit regions;
- selecting words;
- forgiving gaps between glyphs/words;
- interactive selection handles.

Use ink bounds for:
- tight word highlighting;
- ink-aware decoration;
- visual debugging of alignment.

For a multi-word or verse highlight, create one or more render segments from the current word regions. Group by current visual row only for drawing efficiency. Do not persist the generated segment rectangles or row IDs.

### 6.4 Coordinate mapping

Implement one coordinate-mapping component with clearly named conversion methods. Names must state source and destination spaces; avoid generic methods such as `transformPoint`.

Required spaces:
- QVP page units;
- QVP layout viewport pixels;
- QVP camera/view coordinates;
- overlay-local coordinates;
- Flutter global coordinates only if required by gesture routing.

The component must define:
- layout-to-overlay mapping;
- overlay-to-layout mapping;
- pointer-to-QVP-hit-test mapping;
- canonical-page-to-overlay mapping for fixed-page spatial ink.

Use the actual QVP page view/controller state and Flutter layout constraints. Do not duplicate constants from QVP's private painter or assume a fit scale from a screenshot.

### 6.5 Geometry invalidation

Recompute or refresh resolved geometry after:
- a new page handle is loaded;
- the page handle is disposed/replaced;
- the viewport size changes;
- layout configuration changes;
- printed/reflow mode changes;
- QVP relayout occurs;
- camera scale/offset changes when the overlay does not share the camera transform;
- any renderer event that changes page geometry.

Avoid rebuilding geometry for unrelated annotation-style changes when the page geometry is unchanged.

---

## 7. Printed layout and reflow behaviour

### 7.1 Printed-page layout

In printed-page mode:
- word identity comes from the page's semantic word records;
- word hit/ink regions come from the current layout geometry;
- semantic highlights are rebuilt from Quran references;
- spatial strokes map through the canonical printed-page frame;
- overlay, page, and hit-test transforms must remain synchronized during pan and zoom.

### 7.2 Reflow layout

In reflow mode:
- use `hitAreasView()` because its documentation explicitly says that the engine recomputes word regions for reflowed rows;
- treat `QvpHitArea.line` as a temporary row index, not a printed line number;
- rebuild row grouping and geometry after every reflow/layout change;
- retain semantic word references, never the row index or previous rectangle;
- do not reuse printed-layout rectangles;
- preserve semantic selections and highlights by resolving their Quran references against the newly laid-out regions;
- disable page-spatial drawing until a tested mapping contract exists.

### 7.3 Layout transitions

When the reader changes between printed and reflow layouts:
1. retain semantic annotation records unchanged;
2. invalidate all previously resolved word rectangles;
3. wait until the renderer reports a completed/current layout;
4. request fresh geometry;
5. rebuild visual segments;
6. restore selected semantic references if they remain visible;
7. never carry over visual row IDs or screen rectangles.

### 7.4 Zoom and pan

Distinguish QVP layout reflow/zoom from camera pan/zoom. QVP may change layout when zooming into reflow, while the view controller may also apply a camera transform. These are separate effects.

The adapter must inspect the actual `QvpPageView` implementation to determine:
- what coordinate space `hitAreasView()` returns;
- what coordinate space `hitTestView()` expects;
- how `QvpViewController.scale/offsetX/offsetY` affect painting;
- whether QVP callbacks already return a word index/key in a suitable form;
- how the page view handles relayout and view anchoring.

Only after this inspection may the adapter define the final transform composition.

---

## 8. Interaction and gesture coordination

Annotation gestures must not break the existing page gestures or future reader tools.

Define explicit interaction modes, such as:
- read/navigation;
- semantic selection;
- highlight;
- freehand drawing;
- eraser;
- note placement.

Only one primary interaction mode should own pointer input at a time unless a deliberately designed gesture is shared.

### 8.1 Word selection

Preferred flow:
1. receive the page-view word callback if its signature and coordinate semantics satisfy the required behaviour;
2. otherwise map the pointer through the tested coordinate mapper;
3. resolve it using the QVP hit-test API;
4. translate the QVP word result to a stable Quran reference;
5. update application selection state;
6. create/update annotation records only when the active tool requests it.

Do not persist the QVP hit object.

### 8.2 Selection ranges

Selection state is represented as Quran references, not a list of current screen rectangles.

A selection may span:
- multiple words in one ayah;
- multiple ayahs on a page;
- a Surah boundary;
- multiple pages.

When navigating to another page, resolve the visible portion of the same semantic range on that page. Do not assume one page-local word index sequence is global.

### 8.3 Freehand drawing and erasing

- Accept drawing input only when the active renderer reports a supported fixed-page coordinate frame.
- Convert each pointer sample to normalized page coordinates immediately through the single mapper.
- Store the normalized points, not event-local pixels.
- Render stored points back through the same canonical-page mapping.
- Keep eraser hit testing in the same coordinate frame as strokes.
- Do not convert stroke width by multiplying by the current camera zoom at persistence time.
- Keep undo/redo commands at the application layer; they operate on annotation changes, not QVP native drawing state.

### 8.4 Lifecycle

When the user changes page during a stroke:
- finish or cancel the stroke deterministically;
- never append points to the next page's annotation;
- save only a valid stroke with sufficient points;
- dispose page-specific geometry caches when the page handle is replaced.

---

## 9. Implementation plan and gates

Implement the following phases in order. Claude Code must stop at the end of each phase, report changed files and test results, and must not proceed to the next phase without explicit approval.

### Phase 0 — Repository and compatibility inspection

**Goal:** understand current project patterns before introducing new architecture.

Tasks:
1. Inspect the current branch and working tree.
2. Read the current preview screen, page repository, Quran models, existing annotations/drawing models, persistence repositories, and relevant tests.
3. Identify any existing Quran reference type or annotation abstraction to reuse.
4. Inspect the exact `QvpPageView` implementation and the QVP package source for hit-area, hit-test, controller, layout, and callback coordinate semantics.
5. Do not edit production Mushaf files.
6. Produce a short findings note listing confirmed APIs, unresolved questions, and proposed files.

**Gate:** no code changes. The coordinate-space table must be documented with source evidence from the installed package.

### Phase 1 — Geometry validation spike (preview screen only)

**Goal:** prove the mapping from QVP word identity to visible overlay geometry.

Tasks:
1. Work only in `QuranEnginePreviewScreen` or a dedicated developer-only child/component used by that screen.
2. Add a temporary diagnostic overlay that can show hit bounds and ink bounds for words.
3. Verify `QvpHitArea.word` against `page.words[index]` and `wordKey`.
4. Add a diagnostic tap/selection mode that displays the resolved `surah:ayah:word`.
5. Verify pointer mapping against `hitTestView()` or the page view's native word callback.
6. Verify alignment after pan, camera zoom, viewport resize, and any available reflow transition.
7. Add automated tests for the pure mapping logic where possible; document any native integration check that must remain manual.
8. Remove temporary visual diagnostics only after a stable adapter test exists, or keep them behind a developer-only flag.

Recommended sample pages:
- page 001;
- page 002;
- page 187 (At-Tawbah opening context);
- page 515;
- page 604;
- at least one ordinary page without a Surah banner.

**Gate:** word identity and visual alignment are demonstrated in printed mode. Reflow may be marked unsupported only if the current preview cannot yet enable it, but the limitation must be explicit. No production reader changes.

### Phase 2 — Renderer-neutral contracts

**Goal:** introduce application-owned types and the minimal adapter boundary.

Tasks:
1. Add or reuse stable Quran reference value types.
2. Define renderer-neutral word-region and page-coordinate value objects.
3. Define a minimal adapter contract for current page identity, word geometry, hit testing, layout mode, and coordinate conversion.
4. Implement the first QVP adapter against the Phase 1 evidence.
5. Keep QVP imports confined to the adapter package/folder.
6. Add unit tests for semantic index-to-reference conversion and invalid indexes.

**Gate:** domain and application code compile without importing QVP. Adapter tests pass. No persistence changes yet.

### Phase 3 — Semantic annotation domain and persistence

**Goal:** implement durable semantic annotations.

Tasks:
1. Inspect and reuse the current persistence stack.
2. Define schema-versioned annotation records and typed semantic anchors.
3. Implement create/read/update/delete repository methods.
4. Add migration-safe serialization tests.
5. Implement verse/word highlight, bookmark, and note records.
6. Ensure page-cache eviction cannot affect annotation records.

**Gate:** annotations survive app restart and page-cache deletion; serialized data contains no QVP types or view geometry.

### Phase 4 — Semantic overlay rendering

**Goal:** display semantic annotations over current page geometry.

Tasks:
1. Resolve persisted semantic anchors against the active page's current word regions.
2. Generate current render segments for word/verse ranges.
3. Paint highlights and bookmark/note indicators in the overlay.
4. Rebuild resolved geometry after page/layout/viewport changes.
5. Verify printed and reflow modes independently.
6. Verify multi-ayah and cross-page range behaviour.

**Gate:** semantic highlights remain attached to the same Quran references after zoom, pan, resize, page reload, and supported reflow changes.

### Phase 5 — Fixed-page spatial annotations

**Goal:** add freehand strokes and spatial marks without screen-coordinate persistence.

Tasks:
1. Finalize and test the canonical printed-page coordinate frame.
2. Implement normalized page-point conversion.
3. Add stroke creation, rendering, erasing, undo, and redo at the application layer.
4. Version coordinate frames and define incompatible-frame behaviour.
5. Disable spatial drawing in reflow mode with clear UI feedback.

**Gate:** strokes remain aligned after reopen, resize, pan, and zoom in printed-page mode. No spatial stroke is silently shifted in reflow mode.

### Phase 6 — Preview integration and regression validation

**Goal:** validate the end-to-end annotation experience without replacing production rendering.

Tasks:
1. Integrate semantic and spatial tools into the developer preview.
2. Add page navigation and lifecycle tests.
3. Test page-handle disposal while overlays are active.
4. Test rapid page changes and stale asynchronous geometry results.
5. Run formatting, analysis, unit tests, and relevant integration tests.
6. Document known limitations and measured performance.

**Gate:** all preview acceptance tests pass. Production migration remains a separate decision.

### Phase 7 — Production migration proposal (not authorized by this document)

Only after Phases 0–6 pass may a separate proposal address:
- production renderer integration;
- migration of existing drawing/annotation data;
- parity with current reader tools;
- fallback and rollback strategy;
- deletion or retention of PNG assets.

No production migration is authorized as part of the current task.

---

## 10. Acceptance test matrix

| Area | Test | Expected result |
|---|---|---|
| Word identity | Map every sampled hit-area word index to page word data | Correct Quran identity; invalid indexes rejected |
| Hit geometry | Compare hit and ink rectangles | Finite, positive, and visually aligned |
| Printed layout | Select words at line edges and gaps | Correct word is resolved consistently |
| Reflow layout | Recalculate after rows change | Same Quran identities, new regions and row indexes |
| Semantic highlight | Reload page and resolve same word range | Highlight remains on the same Quran words |
| Pan/zoom | Move and scale the page | Overlay remains coincident with rendered content |
| Resize | Change available viewport dimensions | Geometry is recomputed and remains aligned |
| Page navigation | Rapidly switch pages during geometry work | Stale results are discarded; no cross-page annotation |
| Page lifecycle | Dispose old QVP page handle | No stale handle access or leaked page geometry |
| Spatial drawing | Save/reopen a fixed-page stroke | Stroke returns to the same page-relative location |
| Reflow safety | Activate reflow with spatial ink present | Ink is not incorrectly projected onto reflowed text |
| Persistence | Delete/re-download QVP page cache | User annotations remain intact |
| Schema | Read/write current and migrated records | Versioned serialization remains valid |
| Regression | Existing production reader tests | No behaviour changes from preview work |

### 10.1 Automated test expectations

Prefer pure unit tests for:
- Quran reference validation;
- semantic range normalization;
- word-index-to-reference mapping;
- geometry validity checks;
- annotation serialization/deserialization;
- normalized page-point conversions;
- annotation range-to-render-segment grouping.

Use Flutter widget or integration tests for:
- overlay/page alignment;
- pointer interaction;
- camera transform synchronization;
- page transitions and disposal;
- reflow behaviour where the platform test environment supports QVP native code.

Manual visual checks must be explicitly listed; do not claim automated coverage where the native renderer is not exercised.

---

## 11. Performance and lifecycle requirements

- Do not call `hitAreasView()` on every animation frame if the layout geometry has not changed.
- Cache resolved word regions per live page handle and layout revision, not as durable annotation data.
- Invalidate caches on page replacement, relayout, reflow, or any event proven to change word geometry.
- Do not retain a `QvpPage` or native handle from a disposed page.
- Avoid a full-page overlay rebuild for every pointer sample; keep active-stroke rendering incremental.
- Keep persistence writes off the UI-critical path where the existing repository supports it.
- Debounce or batch annotation writes only if that does not risk losing an in-progress user action.
- Measure page region count, overlay paint cost, and retained memory on representative low-end devices before production adoption.

---

## 12. Engineering constraints for Claude Code

Claude Code must follow these constraints throughout the work:

1. **Do not modify `MushafScreen`, the production reader, or production navigation in Phases 0–6.**
2. Do not replace PNG rendering, remove assets, or migrate existing drawing data.
3. Do not modify `pubspec.yaml` or add dependencies unless a concrete requirement is identified and explained before the change.
4. Do not invent QVP methods, callback signatures, coordinate semantics, or layout behaviour. Inspect the installed package source and cite the exact source locations in the implementation report.
5. Keep QVP imports inside the QVP adapter and the existing preview integration.
6. Do not store QVP objects, QVP indexes, screen pixels, layout row indexes, or camera transforms in annotation persistence.
7. Do not mix page-spatial and semantic anchoring.
8. Do not enable spatial drawing in reflow mode without a separately tested coordinate strategy and approval.
9. Preserve the current branch and unrelated working-tree changes. Never reset, clean, rebase, force-push, or discard user changes.
10. Do not make broad refactors outside the phase's scope.
11. After each phase, run relevant tests and report exact commands, results, changed files, and unresolved issues.
12. Stop at each phase gate and wait for explicit approval before continuing.

### Required Claude Code report format

At the end of every phase, report:

- **Phase completed**
- **Files inspected**
- **Files changed**
- **QVP APIs verified** (include source file and line ranges)
- **Tests run** (exact commands and pass/fail counts)
- **Manual checks required**
- **Known limitations**
- **Next phase proposal**

If a required coordinate contract cannot be proven, stop and report the blocker instead of coding around it.

---

## 13. First task to execute

Start with **Phase 0 only**.

Inspect the repository and the installed `qvp_flutter 0.11.0` source. Pay particular attention to:

- `QvpPage.hitAreasView()`;
- `QvpPage.hitTestView()`;
- `QvpPage.viewToLayout()`;
- `QvpViewController` and `QvpView`;
- `QvpPageView` painter coordinate transforms;
- `QvpPageView` gesture and word callback implementations;
- page relayout and reflow lifecycle;
- existing TIBYAN annotation and persistence abstractions.

Produce the Phase 0 findings report. **Do not change application code in this first task.**

---

## 14. Decision log

| Decision | Rationale |
|---|---|
| Quran references are durable annotation identity | Stable across page handles, layouts, and renderer implementations |
| QVP is behind an adapter | Prevents vendor-specific types from leaking into domain/persistence |
| Word geometry is recomputed at render time | Rectangles and rows change with layout and reflow |
| Hit bounds and ink bounds remain distinct | Interaction tolerance and visual precision are different requirements |
| Page-spatial strokes use a canonical fixed-page frame | Screen pixels and reflow positions are not durable page coordinates |
| Spatial drawing is unavailable in reflow for the first release | Prevents marks from drifting to unrelated text |
| Preview-only implementation precedes production migration | Protects current reader behaviour and existing annotations |
| Each phase has an approval gate | Prevents unreviewed scope expansion |

**End of specification.**
