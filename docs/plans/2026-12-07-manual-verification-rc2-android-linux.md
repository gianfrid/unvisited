# v0.1.0 verification: split per platform, rc2 for Android + Linux

Implements: TODO.md #v0.1.0-manual-verification (split into `mv-android`,
`mv-linux`, `mv-macos`, `mv-windows`; this slice closes the first two)

The 12-01 pass was written against the **v0.1.0-rc1** assets and assumes one
person with all four platforms. Only Android and desktop Linux are at hand,
and `slop` HEAD is two commits past rc1 (`80245b5`, `574fbd7`) plus one more
(`2cc109f`) — a live-stats row, a catalog field and the Info-load fix, all
behavior the rc1 checklists never saw. So: split the TODO entry per platform,
cut a **v0.1.0-rc2** from HEAD so CI builds the assets from the commit that
will become `v0.1.0`, and move the fillable checklist into a verification
record that is not a plan file (plans are immutable; a checklist is filled
in).

## Decisions

- **Per-platform TODO units**, so Android and Linux can complete and be
  removed without holding the others: `mv-android`, `mv-linux`, `mv-macos`,
  `mv-windows`. The `v0.1.0` tag still waits for all four, unless the owner
  decides to amend SPEC's acceptance criteria — not this slice's call.
- **rc2, not rc1.** The tag is cut on HEAD, which is what `v0.1.0` would
  point at; verifying rc1 assets would ship unverified code. `pubspec.yaml`
  keeps `0.1.0+20261201` (the build number is date-based and already above
  the rolling channel's run numbers); the tag name carries the rc.
- **Results live in `docs/verification/<date>-<tag>-<platforms>.md`**, a
  committed record with the checkboxes, device/date columns and a defect
  log — filled in as the pass runs, committed with the TODO unit removals.
  The 12-01 plan stays as the immutable rc1 record; the informal rc1 ticks
  already made in the working tree (Android import/persistence, Linux
  AppImage start + import) are carried into the new record as prior results
  and re-confirmed on rc2, since rc2 is a different binary.
- **New-feature checks added** to both platforms: the expanded stats panel's
  Max speed row while recording, and the track info dialog's Max speed on a
  never-opened track (the `2cc109f` fix) — otherwise the pass would not look
  at the three commits rc2 exists for.

## Steps

1. `TODO.md` — replace the single `v0.1.0-manual-verification` entry with the
   four units, each naming its checklist, platform need and asset.
2. `docs/verification/2026-12-07-v0.1.0-rc2-android-linux.md` — artifact
   identity (tag + asset names + install/launch commands), the Android and
   Desktop Linux checklists (rc1 items plus the new-feature checks), prior
   rc1 results, and the results/defects tables to fill.
3. Restore `docs/plans/2026-12-01-v0.1.0-manual-verification.md` to its
   committed state (the informal ticks now live in the record).
4. Commit the docs, then `git tag v0.1.0-rc2 && git push origin v0.1.0-rc2`
   — the Tagged release workflow builds the four assets; download only the
   APK and the AppImage.
5. Run the pass on the device and the Linux machine, filling the record;
   fix any failure on `slop`, re-cut rc3 and restart that platform's
   checklist. Close `mv-android` / `mv-linux` (entry removed, record
   committed, result rows filled) when both pass.

`flutter analyze` / `flutter test` are unaffected (docs only); the tag push
is the only remote action.
