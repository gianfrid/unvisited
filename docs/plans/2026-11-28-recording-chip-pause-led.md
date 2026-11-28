# Recording screen: de-duplicated HUD chip, REC dot on the pause key

Implements: — (follow-up: "in the recording screen the recording bubble
with the red dot and the elapsed time are replicating information when
expanded (there is both the elapsed time and the distance). also I think
that the red dot should be in the pause button like when in the cassette
look")

## What

Two de-duplication changes to the recording screen:

1. The HUD chip (`lib/ui/recording_dashboard.dart`) keeps only the
   elapsed time and the expand chevron. The distance readout leaves the
   chip — it stays only in the expanded stats panel, where "Distance" is
   already a labeled row — and the red pulse dot leaves the chip too
   (change 2).
2. The REC dot moves onto the record cluster's own key, in the standard
   style as well. The cassette style already paints the LED on the
   latched deck key (`HeaderAction.led` → `CassetteKey`); the flat style
   currently ignores `led`, so while recording only the chip showed red.
   The flat `HeaderAction` now renders the same LED dot on the button —
   blinking while recording, steady while paused, exactly like the
   cassette key — so the Pause/Resume button carries the recording
   indicator in both styles.

## Steps

1. `lib/ui/cassette_key.dart`: promote the private `_RecLight` to a
   public `RecLed` widget that owns its blink `AnimationController`
   (starts when the mode becomes `blink`, stops/resets otherwise, keyed
   `rec-led` for tests); `CassetteKey` swaps its private light and its
   controller plumbing for `RecLed`. No visual change in the cassette
   style.
2. `lib/ui/map_actions.dart` (`HeaderAction`): the flat branch wraps the
   icon/caption column in a `Stack` and, when `led != CassetteLed.off`,
   positions a `RecLed` at the icon's top-right, colored `scheme.error`
   (the same tone the cassette LED uses, already contrast-pinned). The
   cassette branch is untouched; `latched`/`rec` stay cassette-only.
   Update the doc comment that says the flat style ignores the deck
   state.
3. `lib/ui/recording_dashboard.dart` (`_dashboard`): the chip row drops
   the `fiber_manual_record` icon and the `formatDistance` text —
   elapsed + chevron only. Drop the now-unused `meters` local; keep the
   `format.dart` import (still used for the elapsed). Update the class
   doc comment ("per-fix duration and distance in one row" → duration
   only; the dot lives on the record cluster's key).
4. `lib/ui/map_controls.dart`: doc-comment touch-up only — the record
   slot's LED now shows in both styles, not just the cassette deck.
5. Tests (`test/map_page_test.dart`):
   - "the dashboard expands into the stats panel with live numbers":
     collapsed, the chip shows the elapsed time but no distance
     (`find.text('22 m')` findsNothing before the tap, findsOneWidget —
     the panel's row — after it); the expand tap targets the chip by key
     (`recording-chip`), not by the removed dot icon; `00:02` still
     findsNWidgets(3) (chip + Elapsed + Moving).
   - the record-mode test that asserted the chip's pulse dot and the
     '11 m' readout: during a session `fiber_manual_record` is gone from
     the chip (it exists only on the idle record action) and the chip
     carries no distance; assert instead that the Pause `HeaderAction`
     carries a `RecLed` in blink mode, flipping to steady on pause.
   - Cassette tests stay as they are (they already pin the key's LED);
     no existing test pumpAndSettles during a recording, so the new
     blink in the flat style hangs nothing.
6. `flutter analyze` clean, `flutter test` green, commit the plan file
   together with the change.
