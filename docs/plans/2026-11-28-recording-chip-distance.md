# Recording chip: distance back on the chip, tap still expands the panel

Implements: — (follow-up: "the bottom chip with the time, it should also
have the distance like before. but the chip should expand when tapped and
show also the other information")

## What

Partial revert of 88a79db's chip change: the HUD chip again shows the
elapsed time **and** the distance in one row (as before), plus the
expand chevron. Tapping the chip still toggles the expanded stats panel
with the remaining live numbers (avg speed, distance, elapsed, moving,
altitude) — that behavior is unchanged and stays. The red REC dot stays
on the record cluster's pause/resume key (not reverted).

## Steps

1. `lib/ui/recording_dashboard.dart` (`_dashboard`): re-add the
   `formatDistance(session.distanceMeters)` text (when > 0) between the
   elapsed time and the chevron; restore the `meters` local. Update the
   class/`_dashboard` doc comments (the chip carries elapsed + distance
   again; the dot stays on the key).
2. `test/map_page_test.dart`:
   - "the dashboard expands…": collapsed, the chip shows both `00:02`
     and `22 m` again; expanded, `22 m` findsNWidgets(2) (chip + panel
     row) and `00:02` findsNWidgets(3); the expand tap stays on the
     `recording-chip` key (the dot is gone from the chip).
   - "record action starts a session…": `11 m` findsOneWidget again
     (chip distance), the REC-dot assertions on the pause key stay.
3. `flutter analyze` clean, `flutter test` green, commit the plan file
   with the change, then hot-reload the running emulator app (`r` to the
   `flutter run` process) and screenshot to verify.
