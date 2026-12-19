#!/usr/bin/env bash
# Package-time QML compatibility fixes.
set -euo pipefail

root=${1:?usage: plasma-desktop-ios-qml-fixes.sh <package-root>}
jb="$root/var/jb"
plasmoid="$jb/usr/share/plasma/plasmoids/org.kde.desktopcontainment"
qml="$plasmoid/contents/ui/main.qml"

[ -f "$qml" ] || { echo "plasma-desktop-ios-qml-fixes: $qml missing; the desktop containment moved?" >&2; exit 1; }

# The folder view defaults to desktop:/, which needs plasma-workspace's kio_desktop worker. That worker is
# compiled out on iOS (plasma-workspace-ios-fixes.sh), so every fresh desktop showed "Unknown protocol
# 'desktop'". Default to the plain Desktop folder under the session's $HOME instead (run-kde-plasma.sh runs
# plasmashell as mobile with HOME=<prefix>/var/mobile and creates ~/Desktop before it starts; FolderModel
# expands the leading ~). Until +ios17 the package shipped <prefix>/var/root/Desktop, from when the session ran
# as root.
python3 - "$plasmoid" <<'PY'
import sys
from pathlib import Path

plasmoid = Path(sys.argv[1])
OLD = "desktop:/"
NEW = "~/Desktop"
targets = {
    "contents/config/main.xml": "<default>desktop:/</default>",
    "contents/ui/FolderView.qml": 'Plasmoid.configuration.url === "desktop:/"',
    "contents/ui/ConfigLocation.qml": 'cfg_url === "desktop:/"',
}
for rel, needle in targets.items():
    path = plasmoid / rel
    text = path.read_text()
    if needle not in text:
        if NEW in text and OLD not in text:
            continue  # already patched
        raise SystemExit(f"desktop containment default marker not found in {path}: {needle}")
    text = text.replace(f'"{OLD}"', f'"{NEW}"').replace(f"<default>{OLD}</default>", f"<default>{NEW}</default>")
    if f'"{OLD}"' in text:
        raise SystemExit(f"unpatched {OLD} left in {path}")
    path.write_text(text)
PY
