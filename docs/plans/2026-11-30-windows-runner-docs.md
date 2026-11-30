# Windows: runner verification + project docs (batched slice)

Implements: TODO.md #windows-runner and #windows-docs

## What

Two small slices batched into one change (same flow as macOS, owner-approved
2026-11-30):

1. **Runner verification** — the `windows/` runner is already customized
   from the template work: `BINARY_NAME "unvisited"`, window title
   `unvisited` (`main.cpp`), `OriginalFilename "unvisited.exe"` and the
   app icon (`app_icon.ico`, generated from `assets/icon/icon.svg` by
   `tool/make_icons.dart`) wired in `Runner.rc`, dpi-aware manifest.
   Verified by inspection: nothing needs changing. Note recorded in docs:
   the default `flutter build windows` output is *unpackaged*, where the
   Windows Location API needs no manifest capability; MSIX packaging
   (which would need `<DeviceCapability name="location"/>` in a
   Package.appxmanifest) stays out of scope until someone asks for a
   store package.
2. **Docs** — bring SPEC/ARCHITECTURE/README/AGENTS.md up to date with the
   Windows target:
   - SPEC.md: scope item 6 gains Windows (Record/Locate via
     geolocator_windows' Windows Location API, while-in-use; no foreground
     service exists there — the app is foreground while the Record action
     runs); the "Debug recording" switch is desktop-wide (Linux, macOS,
     Windows); recording invariants and acceptance criteria mention
     Windows; manual verification gains a Windows pass (`flutter run -d
     windows`, storage under `%APPDATA%\unvisited`, location gated by the
     Windows privacy setting).
   - ARCHITECTURE.md: overview lists the Windows target; the platform
     table gains a Windows column (storage `%APPDATA%\unvisited`, cache
     `%LOCALAPPDATA%\unvisited`, file_picker via windows_file_picker,
     recording via geolocator_windows / `GeolocatorPositionSource`, debug
     switch); the recording section gains a Windows bullet (same seam as
     macOS — plain `LocationSettings`, permission gate is geolocator's
     requestPermission backed by the Windows privacy setting, screen latch
     no-op like on Linux/macOS); host channel noted as absent on all
     desktop; the icons section already lists Windows.
   - README.md: prerequisites add Windows (Visual Studio with the C++
     workload); a Windows quick-test paragraph (`flutter run -d windows`,
     storage under `%APPDATA%\unvisited`); the recording paragraph gains
     the Windows behavior next to Linux/macOS.
   - AGENTS.md: commands gain `flutter run -d windows`; the gotcha list
     gains the Windows note (storage under APPDATA/LOCALAPPDATA, location
     via geolocator_windows, debug switch on all desktop).

## Steps

1. Inspect `windows/` once more end to end (CMakeLists, runner, manifest,
   generated plugin registrant) and record the "nothing to change" finding
   in the commit message; no runner file edits expected.
2. Edit the four docs as above, keeping each file's voice and minimal
   diffs.
3. Gate: `flutter analyze` clean, `flutter test` green (docs-only change,
   but it is the slice's gate). Commit the plan + doc changes and remove
   both TODO entries in the same commit.

## Verification

- analyze + tests green locally; docs are prose. The Windows build itself
  cannot be verified on this Linux host — that lands with the `windows-ci`
  job (windows-latest runner) in the next slice.
