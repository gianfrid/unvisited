<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS distribution signing (parked — not now)

- `macos-dmg-signing` — the manual "macOS DMG" workflow builds ad-hoc
  signed, non-notarized DMGs, so Gatekeeper warns on other Macs. Proper
  distribution needs a Developer ID certificate + notarization (repo
  secrets + a signing/notary step in the workflow). Parked until signed
  macOS distribution is actually wanted; reopen then.

## Windows CI green (residual 2)

- `windows-ci-green` — after 4710981 the windows job has 4 failures left,
  all "road data settings" tests in app_model_test: their `reloaded =
  AppModel(TrackStore(root))` models re-open the stored region file in
  load() and are never disposed, so its handle blocks deleting the root
  on Windows. Fix: dispose every inline model (helper with addTearDown).
  Separately, the ubuntu test job flaked once (recording_controller_test
  staged-dir assertion; 5/5 green locally, diff didn't touch it) — rerun
  to confirm.
