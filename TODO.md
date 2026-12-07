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

CI greens `flutter analyze` and `flutter test` on slop HEAD, but SPEC.md's
acceptance criteria also require the per-platform manual verification
checklists run against the actual v0.1.0 builds before the tag is pushed. One
unit per platform, so whichever machines are at hand can close theirs; the
`v0.1.0` tag waits for all four. Results live in the verification record under
`docs/verification/` (a plan file is immutable, a checklist is filled in);
rc2 is the pass's build — a failure means a fix on `slop` and a fresh rc3.

- `mv-android` — the Android checklist of
  `docs/verification/2026-12-07-v0.1.0-rc2-android-linux.md`, on a real
  device with the rc2 arm64 APK: import (share sheet, folder, dedup),
  persistence, recording (foreground service, screen off, stats panel),
  mid-recording kill salvage, photos.
- `mv-linux` — the Desktop Linux checklist of the same record, with the
  rc2 x86_64 AppImage: desktop entry on first launch, multi-format and
  folder import, persistence, track info, GeoClue/polkit locate and
  recording.
- `mv-macos` — the macOS checklist of
  `docs/plans/2026-12-01-v0.1.0-manual-verification.md`: Gatekeeper's
  ad-hoc-signed warning, import, persistence under
  `~/Library/Application Support/unvisited`, CoreLocation permission and
  recording. Needs a Mac; reopen the record for it when one is at hand.
- `mv-windows` — the Windows checklist of the same plan: the portable zip
  starts on a machine without the VC++ redistributable, import,
  persistence under `%APPDATA%\unvisited`, Windows Location API recording.
  Needs a Windows machine.

