# CI: unify the two check workflows (Tests + macOS check) into one

Implements: —

## What

Review outcome (2026-11-30): on every push to `slop`, three workflows run —
`test.yml` (ubuntu: pub get/analyze/test), `macos-check.yml` (macos-latest:
the same three plus `flutter build macos --debug`) and `rolling.yml`
(release publish; stays separate — it must not run on PRs and holds
workflow-level `contents: write` + keystore secrets that check jobs should
not carry).

The two check workflows are unified: `macos-check.yml` is folded into
`test.yml` as a second job and deleted. `rolling.yml` is untouched.

## Steps

1. `test.yml`: add a `macos` job next to `test` — `runs-on: macos-latest`,
   same setup (checkout@v7, subosito/flutter-action@v2 stable), then
   `flutter pub get`, `flutter analyze`, `flutter test`,
   `flutter build macos --debug`. Update the header comment to describe
   both jobs (ubuntu gate + macOS host tests and target compile check).
   Triggers stay as they are (push to slop, PRs, dispatch) — the macOS
   job now also covers PRs, which is the point of the compile check.
   The `test-${{ github.ref }}` concurrency group already spans both jobs.
2. Delete `.github/workflows/macos-check.yml`.
3. Verify: both YAML files parse; `flutter analyze` + `flutter test`
   locally as the gate (no app code changes). Commit the plan + the two
   workflow changes. The next push to `slop` (or a dispatch) shows the
   unified workflow with two jobs.

## Not unified (deliberately)

`rolling.yml` — publishing pipeline with secrets and write permission,
different trigger domain (no PRs). Sharing the three setup lines would
need a reusable workflow/composite action, which is overkill here.
