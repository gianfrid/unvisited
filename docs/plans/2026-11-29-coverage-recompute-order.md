# Sequence the viewport-coverage recomputes so only the newest input's answer lands

Implements: TODO.md #coverage-recompute-order-1

## Problem

`_recomputeViewportCoverage` (`lib/ui/app_model.dart`) captures
`mergedCorridors()` before its two awaits, and its only supersede guard
compares `_viewportCorners` and `showUnvisitedRoads` — neither moves on a
catalog change (import, visibility toggle, delete, rematch). A catalog change
funnels through `_catalogDataChanged`, which invalidates the coverage memo and
starts a fresh pass, but the pass that was already in flight cannot see that:
its guards still hold, so its stale-corridors report/overlay can land on top.

There is a second, subtler defect in the same path: `ViewportCoverage.coverage`
and `unvisitedIn` (`lib/road/road_coverage.dart`) write their memo fields
(`_computedAtVersion = _corridorVersion`, `_lastReport`,
`_computedOverlayAtVersion`, `_lastOverlay`) unconditionally at the end of the
walk. A pass that *entered* before an `invalidate()` but resumes after it
stores its stale answer under the *new* corridor version, and any later pass
that memo-hits then serves the poison — wrong until the next invalidate/settle.

## Fix

1. `lib/ui/app_model.dart` — sequence the passes. A monotonically increasing
   `_coveragePassSeq` is bumped synchronously at the top of every
   `_recomputeViewportCoverage()` call (and in `setRoadFile`, which swaps or
   clears the coverage object without calling recompute). Each pass captures
   its number and, after each of its two awaits, returns early unless it is
   still the newest pass (`pass != _coveragePassSeq`), keeping the existing
   corners/setting guards. Only the newest input's answer can land.
2. `lib/road/road_coverage.dart` — make the memo epoch-aware. Both passes
   capture `_corridorVersion` at entry and write their memo fields only when
   the version is unchanged at store time, so a pass superseded mid-walk by
   `invalidate()` never poisons the memo for the fresh pass. (The memo-hit
   conditions already compare against the current version.)

## Tests (written first; the first and third fail today)

`test/road_coverage_test.dart`:

1. Chip pass: `final f = coverage.coverage(block, corridorsA);
   coverage.invalidate(); await f;` then
   `coverage.coverage(block, corridorsB)` must answer with corridorsB's
   `matchedMeters` (today: the first pass stores its stale report under the
   new version and the second call memo-hits it).
2. Overlay pass: same shape with `unvisitedIn` — the second list must reflect
   corridorsB (a way covered only in B drops out of the overlay).

`test/app_model_test.dart` (viewport road coverage group):

3. Region swap mid-flight: settle a cold viewport (a pass is in flight),
   then synchronously `setRoadFile(null)`, let the pass finish —
   `viewportReport` must stay null and `viewportOverlay` empty (today the
   in-flight pass lands after the clear because its guards cannot see the
   swap).
4. Contract: a catalog change (import) landing while a recompute is in
   flight leaves the settled viewport answering the fresh corridors
   (matchedMeters grew, overlay ids match the fresh computation).

## Steps

1. The tests above (1 and 3 failing).
2. `road_coverage.dart`: entry version capture + guarded memo stores in
   `coverage` and `unvisitedIn`; doc comment on the epoch rule.
3. `app_model.dart`: `_coveragePassSeq`, the bump in `_recomputeViewportCoverage`
   and `setRoadFile`, the supersede check after each await.
4. `ARCHITECTURE.md` (§ Road matching): one sentence — recomputes are
   sequenced so only the newest input's answer lands, and a superseded pass
   never writes the memo.
5. `flutter analyze` clean, `flutter test` passes; commit (plan file in the
   same commit; the TODO.md entry rides in the completing commit).

## Out of scope

- Any change to matching, persistence, the glow styling, or the memo's
  freshness rules (covered-rectangle for the overlay, exact corners for the
  chip) — unchanged.
- The startup zoom floor and the 6x6/3x3 tile floors — by design.
