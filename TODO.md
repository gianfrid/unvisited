<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS distribution signing (parked — not now)

- `macos-dmg-signing` — the manual "macOS DMG" workflow builds ad-hoc
  signed, non-notarized DMGs, so Gatekeeper warns on other Macs. Proper
  distribution needs a Developer ID certificate + notarization (repo
  secrets + a signing/notary step in the workflow). Parked until signed
  macOS distribution is actually wanted; reopen then.

## Windows CI green

The `windows` job of the Tests workflow fails (17 tests, all Windows-only
file-handle / line-ending fallout; ubuntu and macOS jobs pass):

- `windows-ci-green` — fix the three root causes: `AppModel.dispose` must
  close the road store (and the test helper must dispose models) so the
  region file handle releases before temp-dir cleanup; `StageSink.close`
  must be awaited through `GpxStageWriter.finalize` so the staged GPX is
  closed before it is deleted (production-relevant on Windows too);
  `contentHash` must format the FNV-1a as unsigned 64-bit (a negative hash
  produced a 17-char "-…" id) and `.gitattributes` must pin `test/fixtures`
  as binary so Windows checkouts keep fixture bytes identical (CRLF was
  changing hashes)
