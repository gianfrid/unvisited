<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS distribution signing (parked — not now)

- `macos-dmg-signing` — the manual "macOS DMG" workflow builds ad-hoc
  signed, non-notarized DMGs, so Gatekeeper warns on other Macs. Proper
  distribution needs a Developer ID certificate + notarization (repo
  secrets + a signing/notary step in the workflow). Parked until signed
  macOS distribution is actually wanted; reopen then.
## Windows compatibility

The app targets Android and desktop Linux/macOS; extend it to run on
Windows (`flutter run -d windows`): geolocator's Windows implementation
(position stream + permission handlers, pinned transitively) covers
Locate and Record through the existing GeolocatorPositionSource branch,
storage moves under %APPDATA%/%LOCALAPPDATA%, and CI gains a windows job.
The windows/ runner is already customized (binary/window name, icon from
the SVG); MSIX packaging stays out of scope. Photos stay Android-only.

- `windows-dart-glue` — Windows storage/cache roots in `main.dart`
  (%APPDATA% / %LOCALAPPDATA%), the Debug recording switch on all desktop
  (Linux + macOS + Windows)
- `windows-runner` — verify the windows/ runner needs no further config
  (binary name, window title, icon and manifest already set)
- `windows-docs` — SPEC/ARCHITECTURE/README/AGENTS updated for the Windows
  target (recording via geolocator_windows, storage paths, run instructions)
- `windows-ci` — a `windows` job in the Tests workflow (windows-latest:
  analyze + test + `flutter build windows --debug`)
