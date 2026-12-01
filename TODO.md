<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS CI job (dispatch-only)

- `macos-ci-job` — the `macos` job in the Tests workflow runs only on
  manual dispatch (`if: github.event_name == 'workflow_dispatch'`): when it
  gated pushes, hosted macOS runners queued past the job timeout and failed
  the run ("job was not acquired by Runner of type hosted"), after earlier
  runs had the queued job cancelled by the concurrency group. Release macOS
  builds stay in the dispatch-only `macos-dmg.yml`. Re-enable the push gate
  by dropping the `if` once hosted-MacOS queueing stops exceeding the job
  timeout — measure queue time on a few dispatch runs first, and consider
  pinning `macos-14`/`macos-13` over `macos-latest`.

## macOS distribution signing (parked — not now)

- `macos-dmg-signing` — the manual "macOS DMG" workflow builds ad-hoc
  signed, non-notarized DMGs, so Gatekeeper warns on other Macs. Proper
  distribution needs a Developer ID certificate + notarization (repo
  secrets + a signing/notary step in the workflow). Parked until signed
  macOS distribution is actually wanted; reopen then.

## v0.1.0 release

- `v0.1.0-windows-zip` — the Tests job only compile-checks
  `flutter build windows --debug`: no workflow produces a distributable
  Windows build. Package the release output — `flutter build windows
  --release`, then zip `build/windows/x64/runner/Release/` (portable,
  unpackaged; MSIX stays out of scope) — validated by a CI run, and
  attach it to the release alongside the APK, AppImage and DMG.
- `v0.1.0-release-workflow` — the only release path today is the moving
  `rolling` release (`1.0.0-rolling`, build number = workflow run
  number): build a versioned v0.1.0 — a tag- or dispatch-triggered
  workflow (or a versioned mode of `rolling.yml`) that stamps
  `--build-name 0.1.0`, bumps `pubspec.yaml` (the DMG workflow reads its
  `version:`), fixes the build number, and publishes a tagged release
  with all four assets; the rolling channel keeps moving unchanged.
- `v0.1.0-dmg-stance` — the DMG workflow builds ad-hoc signed,
  non-notarized DMGs, so Gatekeeper warns on other Macs (proper signing
  is parked as `macos-dmg-signing` above): decide the v0.1.0 stance —
  accept ad-hoc for 0.1.0 and document the workaround (right-click →
  Open) in the release notes, or reopen `macos-dmg-signing` before
  tagging.
- `v0.1.0-manual-verification` — CI greens `flutter analyze` and
  `flutter test` on slop HEAD, but SPEC.md's acceptance criteria also
  require the per-platform manual verification checklists (Android
  import/SAF/recording/photos; persistence + recording on desktop
  Linux, macOS and Windows) run against the actual v0.1.0 builds
  before the tag is pushed.

