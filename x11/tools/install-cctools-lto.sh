#!/usr/bin/env bash
# Builds cctools/ld64 with LTO (this machine's libLTO, LLVM `llvm-config --version`) and
# the Xios patches in x11/tools/cctools-lto/, and makes its ld the default
# aarch64-apple-darwin-ld in ~/cctools/bin, which Procursus and swift-toolchain's ios-clang use.
#
#   x11/tools/install-cctools-lto.sh             build into ~/cctools/lto and switch ~/cctools/bin to it
#   x11/tools/install-cctools-lto.sh --build     build only
#   x11/tools/install-cctools-lto.sh --uninstall point ~/cctools/bin back at cctools-port's ld (no LTO)
#
# Source: the cctools-port checkout in ~/cctools-port (tpoechtrager/cctools-port), with the
# libtapi, libdispatch and libBlocksRuntime of its ios_toolchain build. Only ld is switched:
# the other tools are the same cctools version and don't read bitcode.
#
# The ld links libLTO.so and libLLVM.so of this machine's LLVM (llvm-config --libdir): after
# an LLVM upgrade, bitcode from the new clang needs a rebuild (run this again); the old ld
# stops starting once libLLVM.so.<old> is gone.
set -euo pipefail

PORT=${CCTOOLS_PORT:-$HOME/cctools-port}
DEPS=$PORT/usage_examples/ios_toolchain/target
WORK=${XIOS_CCTOOLS_LTO_WORK:-$HOME/.cache/xios-cctools-lto}
PREFIX=${XIOS_CCTOOLS_LTO_PREFIX:-$HOME/cctools/lto}
BIN=$HOME/cctools/bin
TRIPLE=aarch64-apple-darwin
PATCHES=$(cd "$(dirname "$0")" && pwd)/cctools-lto

link_default() {
	ln -sfn "$1" "$BIN/$TRIPLE-ld"
	echo "$BIN/$TRIPLE-ld -> $1"
	"$BIN/$TRIPLE-ld" -v 2>&1 | grep -E 'PROJECT|LTO support' || true
}

case "${1:-}" in
--uninstall) link_default "$DEPS/bin/$TRIPLE-ld"; exit 0 ;;
--build|"") ;;
*) echo "usage: $0 [--build|--uninstall]" >&2; exit 2 ;;
esac

[ -d "$PORT/cctools/ld64" ] || { echo "Missing $PORT/cctools (cctools-port)" >&2; exit 1; }
[ -f "$DEPS/lib/libtapi.so" ] || { echo "Missing $DEPS/lib/libtapi.so (build cctools-port's ios_toolchain first)" >&2; exit 1; }
command -v llvm-config >/dev/null && LLVM_LIB=$(llvm-config --libdir) LLVM_INC=$(llvm-config --includedir) \
	&& [ -f "$LLVM_LIB/libLTO.so" ] || { echo "Missing libLTO / llvm-config" >&2; exit 1; }
echo "cctools-port $(git -C "$PORT" rev-parse --short HEAD 2>/dev/null || echo '?'), LLVM $(llvm-config --version)"

# Fresh source: cctools-port's cctools, the libLTO header of this LLVM, our patches.
rm -rf "$WORK/src" "$WORK/build"
mkdir -p "$WORK/build"
cp -a "$PORT/cctools" "$WORK/src"
cp "$LLVM_INC/llvm-c/lto.h" "$WORK/src/include/llvm-c/lto.h"
[ ! -f "$LLVM_INC/llvm-c/Visibility.h" ] || cp "$LLVM_INC/llvm-c/Visibility.h" "$WORK/src/include/llvm-c/"
for p in "$PATCHES"/*.patch; do
	echo "patch: $(basename "$p")"
	patch -d "$WORK/src" -p1 -s < "$p"
done

# The parallel code generation helper, with LLVM's own C++ flags.
clang++ $(llvm-config --cxxflags) -O2 -fPIC -c "$PATCHES/lto_parallel.cpp" -o "$WORK/build/lto_parallel.o"

cd "$WORK/build"
"$WORK/src/configure" --target=$TRIPLE --prefix="$PREFIX" \
	--with-libtapi="$DEPS" --with-libdispatch="$DEPS" --with-libblocksruntime="$DEPS" > conf.log 2>&1 \
	|| { tail -20 conf.log; exit 1; }
grep -q '^LTO_DEF = -DLTO_SUPPORT' ld64/src/ld/Makefile || { echo "configure found no libLTO" >&2; exit 1; }
# Everything, then ld alone with the helper (only ld needs it; LIBS would reach every tool).
# The first pass stops at ld's link (the helper is missing), which -k lets the rest pass.
make -j"$(nproc)" -k > make.log 2>&1 || true
make -C ld64/src/ld LIBS="$WORK/build/lto_parallel.o -L$LLVM_LIB -Wl,-rpath,$LLVM_LIB -lLLVM" >> make.log 2>&1 || { tail -30 make.log; exit 1; }
make -j"$(nproc)" >> make.log 2>&1 || { tail -30 make.log; exit 1; }
make install > inst.log 2>&1 || { tail -20 inst.log; exit 1; }
"$PREFIX/bin/$TRIPLE-ld" -v 2>&1 | grep -q 'LTO support' || { echo "built ld has no LTO support" >&2; exit 1; }

[ "${1:-}" = --build ] && { "$PREFIX/bin/$TRIPLE-ld" -v 2>&1 | grep -E 'PROJECT|LTO support'; exit 0; }
link_default "$PREFIX/bin/$TRIPLE-ld"
