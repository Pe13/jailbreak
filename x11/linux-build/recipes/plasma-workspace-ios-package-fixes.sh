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

for layout in \
  "$root/var/jb/usr/share/plasma/look-and-feel/org.kde.breeze.desktop/contents/layouts/org.kde.plasma.desktop-layout.js" \
  "$root/var/jb/usr/share/plasma/look-and-feel/org.kde.breezedark.desktop/contents/layouts/org.kde.plasma.desktop-layout.js" \
  "$root/var/jb/usr/share/plasma/look-and-feel/org.kde.breezetwilight.desktop/contents/layouts/org.kde.plasma.desktop-layout.js"; do
  [ -f "$layout" ] || continue
  python3 - "$layout" <<'PY'
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()
text = re.sub(
    r"desktopsArray\[j\]\.wallpaperPlugin = 'org\.kde\.(?:image|color)';(?:\n    desktopsArray\[j\]\.currentConfigGroup = Array\('Wallpaper', 'org\.kde\.image', 'General'\);\n    desktopsArray\[j\]\.writeConfig\('Image', 'file:///var/jb/usr/share/backgrounds/xios/xios-default\.jpg'\);\n    desktopsArray\[j\]\.writeConfig\('PreviewImage', 'file:///var/jb/usr/share/backgrounds/xios/xios-default\.jpg'\);\n    desktopsArray\[j\]\.writeConfig\('FillMode', 2\);)?",
    """desktopsArray[j].wallpaperPlugin = 'org.kde.image';
    desktopsArray[j].currentConfigGroup = Array('Wallpaper', 'org.kde.image', 'General');
    desktopsArray[j].writeConfig('Image', 'file:///var/jb/usr/share/backgrounds/xios/xios-default.png');
    desktopsArray[j].writeConfig('PreviewImage', 'file:///var/jb/usr/share/backgrounds/xios/xios-default.png');
    desktopsArray[j].writeConfig('FillMode', 2);""",
    text,
)
path.write_text(text)
PY
done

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
# Command-line tools ECM put under Applications/KDE. plasmashell is left out on
# purpose: the session starts it, and a bin/plasmashell would let the autostart
# entry start a second one.
for name in plasma-shutdown plasma-apply-lookandfeel kcolorschemeeditor; do
  bundle="$root/var/jb/Applications/KDE/$name.app"
  [ -x "$bundle/$name" ] || continue
  mkdir -p "$root/var/jb/usr/bin"
  [ -e "$root/var/jb/usr/bin/$name" ] || ln -s "../../Applications/KDE/$name.app/$name" "$root/var/jb/usr/bin/$name"
done
