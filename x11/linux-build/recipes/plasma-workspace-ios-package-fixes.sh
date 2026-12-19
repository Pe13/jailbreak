#!/usr/bin/env bash
# Package-time Plasma Workspace compatibility fixes.
set -euo pipefail

root=${1:?usage: plasma-workspace-ios-package-fixes.sh <package-root>}

menu_dir="$root/var/jb/etc/xdg/menus"
if [ -f "$menu_dir/plasma-applications.menu" ] && [ ! -e "$menu_dir/applications.menu" ]; then
  ln -s plasma-applications.menu "$menu_dir/applications.menu"
fi

menu="$menu_dir/plasma-applications.menu"
if [ -f "$menu" ] && ! grep -q '<AppDir>/var/jb/usr/share/applications</AppDir>' "$menu"; then
  python3 - "$menu" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()
needle = "\t<DefaultAppDirs/>\n\t<DefaultDirectoryDirs/>\n"
replacement = (
    "\t<DefaultAppDirs/>\n"
    "\t<AppDir>/var/jb/usr/share/applications</AppDir>\n"
    "\t<DefaultDirectoryDirs/>\n"
    "\t<DirectoryDir>/var/jb/usr/share/desktop-directories</DirectoryDir>\n"
)
if needle not in text:
    raise SystemExit(f"{path}: expected DefaultAppDirs/DefaultDirectoryDirs block not found")
path.write_text(text.replace(needle, replacement, 1))
PY
fi

# ECM builds executables as .app bundles on Apple, but D-Bus service files and
# callers name the plain path (org.kde.LogoutPrompt -> libexec/ksmserver-logout-greeter,
# org.kde.Shutdown -> bin/plasma-shutdown), so without these links Log Out did
# nothing. Link each bundled tool from where its callers look for it.
# kactivitymanagerd.mk does the same for its daemon.
for dir in "$root/var/jb/usr/bin" "$root/var/jb/usr/libexec"; do
  for bundle in "$dir"/*.app; do
    [ -d "$bundle" ] || continue
    name=$(basename "$bundle" .app)
    [ -x "$bundle/$name" ] && [ ! -e "$dir/$name" ] && ln -s "$name.app/$name" "$dir/$name"
  done
done
# Tools ECM put under Applications/KDE, linked where their .desktop files and
# callers look. plasmashell and plasmawindowed are included (owner, 2026-12-06,
# port review question 4): KWin grants the restricted protocols (window
# management for the task manager, ScreenShot2) only when the client's
# executable path matches the Exec= of its .desktop file, which names
# /var/jb/usr/bin/plasmashell; KWin resolves symlinks before comparing. The old
# reason for leaving plasmashell out (XDG autostart starting a second one) does
# not apply: no Xios session runs XDG autostart, run-kde-plasma.sh starts
# plasmashell itself, and plasma_session is not built.
for name in plasma-shutdown plasma-apply-lookandfeel kcolorschemeeditor plasmashell plasmawindowed; do
  bundle="$root/var/jb/Applications/KDE/$name.app"
  [ -x "$bundle/$name" ] || continue
  mkdir -p "$root/var/jb/usr/bin"
  [ -e "$root/var/jb/usr/bin/$name" ] || ln -s "../../Applications/KDE/$name.app/$name" "$root/var/jb/usr/bin/$name"
done
