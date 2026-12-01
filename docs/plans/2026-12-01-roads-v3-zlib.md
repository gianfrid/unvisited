# Road file v3: per-bucket zlib compression

Implements: —

`sardinia.unvisited-roads` (37.0 MB) is 36% JSON syntax — the bucket payloads
are uncompressed JSON. Gzipping each bucket blob (measured on the real file,
37.0 MB, 515 buckets, 337,630 way entries) shrinks it to **13.8 MB (2.7×)**,
keeps the open-in-milliseconds promise (the directory stays plain JSON and
tiny), and keeps memory bounded (buckets decompress one at a time, median
59 KB → ~22 KB). Bucket duplication (1.048×) and polyline precision stay
untouched — neither pays.

## Format change (version 2 → 3)

- Header, magic, directory: unchanged. Directory `[offset, length]` values
  now address **compressed** blobs (length = zlib bytes on disk).
- Each bucket payload: zlib-compressed (RFC 1950, `dart:convert`'s `zlib`
  codec, level 9 in the writer). Decompressed it is the exact v2 JSON
  object — no other encoding change.
- **Reader accepts both v2 and v3.** Existing side-loaded v2 files (the
  37 MB Sardinia one included) keep working; only the writer moves to v3.
  Compat cost is one stored int and one `if` in `_parseBucket`.
- `_parseBucket` decompresses before `jsonDecode`; `RoadFormatException`
  still wraps corrupt-bucket errors (zlib throws `FileSystemException`-
  style errors on bad data — wrap those too).

## Steps

1. **`lib/road/road_format.dart`** — `roadFormatVersion = 3`; in
   `encodeRoadFile` compress each payload with `zlib.encode(..., level: 9)`
   before recording offsets; update the LAYOUT doc comment (v3, compressed
   payloads, v2-compat note for the reader).
2. **`lib/road/road_store.dart`** — store the version read in `_parseHeader`
   (accept 2 and 3, reject others with the existing message shape); in
   `_parseBucket`, `zlib.decode` the slice when version is 3 before the
   existing `jsonDecode`. Doc comments for the class and
   `bucketPayloadBytes` note compressed sizes for v3.
3. **`tool/build_roads.dart`** — header comment says "version 2": update to
   describe the compressed v3 output; the final print gains the compression
   ratio (raw payload bytes vs written bytes).
4. **`tool/bench_roads.dart`** — its scan pass reports bucket bytes: report
   both compressed (on-disk) and decompressed sizes, since the per-bucket
   ms now include inflate cost.
5. **Tests** —
   - `test/road_store_test.dart`: keep the committed v2 fixture (it now
     exercises the compat path); add a v3 round-trip via
     `encodeRoadFile` → `RoadStore.parse` (ways, ids, geometry identical);
     add a "v2 file still opens" explicit test; existing
     rejects-unknown-version test keeps guarding the gate.
   - A v3-corrupt-bucket test (valid directory, non-zlib payload) must
     surface as `RoadFormatException`, not a zlib error.
   - `test/app_model_test.dart` / `test/pbf_reader_test.dart` already
     build files through `buildRoadFile` — they silently become v3
     end-to-end coverage; no change expected there.
6. **Docs** — `ARCHITECTURE.md` road-format paragraph: v2 → v3 with the
   compression note and refreshed sizes; `road_format.dart` library
   comment covers the rest. Re-run `dart tool/bench_roads.dart` and refresh
   the two file-size figures it cites if they shift materially.
7. **Verify** — `flutter analyze` clean; `flutter test` green; rebuild
   Sardinia is *not* possible from the uploads (no source extract), but
   after the change the user's existing v2 file must still open — covered
   by the compat tests; a fresh build of any region via
   `dart tool/build_roads.dart` emits v3.

Out of scope: binary bucket encoding (only 1.2 MB better than this),
class filtering (product decision), polyline precision (GPS-fine already).

One commit at the end of step 7: `Road file format v3: zlib-compressed bucket payloads`.
