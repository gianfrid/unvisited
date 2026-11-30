# macOS: app icon — make_icons appiconset target + regenerate

Implements: TODO.md #macos-icons

## What

`tool/make_icons.dart` generates every platform's icons from
`assets/icon/icon.svg`, but has no macOS target — the checked-in
`macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png` are still the
Flutter template's logo. Add the target and regenerate just the appiconset.

The tool shells out to an external SVG renderer with a resvg-compatible
CLI (`--fit-width N --background ... in out`). Only resvg/npx are
documented, but the renderer is overridable via `--renderer`; to make
that genuinely useful (this host has Inkscape 1.4, no resvg, no node),
the invocation becomes a template with `{size}`/`{in}`/`{out}`
placeholders, defaulting to the exact current resvg command so default
behavior is byte-identical.

## Steps

1. `tool/make_icons.dart`:
   - Header comment: platform list gains macOS; document the renderer
     template, e.g. `--renderer "inkscape --export-type=png
     --export-width={size} --export-filename={out} {in}"`.
   - `raster()`: build the command from the template (default template =
     today's resvg invocation, unchanged output).
   - New `const _macosAppIcon = <int>[16, 32, 64, 128, 256, 512, 1024]`
     and a macOS section writing
     `macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_<size>.png`
     (the checked-in `Contents.json` already maps the 1x/2x entries onto
     exactly these seven files, so no catalog edit is needed).
2. Regenerate on this host:
   `dart tool/make_icons.dart --renderer "inkscape --export-type=png --export-width={size} --export-filename={out} {in}"`,
   then `git checkout` every non-macOS output so the committed
   resvg-rendered icons (Android/Linux/Windows/web/icon-1024) stay
   byte-stable — only the appiconset changes in this commit.
3. Verify each new PNG parses and has the right pixel size
   (16..1024), and that they differ from the template logo
   (`git show HEAD:macos/.../app_icon_256.png` must not equal the new
   file).
4. `README.md` tool table: mention inkscape as a third renderer option
   (one line).
5. Gate: `flutter analyze` clean, `flutter test` green. Commit the plan,
   the tool, the seven appiconset PNGs and the README line; remove the
   `macos-icons` entry from TODO.md in the same commit.

## Notes

- No rasterizer is added to app dependencies (SPEC) — the tool keeps
  shelling out.
- The appiconset PNGs are rendered by inkscape here while the other
  platforms' remain resvg-rendered; same SVG, visually identical, and it
  keeps this commit's binary diff to the seven new files. A future full
  regeneration with resvg can normalize bytes.
