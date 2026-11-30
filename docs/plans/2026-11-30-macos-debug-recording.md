# macOS: offer the "Debug recording" switch on all desktop (Linux + macOS)

Implements: TODO.md #macos-debug-recording

## What

The Settings "Debug recording" switch (simulated position source for
development) is currently gated to Linux only: the sheet row
(`if (Platform.isLinux)`) and `MapPage._debugRecording`. On macOS the real
source is CoreLocation via geolocator (WiFi-level accuracy, often worse
than the session's 50 m acceptance filter indoors) — exactly the situation
the simulated source exists for on Linux machines without the geoclue
service. So the row becomes a desktop row (Linux + macOS).

## Steps

1. `lib/ui/settings_sheet.dart`: the row's gate becomes
   `if (Platform.isLinux || Platform.isMacOS)`; the comment drops
   "Linux-only" and names both desktop system sources (GeoClue2 on Linux,
   CoreLocation on macOS).
2. `lib/ui/map_page.dart`: `_debugRecording` becomes
   `(Platform.isLinux || Platform.isMacOS) && widget.model.debugRecording`;
   comment updated the same way.
3. `lib/ui/map_controls.dart`: the `RecordCluster` doc comments that say
   "desktop Linux" / "instead of GeoClue" become desktop-generic
   (behavior unchanged — the injected factory path is the same).
4. `lib/l10n/app_strings.dart`: `debugRecordingSubtitle` no longer names
   GeoClue (it is wrong on macOS) — en: "Record from a simulated position
   instead of the system location; for development only", it: "Registra da
   una posizione simulata invece della posizione di sistema; solo per
   sviluppo". The title already says "(desktop)". The coverage test pins
   both languages, so both subclasses are updated in the same change.
5. No behavior change on Android or Linux hosts: the gates only widen to
   include macOS. `flutter analyze` clean, `flutter test` green; commit the
   plan + change and remove the `macos-debug-recording` entry from TODO.md
   in the same commit.

## Verification

- `flutter analyze` clean; `flutter test` green (offline default run).
  On the Linux host the row still renders (gate still true), so the widget
  tests keep covering it; the macOS branch itself is inspection-only for
  now (see the plan for #macos-dart-glue: no macOS host here).
