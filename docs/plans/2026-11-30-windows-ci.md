# Windows: CI job in the Tests workflow (windows-latest compile check)

Implements: TODO.md #windows-ci (the last open unit of the Windows item)

## What

Mirror the macOS job: add a `windows` job to `.github/workflows/test.yml`
next to `test` (ubuntu-24.04) and `macos` (macos-latest). The job runs on
`windows-latest` (which ships Visual Studio with the C++ workload, so
`flutter build windows` works) and runs the same gate —
`flutter pub get`, `flutter analyze`, `flutter test` (offline default run;
the suite is host-platform-aware, so on Windows the `Platform.isWindows`
paths execute) — plus `flutter build windows --debug` as the compile
check of the Windows runner. The Linux dev host cannot build the Windows
target, so this job is its only automated verification.

Triggers and concurrency are inherited from the workflow (push to slop,
PRs, dispatch; `test-${{ github.ref }}` group covers all three jobs).

## Steps

1. `test.yml`: add the `windows` job (checkout@v7, flutter-action@v2
   stable, pub get, analyze, test, `flutter build windows --debug`);
   extend the header comment to name the three jobs and what each adds.
2. Verify: YAML parses and lists the three jobs with their steps;
   `flutter analyze` + `flutter test` locally (no app-code change).
3. Commit the plan + workflow and remove the whole "Windows
   compatibility" item (header included) from TODO.md in the same commit —
   this unit completes it. First real run: next push to slop.
