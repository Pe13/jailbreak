#!/usr/bin/env bash
set -euo pipefail

src=${1:?usage: plasma5support-ios-fixes.sh <plasma5support-source-dir>}

python3 - "$src/CMakeLists.txt" "$src/src/CMakeLists.txt" <<'PY'
import sys
from pathlib import Path

top = Path(sys.argv[1])
text = top.read_text()
text = text.replace("find_package(KSysGuard CONFIG REQUIRED) # devicenotifications",
                    "find_package(KSysGuard CONFIG) # devicenotifications")
if "ios-firstlight-no-linguist" not in text:
    text = text.replace(
        "if (IS_DIRECTORY \"${CMAKE_CURRENT_SOURCE_DIR}/po\")\n    ki18n_install(po)\nendif()\n",
        "# ios-firstlight-no-linguist: skip translation install during cross bring-up.\n",
    )
top.write_text(text)

PY

# Build only the powermanagement data engine. Plasma 6.7 moved the engines here
# from plasma-workspace, and Kickoff's Leave buttons read "powermanagement"
# (KickoffSingleton.qml). The rest stay off: devicenotifications needs KSysGuard,
# and nothing in the session has asked for another engine.
python3 - "$src/src/dataengines/CMakeLists.txt" <<'PY'
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()
keep = {"powermanagement"}
text = re.sub(
    r"^(\s*)add_subdirectory\(([^)]+)\)",
    lambda m: m.group(0) if m.group(2) in keep else f"{m.group(1)}# ios-dataengine-skip: add_subdirectory({m.group(2)})",
    text,
    flags=re.M,
)
path.write_text(text)
PY
