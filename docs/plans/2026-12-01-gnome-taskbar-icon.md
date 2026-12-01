# GNOME taskbar icon: the desktop entry GLib refuses to load

Implements: TODO.md #v0.1.0-linux-taskbar-icon

Found by the rc1 desktop-Linux checklist pass ("the AppImage doesn't
install the icon"). The evidence chain, every link verified on the
actual machine:

- The AppImage's window sends the correct Wayland app id
  (`set_app_id("gianfrid.unvisited")`, `WAYLAND_DEBUG=1`) and the
  icon PNG is visually fine (96% opaque) and resolvable by GtkIconTheme.
- `Gio.DesktopAppInfo.new("gianfrid.unvisited.desktop")` returns
  NULL — GLib refuses to *load* the entry. Bisected: any Exec whose
  program does not resolve kills the whole entry (`Exec=unvisited`
  fails; `Exec=/bin/true`, `Exec=env unvisited` — `env` is in PATH —
  load; `Exec=./unvisited` with no such file fails). Modern GLib
  hardening: a desktop file whose Exec can't be found is treated as
  invalid, so GNOME Shell never sees the app → the running window
  matches nothing → no taskbar icon.
- The broken entry came from the **CMake dev-flow install**
  (`linux/CMakeLists.txt`): it `file(COPY)`s the committed entry
  verbatim, keeping `Exec=unvisited`. Fresh AppImage users are fine
  (AppRun rewrites `Exec=$APPIMAGE`), but any machine that ever built
  the app carries a dead entry — and the AppRun's one-shot guard
  ("never overwrite an existing entry") keeps the AppImage from
  healing it.
- Machine-local hazards found on the way: a stale
  `~/.local/share/icons/hicolor/icon-theme.cache` listing icon files
  that no longer exist (GTK trusts the cache and hands out phantom
  paths — a second way the icon can fail even with a loadable entry),
  plus a leftover `io.github.gianfrid.unvisited.desktop`.

## Fix

1. **`linux/CMakeLists.txt`** — the desktop-file install(CODE) block
   no longer copies the entry verbatim: read it, replace the Exec
   placeholder with `${BUILD_BUNDLE_DIR}/unvisited` (the absolute
   path of the bundle binary, configure-time known), write it with
   default 644 perms (also fixes the copied 0600 mode). The entry
   then always loads (its Exec exists while the build tree exists)
   and actually launches the built app from the overview; a
   `flutter clean` kills it, and the next bundle install rewrites it
   — the block already runs on every bundle install. Comment states
   the GLib rule (unresolvable Exec = unloaded entry = no icon).
2. **`linux/gianfrid.unvisited.desktop`** — comment updated:
   `Exec=unvisited` is a placeholder; every install path rewrites it
   (CMake → the bundle binary, the AppImage's AppRun → the AppImage,
   `install_appimage.sh` → the prefix install).
3. **`tool/build_appimage.sh` (AppRun)** — the one-shot becomes
   replace-if-dead: an incumbent entry whose Exec no longer resolves
   (GLib refuses it — a cleaned dev bundle or a moved install) is
   overwritten with ours; a live entry is still never touched. The
   icon install rides the same decision.
4. **TODO.md** — remove the entry in the completing commit.

## Verify

- `flutter analyze` clean, `flutter test` green.
- Rebuild `flutter build linux --debug` on the dev machine — the
  fixed install(CODE) writes the entry with the bundle Exec; probe
  `Gio.DesktopAppInfo.new("gianfrid.unvisited.desktop")` → loads,
  icon resolves to the real 256×256 file.
- Heal the dev machine (outside the repo): remove the stale
  `io.github.gianfrid.unvisited.desktop` and the stale
  `icon-theme.cache` (phantom paths), let the rebuild re-create the
  entry; all missing icon sizes come back via
  `tool/install_appimage.sh install` on the rc1 AppImage.
- The taskbar icon is confirmed visually by the user for a dev run
  and an AppImage run — the checklist box closes. The fix rides the
  rc2 cut (the checklist's rule for failures) together with the rest
  of the pending verification.

One commit: `GNOME taskbar icon: rewrite Exec where the desktop entry
is installed (GLib refuses unresolvable Exec)`.

Out of scope: other icon sizes in the CMake dev install (the AppImage
paths already install all sizes), icon cache management in repo code
(no repo path creates stale caches), and any unrelated rc1 checklist
items.
