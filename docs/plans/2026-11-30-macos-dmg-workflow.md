# macOS DMG: manual-only workflow (workflow_dispatch) building a release DMG

Implements: —

## What

A new workflow `.github/workflows/macos-dmg.yml` that builds a macOS
release DMG on demand — `on: workflow_dispatch:` only, no push/PR
trigger. On `macos-latest` it runs the standard setup
(checkout@v7, subosito/flutter-action@v2 stable, `flutter pub get`),
builds `flutter build macos --release` (build name parsed from
`pubspec.yaml`'s `version:`, build number = `github.run_number`, like
the rolling APK), stages the `.app` plus an `/Applications` symlink and
packs them with `hdiutil create -format UDZO` into
`unvisited-macos-<version>.dmg`, and uploads the DMG as a workflow
artifact (`actions/upload-artifact@v7`, 14-day retention). It publishes
nothing — the moving `rolling` release stays the APK/AppImage channel.

Signing note: the project signs ad-hoc (`CODE_SIGN_IDENTITY = "-"`), so
the DMG is not Developer-ID signed or notarized — Gatekeeper will warn
on other Macs. Proper distribution signing would need certificate
secrets and is deliberately out of scope here.

## Steps

1. Add `.github/workflows/macos-dmg.yml`:
   - `name: macOS DMG (manual)`, `on: workflow_dispatch:` only,
     `permissions: contents: read`, `concurrency: group macos-dmg,
     cancel-in-progress: true`.
   - Job `dmg` on `macos-latest`: checkout, flutter-action, pub get,
     parse `VERSION` from pubspec.yaml,
     `flutter build macos --release --build-name "$VERSION" --build-number "${{ github.run_number }}"`,
     stage `build/macos/Build/Products/Release/UnVisited.app` + symlink
     to `/Applications` in a temp dir, `hdiutil create -volname
     UnVisited -srcfolder <stage> -ov -format UDZO
     unvisited-macos-$VERSION.dmg`, then upload-artifact@v7 with
     `name: unvisited-macos-$VERSION-dmg`.
   - Header comment documents the manual trigger, the artifact, and the
     ad-hoc-signing caveat.
2. README: one line under the "Build an APK" block — a macOS DMG is
   built on demand via the "macOS DMG (manual)" workflow dispatch and
   lands as a run artifact.
3. Verify: YAML parses and the job/steps list as intended; `flutter
   analyze` + `flutter test` locally (no app-code change). Commit the
   plan + workflow + README line. The workflow's first real run happens
   on manual dispatch from the Actions tab.
