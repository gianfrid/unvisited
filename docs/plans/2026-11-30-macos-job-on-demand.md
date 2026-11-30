# Make the macOS job in Tests dispatch-only

Implements: TODO.md #macos-ci-job

## Why

The macOS job must not gate pushes to `slop`: run 46468658691 (`fb6d0b6`) had
`test` ✓ and `windows` ✓ and failed only on `macos` — the job sat in the
hosted-macOS queue for the full 15m job timeout and was marked failed with

> The job was not acquired by Runner of type hosted even after multiple attempts

(with GitHub's note about macOS arm64 capacity). Earlier macOS reds in the same
streak (46459724140, 46456347592) were `cancelled`, i.e. the
`concurrency: test-${{ github.ref }}` + `cancel-in-progress: true` group
cancelling the still-queued job when the next push superseded the run. Same
symptom, non-actionable cause.

Decision: the job stays live but runs only on manual dispatch, so the Actions
tab keeps a one-click full macOS analyze/test/build while push gates stay
meaningful. Release macOS builds were already covered on demand by
`macos-dmg.yml` (dispatch-only, `flutter build macos --release`).

## Steps

1. `.github/workflows/test.yml` — `macos:` job gets job-level
   `if: github.event_name == 'workflow_dispatch'`: on push/PR it is skipped
   before queuing (no "not acquired by Runner" red, no queue wait), on dispatch
   it runs the full analyze/test/`flutter build macos --debug`. A comment at
   the job records why and the re-enable recipe (measure queue time on a few
   dispatch runs, consider pinning `macos-14`/`macos-13` over `macos-latest`,
   then drop the `if`).
2. Header comment of the same file — describes the split: `test` + `windows`
   gate pushes, `macos` is dispatch-only, release macOS builds live in
   macos-dmg.yml, the release pipeline lives in rolling.yml.
3. `TODO.md` — a `macos-ci-job` entry under a "macOS CI job (dispatch-only)"
   section records the decision and the re-enable condition.
4. Verify — PyYAML parse (jobs: test, macos, windows; the `if` survives as a
   string), `git diff` limited to the two files. No flutter analyze/test
   (workflow-only change).

## Not doing

- No change to `macos-dmg.yml`, `rolling.yml`, `dependabot.yml`.
- No timeout bump or runner pin in this slice — that is a separate decision
  once queue behaviour is measured.
- No app code, test, or dependency changes.

## Commit

Atomic, single commit: `CI: macOS job in Tests runs on manual dispatch only`
(this plan file rides in it).
