<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS distribution signing (parked — not now)

- `macos-dmg-signing` — the manual "macOS DMG" workflow builds ad-hoc
  signed, non-notarized DMGs, so Gatekeeper warns on other Macs. Proper
  distribution needs a Developer ID certificate + notarization (repo
  secrets + a signing/notary step in the workflow). Parked until signed
  macOS distribution is actually wanted; reopen then.

## Windows CI green (residual)

- `windows-ci-green` — after f483947 the windows job is down to 13 failures,
  all in app_model_test: that file builds its AppModel inline in setUp and
  never disposes it, so the RoadStore handle on the copied region file is
  still open when tearDown deletes the temp root (errno 32 on Windows).
  Fix: dispose the model in tearDown (helpers.createModel already does).
