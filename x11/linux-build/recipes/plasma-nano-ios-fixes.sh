#!/usr/bin/env bash
set -euo pipefail

src=${1:?usage: plasma-nano-ios-fixes.sh <plasma-nano-source-dir>}

perl -0pi -e 's/#include <KX11Extras>\n/#if defined(HAVE_X11) && HAVE_X11\n#include <KX11Extras>\n#endif\n/' \
  "$src/components/fullscreenoverlay.cpp"
perl -0pi -e 's/        if \(KWindowSystem::isPlatformX11\(\)\) \{\n            KX11Extras::setState\(winId\(\), NET::SkipTaskbar \| NET::SkipPager\);\n        \} else \{\n            if \(m_plasmaShellSurface\) \{\n                m_plasmaShellSurface->setSkipTaskbar\(true\);\n                m_plasmaShellSurface->setSkipSwitcher\(true\);\n            \}\n        \}/#if defined(HAVE_X11) && HAVE_X11\n        if (KWindowSystem::isPlatformX11()) {\n            KX11Extras::setState(winId(), NET::SkipTaskbar | NET::SkipPager);\n        } else\n#endif\n        {\n            if (m_plasmaShellSurface) {\n                m_plasmaShellSurface->setSkipTaskbar(true);\n                m_plasmaShellSurface->setSkipSwitcher(true);\n            }\n        }/g' \
  "$src/components/fullscreenoverlay.cpp"

sed -i '/^[[:space:]]*ki18n_install(po)/s/^/# ios-firstlight-skip: /' "$src/CMakeLists.txt"

python3 - "$src" <<'PY'
import sys
from pathlib import Path

src = Path(sys.argv[1])

layout = src / "shell/contents/layout.js"
if layout.exists():
    layout.write_text("""// xios-firstlight-layout: skip Nano's Mycroft applets on iOS.
var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    desk.wallpaperPlugin = "org.kde.color";
    desk.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];
    desk.writeConfig("Color", "20,20,24");
}
""")
# 6.7 removed desktoptoolbox/, so its two xios-plasmoid-guard hunks went with it (fix-min-files.txt).
PY
