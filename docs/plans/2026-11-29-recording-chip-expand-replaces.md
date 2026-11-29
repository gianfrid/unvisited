# Recording chip: expanded panel replaces the small chip

Implements: — (follow-up: "while recording the distance and timer chip
could be expanded to show more data, when expanded the small version
should disappear")

## What

Today a tap on the HUD chip toggles the stats panel *below* the chip, so
the small time+distance row stays visible while expanded. The requested
behavior: expanding swaps the chip for the panel — the small version
disappears while the expanded one shows (and tapping the panel collapses
back to the chip). The panel already carries the Distance and Elapsed
rows, so no data is lost in the expanded state.

## Steps

1. `lib/ui/recording_dashboard.dart` (`_dashboard`): when `_panelOpen`,
   render only `StatsPanel` (with an `onTap` that collapses); otherwise
   render the chip `Card` as today. Extract the toggle body (setState +
   `_recenterOnFix`) into a `_togglePanel()` method used by both sides.
   Update the class-level and `_dashboard` doc comments: the chip expands
   *into* the panel, the small row is gone while expanded.
2. `lib/ui/stats_panel.dart`: add a required `void Function() onTap`;
   move the `stats-panel` key onto an `InkWell` wrapping the card's
   content (same `Card > InkWell` pattern as the chip) and put an
   `expand_less` chevron at the right end of the grid row, so the
   expanded panel is visibly the tap target to collapse.
3. `test/map_page_test.dart`, "the dashboard expands into the stats
   panel with live numbers": after the expand tap, `recording-chip`
   findsNothing and `stats-panel` findsOneWidget; `22 m` findsOneWidget
   (panel only) and `00:02` findsNWidgets(2) (Elapsed + Moving rows);
   then tap `stats-panel` and assert the chip is back and the panel
   gone. The collapsed-state assertions (and every other chip test)
   stay as they are.
4. `flutter analyze` clean, `flutter test` green, commit the plan file
   with the change.
