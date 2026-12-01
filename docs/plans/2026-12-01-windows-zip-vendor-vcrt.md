# Windows zip: vendor the VC++ redist DLLs (app-local deployment)

Implements: TODO.md #v0.1.0-windows-zip (reopened)

Supersedes `2026-12-01-windows-zip-static-crt.md` (865f7ae): its
verification proved the static linkage had no effect — the rebuilt
`unvisited.exe` was byte-identical (78,336 B) and still imported
MSVCP140/VCRUNTIME140. Root causes, not fixable without fighting the
toolchain:

- CMP0091 is only NEW **after** `project()` (the template runs
  `project()` before `cmake_policy(VERSION 3.14...3.25)`), so the VS
  platform defaults bake `/MD` during compiler detection; the
  property-derived `/MT` loses the flag-order battle.
- Every third-party plugin's own `cmake_minimum_required` reverts
  CMP0091 to OLD in its own directory, and plugin sources live in
  pub-cache symlinks — not editable. Dynamically linked plugin DLLs
  in the bundle are therefore a given.

Conclusion: the zip must carry the redist DLLs — exactly what the
pre-3.50 Flutter tool used to do for us. Microsoft's sanctioned route
for that is app-local deployment: ship the imported DLLs next to the
executable. No system install, no admin rights, still the same
unzip-and-run story.

## Fix

1. **`windows/CMakeLists.txt`** — revert the ineffective
   `CMAKE_MSVC_RUNTIME_LIBRARY` block (865f7ae): it does nothing and
   would mislead the next reader into thinking the bundle is
   statically linked.
2. **`tool/build_windows_zip.ps1`** — after staging `Release\*`,
   locate the runner's VS Redist (`C:\Program Files\Microsoft Visual
   Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT\`, plus the
   `Program Files (x86)` layout as fallback) and copy
   `msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll` into the
   staged `unvisited\` folder — the three the shipped binaries import
   (verified via their import tables). Throw if the folder or any of
   the three DLLs is missing: a stock machine must never get a zip
   the script quietly believes in. The existing entry-list print then
   shows them in the CI log.
3. **TODO.md** — remove the reopened `v0.1.0-windows-zip` entry in
   this commit.

## Verify

- `flutter analyze` clean, `flutter test` green (repo gate).
- The push's rolling run rebuilds; download the zip and check every
  PE binary: its import table ⊆ shipped files + Windows system DLLs
  (no import the zip doesn't satisfy). The three vendored DLLs must
  appear in the job log's entry list.

One commit: `Windows zip: vendor the VC++ redist DLLs (app-local)`.

Out of scope: static CRT via toolchain surgery (unwinnable for
plugins), an installer, MSIX, and the other v0.1.0 units.
