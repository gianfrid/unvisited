# Cassette keys: a little bigger so captions fit

Implements: — (follow-up: "the text of the icons with cassette themes are
truncated, maybe the buttons could be a little bigger?" — revised per
feedback: widen the keys only, captions keep their ellipsis)

## What

The deck/flat action keys grow a little so the captions fit at full size
for the common labels (the longest Italian ones — "Impostazioni" in the
toolbar — may still ellipsize; accepted):

- toolbar actions: 48 → 56 px wide (the `HeaderAction`/`CassetteKey`
  default width)
- edge clusters (control pill, record cluster) and the playback deck
  keys: 56 → 68 px

Height stays `kToolbarHeight`; the flat and cassette styles keep sharing
the exact same footprint, so the two styles still swap without touching
any layout. No `FittedBox` — captions keep `maxLines: 1` +
`TextOverflow.ellipsis`.

## Steps

1. `lib/ui/map_actions.dart` (`HeaderAction`): default `width` 48 → 56;
   update the doc comments citing 48/56.
2. `lib/ui/cassette_key.dart` (`CassetteKey`): default `width` 48 → 56;
   update the footprint doc comment ("width × 56" → "width ×
   kToolbarHeight") and the "edge clusters pass the wider one (56)"
   note → 68.
3. `lib/ui/map_controls.dart`: the seven edge-cluster `HeaderAction`
   call sites `width: 56` → `68`.
4. `lib/ui/playback_dashboard.dart`: the two `CassetteKey`s `width: 56` →
   `68`.
5. Tests:
   - Pin the new sizes: a cassette-style test asserts the deck keys'
     `width` is 68 and a toolbar action's is 56 (widget properties).
   - Update the "pill = 48 + segment + 48" comment in
     `test/map_page_test.dart` to the new toolbar width (56).
   - The existing 360 px-surface layout tests guard against overflow from
     the wider keys.
   - The mockup `docs/mockups/cassette-buttons.html` already draws keys
     wider than the app's and never claimed app pixels — left untouched.
6. `flutter analyze` clean, `flutter test` green, commit the plan file
   together with the change.
