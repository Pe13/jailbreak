#!/bin/bash
# Build the xios-compat tests. Usage: build-tests.sh [outdir] [include-dir]
#   include-dir: the directory holding xios-compat/ (default: this package's include/; pass
#   build_base's .../usr/include to test what the deb installs).
# Produces, in outdir:
#   test-xios-compat        iOS arm64, ad-hoc signed; run on the iPad as
#                           ./test-xios-compat <writable dir>
#   test-xios-compat-linux  the same tests on the host against glibc (headers pass through)
# and checks on the host that compile-cxx.cpp and compile-std.c compile for iOS, and that
# pipe2 is shimmed at -miphoneos-version-min=16.0 but native at 27.0 with the 27.2 SDK.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/out}
INC=${2:-$HERE/../include}
mkdir -p "$OUT"
CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
CXX=/home/pi/cctools/bin/aarch64-apple-darwin-clang++
NM=/home/pi/cctools/bin/aarch64-apple-darwin-nm
IOS="-arch arm64 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0"
WARN="-Wall -Wextra -Werror -Wno-unused-parameter"

$CC $IOS -std=c11 -O2 $WARN -I"$INC" -DXIOS_SHELL_PREFIX=/var/jb "$HERE/test-xios-compat.c" "$HERE/test-popen-other.c" -o "$OUT/test-xios-compat"
ldid -S "$OUT/test-xios-compat"
cc -std=c11 -O2 $WARN -I"$INC" "$HERE/test-xios-compat.c" "$HERE/test-popen-other.c" -o "$OUT/test-xios-compat-linux" -lpthread

$CXX $IOS -std=c++17 $WARN -I"$INC" -c "$HERE/compile-cxx.cpp" -o "$OUT/compile-cxx.o"
$CC $IOS -std=c11 $WARN -I"$INC" -I"$INC/xios-compat/std" -c "$HERE/compile-std.c" -o "$OUT/compile-std.o"
$CC $IOS -std=gnu2x $WARN -I"$INC" -c "$HERE/compile-std.c" -I"$INC/xios-compat/std" -o "$OUT/compile-std-c23.o"

# pipe2 availability gate, with the SDK that declares pipe2 (ios 27.0).
SDK27=/home/pi/xios-toolchains/swift-6.4.3/sdk/iPhoneOS27.2.sdk
if [ -d "$SDK27" ]; then
    printf '#include <xios-compat/xios-pipe2.h>\nint f(int *p){return pipe2(p, O_CLOEXEC);}\n' > "$OUT/gate.c"
    for min in 16.0 27.0; do
        $CC -arch arm64 -isysroot "$SDK27" -miphoneos-version-min=$min $WARN -I"$INC" -c "$OUT/gate.c" -o "$OUT/gate-$min.o"
    done
    $NM "$OUT/gate-16.0.o" | grep -q 'U _pipe2$' && { echo "gate: pipe2 imported at 16.0"; exit 1; }
    $NM "$OUT/gate-27.0.o" | grep -q 'U _pipe2$' || { echo "gate: pipe2 not native at 27.0"; exit 1; }
    echo "gate: pipe2 shimmed at 16.0, native at 27.0"
    rm -f "$OUT"/gate*
fi
rm -f "$OUT"/compile-*.o
echo "built $OUT/test-xios-compat and $OUT/test-xios-compat-linux"
