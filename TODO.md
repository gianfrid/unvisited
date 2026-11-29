<!-- Open work lives here; completed items are deleted, not ticked. -->

- Real location on desktop Linux (GeoClue2 behind `PositionSource`, Record + Locate on Linux)
  - linux-geoclue-1: `geoclue` dependency + `GeocluePositionSource` + platform source selection and permission gate in the recording controller + mapping unit tests
  - linux-geoclue-2: wire Linux into `locationSupported`, `AppModel.locate`, the record cluster / silent fix poll / debug-switch semantics in `map_page`, settings subtitle strings (en+it), photos stay Android-only
  - linux-geoclue-3: docs (SPEC.md, BACKLOG.md, ARCHITECTURE.md, AGENTS.md, README.md) + full `flutter analyze` / `flutter test`
