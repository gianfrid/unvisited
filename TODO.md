<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS distribution signing (parked — not now)

- `macos-dmg-signing` — the manual "macOS DMG" workflow builds ad-hoc
  signed, non-notarized DMGs, so Gatekeeper warns on other Macs. Proper
  distribution needs a Developer ID certificate + notarization (repo
  secrets + a signing/notary step in the workflow). Parked until signed
  macOS distribution is actually wanted; reopen then.

## Windows CI green (residual 3)

- `windows-ci-green` — after 8df83a5 the windows job has 3 failures left,
  all "road data settings" tests, locked on `roads/a.unvisited-roads`:
  a real production bug — `activateRoadFile`/`removeRoadFile` delete the
  previous region's stored file (TrackStore.adoptRoadFile/clearRoadsFile)
  while the model's RoadStore still holds it open; on Windows that delete
  fails with errno 32. Fix: close the store (setRoadFile(null)) before the
  file is deleted/replaced, and in the "gone from disk" test close before
  simulating the external deletion.
