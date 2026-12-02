#!/bin/bash
# Cross-build taskport.c and sign one copy per entitlement set. Usage: build.sh [outdir]
#   taskport-plain  ad hoc, no entitlements
#   taskport-fx     what Firefox is signed with now (iosc-gpu-client-ent.xml; has get-task-allow)
#   taskport-tfp    fx + task_for_pid-allow
#   taskport-stp    fx + task_for_pid-allow + com.apple.system-task-ports(.control)
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
mkdir -p "$OUT"
CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
SDK="-arch arm64 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 -O2 -Wall"
FX="$HERE/../build_info/iosc-gpu-client-ent.xml"

$CC $SDK "$HERE/taskport.c" -o "$OUT/taskport.unsigned"

# fx plus extra keys, inserted before the plist's closing </dict>.
with_keys() {
    python3 - "$FX" "$@" <<'PY'
import sys
src, keys = sys.argv[1], sys.argv[2:]
s = open(src).read()
extra = "".join(f"    <key>{k}</key>\n    <true/>\n" for k in keys)
i = s.rindex("</dict>")
sys.stdout.write(s[:i] + extra + s[i:])
PY
}
with_keys task_for_pid-allow > "$OUT/tfp.xml"
with_keys task_for_pid-allow com.apple.system-task-ports com.apple.system-task-ports.control > "$OUT/stp.xml"

sign() { cp "$OUT/taskport.unsigned" "$OUT/taskport-$1"; ldid -S"$2" "$OUT/taskport-$1"; }
sign plain ""
sign fx "$FX"
sign tfp "$OUT/tfp.xml"
sign stp "$OUT/stp.xml"
rm "$OUT/taskport.unsigned" "$OUT/tfp.xml" "$OUT/stp.xml"
cp "$HERE/run-all.sh" "$OUT/"
echo "built $OUT/taskport-{plain,fx,tfp,stp} and run-all.sh"
