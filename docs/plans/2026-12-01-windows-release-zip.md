# Windows release zip: portable x64 build on the rolling channel

Implements: TODO.md #v0.1.0-windows-zip

The Tests workflow only compile-checks `flutter build windows --debug`;
nothing produces a distributable Windows build. This slice adds the
missing packaging: a portable, unpackaged x64 zip (MSIX stays out of
scope by decision), built in CI on every rolling publish and attached
to the moving `rolling` release as `unvisited-rolling-windows-x64.zip` —
the same envelope role the AppImage plays on Linux. The rolling channel
gives it continuous validation on every push to `slop`, so the later
`v0.1.0-release-workflow` unit re-runs proven steps with the fixed
0.1.0 stamp instead of inventing them. The zip lands on the rolling
release *now*; assembling the tagged v0.1.0 release (DMG alongside) is
that unit's work, not this one's.

## Packaging shape

- Contents: the whole `build/windows/x64/runner/Release/` folder
  (`unvisited.exe`, `flutter_windows.dll`, `data/`, the MSVC runtime
  DLLs Flutter copies in) — it is the app verbatim; nothing is added,
  nothing stripped.
- Layout: a top-level `unvisited/` folder inside the zip, so the
  archive survives "extract here" and the DMG/AppImage analogy holds
  (one named container). Explorer's "Extract All" nests it once under
  its own zip-named folder — accepted tradeoff.
- Name: `unvisited-rolling-windows-x64.zip`, mirroring
  `unvisited-rolling-arm64.apk` / `unvisited-rolling-x86_64.AppImage`
  (x64 is the Windows build's own arch spelling).
- Stamps: `--build-name 1.0.0-rolling --build-number <run number>`,
  passed for consistency with the APK/AppImage channels. (The .exe's
  file-properties version comes from `Runner.rc`; Flutter does not
  rewrite it — this slice does not touch that.)
- No installer, no signing, no admin rights: unzip anywhere, run
  `unvisited\unvisited.exe`, delete the folder to remove. Unpackaged
  by design — the Windows runner already carries no manifest location
  capability.

## Steps

1. **`tool/build_windows_zip.ps1`** (new, mirroring
   `tool/build_appimage.sh`'s contract): params `-BuildName`
   (default `1.0.0-rolling`) / `-BuildNumber` (default `1`);
   `flutter pub get`, `flutter build windows --release --build-name …
   --build-number …`; stage `Release\*` into a scratch `unvisited\`
   folder; `Compress-Archive` it to
   `unvisited-rolling-windows-x64.zip` at the repo root; print the
   zip's size and full entry list — the log then shows whether the
   MSVC runtime DLLs (`msvcp140.dll`, `vcruntime140.dll`) made it in;
   if a future toolchain drops them, follow up before v0.1.0 (stock
   user machines must run the zip). Strict mode; any error stops it.
2. **`.github/workflows/rolling.yml`** —
   - New `windows` job: `windows-latest` (same image choice as the
     Tests job), checkout → flutter-action → run
     `tool/build_windows_zip.ps1 -BuildNumber ${{ github.run_number }}`
     (pwsh) → attach with
     `gh release upload rolling unvisited-rolling-windows-x64.zip
     --clobber` (`GH_TOKEN: ${{ github.token }}`; the workflow already
     holds `contents: write`). `gh` is preinstalled on hosted runners.
   - The `build` job is untouched: it stays the sole writer of the
     release's name/body (the `Commit:` anchor mechanism) and keeps
     publishing APK + AppImage with no `needs:` on `windows`, so
     Obtanium updates stay as fast as today; the zip attaches a few
     minutes later to the same release. The job assumes the rolling
     release exists — true since its first publish (2026-11-17).
   - Update the file's header comment: the asset list gains the zip,
     and one line notes the windows job attaches its asset itself,
     independently of the build job's publish step.
3. **`README.md`** — the "Quick test on desktop Linux" paragraph's
   rolling-assets sentence gains the Windows zip;
   "Quick test on Windows" gains the end-user line: download the
   rolling zip, extract, run `unvisited\unvisited.exe` — portable, no
   install, delete the folder to remove.
4. **Verify** — `flutter analyze` clean and `flutter test` green (repo
   gate; app code is untouched). The workflow change is validated by
   its own push: the rolling run builds the zip on `windows-latest`
   and attaches it — confirm the asset appears on the rolling release
   and the log's entry list shows the runtime DLLs. No headless
   launch-smoke exists for a GUI app; the Tests windows job already
   runs the app's test suite on the same runner image.
5. **TODO.md** — remove the `v0.1.0-windows-zip` entry in this
   commit (completed work, per the backlog rule).

One commit at the end of step 5:
`Windows release zip: portable x64 build on the rolling channel`.

Out of scope: the tagged v0.1.0 release assembly
(`v0.1.0-release-workflow`), DMG signing stance
(`v0.1.0-dmg-stance`), an installer/MSIX, and any in-app version
display change.
