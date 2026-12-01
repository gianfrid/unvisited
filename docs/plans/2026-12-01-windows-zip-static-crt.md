# Windows zip: statically link the MSVC runtime

Implements: TODO.md #v0.1.0-windows-zip (reopened)

Follow-up to `2026-12-01-windows-release-zip.md` (b2595c9), found by its
own verification: the CI zip runs on stock Windows machines only if the
VC++ runtime is present, and it isn't self-contained. The evidence —
the shipped `unvisited.exe` imports `MSVCP140.dll`,
`VCRUNTIME140.dll` and `VCRUNTIME140_1.dll`, and none of them (nor any
`vcruntime` copy step) exist in the Flutter 3.50 tool, its app
template, or the bundle. The prebuilt engine DLL
(`flutter_windows.dll`) is statically linked — its import table shows
only system DLLs — so only the in-tree runner and plugin DLLs need the
fix. A stock machine (no VC++ redistributable, which Windows does not
ship) would fail to start the app.

## Fix

1. **`windows/CMakeLists.txt`** — right after the existing
   `cmake_policy(VERSION 3.14...3.25)` (CMP0091 is NEW under that
   range, so the variable is honored), before `add_subdirectory`, set:

   ```cmake
   # Statically link the MSVC runtime in every in-tree target (runner
   # and plugins): the engine DLL ships statically linked already, and
   # the toolchain no longer bundles the VC++ redist DLLs — the
   # distributed zip must run on a stock Windows machine.
   set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
   ```

   Release and Profile get `/MT` (static release CRT), Debug gets
   `/MTd` — matching the file's existing Profile-equals-Release flag
   convention. Mixing is safe: every in-tree target switches together,
   and the prebuilt engine is already static.
2. **`tool/build_windows_zip.ps1`** — the header comment still says
   the bundle carries "the MSVC runtime DLLs the build copies in":
   update it to the new reality (static CRT, no runtime DLLs in the
   bundle, stock machines supported).
3. **TODO.md** — remove the reopened `v0.1.0-windows-zip` entry in
   this commit.

## Verify

- `flutter analyze` clean, `flutter test` green (app code untouched —
  the repo gate).
- The push's rolling run rebuilds the zip; download it and re-check the
  import tables: `unvisited.exe` and every `*_plugin.dll` must list
  only system DLLs (`flutter_windows.dll` and `api-ms-win-*` included,
  no `MSVCP*`/`VCRUNTIME*`). The entry-list print already rides in the
  job log from the first slice.
- Expect the zip to grow a little (the static CRT rides in each
  in-tree binary) — a few hundred KB total, acceptable for
  self-containment.

One commit: `Windows zip: statically link the MSVC runtime — stock
machines can run it`.

Out of scope: vendoring the redist DLLs instead (ships MS binaries,
needs runner-layout lookups, and buys nothing over static linkage), any
installer, and the other v0.1.0 units.
