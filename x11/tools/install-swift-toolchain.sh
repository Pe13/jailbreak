#!/bin/bash
# Install the host Swift toolchain that builds Swift code for iOS (ROADMAP R24, D8).
#
#   x11/tools/install-swift-toolchain.sh [DEST]     default ~/xios-toolchains/swift-6.4.3
#
# Procursus finds it through XIOS_SWIFT_TOOLCHAIN (same default; set by
# procursus-common-edits.py). Idempotent: an installed DEST with a matching stamp
# is left alone; delete DEST to reinstall.
#
# Layout (the kabiroberai/swift-toolchain-linux method, see R24):
#   usr/                  swift.org Linux 6.4.3 toolchain (swiftc, clang 21, lldb, SwiftPM),
#                         plus compiler-rt for Darwin in usr/lib/clang/21/lib/darwin
#   usr/lib/swift-ios/    resource dir for iOS: iphoneos stdlib, libswiftCompatibility*.a
#                         and apinotes from swift.org's macOS package (SwiftShims come
#                         from the SDK); macro plugins (host/) from the Linux toolchain
#   sdk/iPhoneOS27.2.sdk  patched SDK from x11/tools/make-swift-sdk.sh
#   bin/ios-swiftc, bin/ios-swift, bin/ios-clang, bin/ios-clang++
#                         wrappers with -resource-dir, -sdk, the iOS 16.0 target and
#                         cctools ld64; override with XIOS_SWIFT_SDK, XIOS_SWIFT_TARGET,
#                         XIOS_SWIFT_LD
#
# Prebuilt Apple/swift.org binaries are allowed here by the owner (2026-11-26,
# guide section 1). Downloads are cached in ~/.cache/xios-swift-dl and pinned by sha256.
set -euo pipefail

SWIFT_V=6.4.3
LINUX_DISTRO=fedora41
LINUX_TGZ=swift-$SWIFT_V-RELEASE-$LINUX_DISTRO.tar.gz
LINUX_URL=https://download.swift.org/swift-$SWIFT_V-release/$LINUX_DISTRO/swift-$SWIFT_V-RELEASE/$LINUX_TGZ
LINUX_SHA=689d6d568fcff9d9c0ff724c8884d52704f828028d4a82dd16d63f42e69bf48b
MAC_PKG=swift-$SWIFT_V-RELEASE-osx.pkg
MAC_URL=https://download.swift.org/swift-$SWIFT_V-release/xcode/swift-$SWIFT_V-RELEASE/$MAC_PKG
MAC_SHA=ccbfc46b166625613286abfa63b6e974b5b6a7c2205e5bc9e52d09f6e051e859
CLANG_MAJOR=21
STAMP_V="swift-$SWIFT_V sdk-27.2 layout-4"

HERE=$(cd "$(dirname "$0")" && pwd)
DEST=${1:-$HOME/xios-toolchains/swift-$SWIFT_V}
CACHE=${XIOS_SWIFT_CACHE:-$HOME/.cache/xios-swift-dl}
STAMP=$DEST/.xios-toolchain

if [ -f "$STAMP" ] && [ "$(cat "$STAMP")" = "$STAMP_V" ]; then
  # Refresh the SDK copy in place when make-swift-sdk.sh has new patches (its stamp
  # file names the patch level).
  SDK_SRC=$("$HERE/make-swift-sdk.sh" "$CACHE")
  SDK_STAMP=$(cd "$SDK_SRC" && ls -d .xios-patched-*)
  SDK_DEST=$DEST/sdk/$(basename "$SDK_SRC")
  if [ ! -e "$SDK_DEST/$SDK_STAMP" ]; then
    echo "updating $SDK_DEST ($SDK_STAMP)" >&2
    cp -a "$SDK_SRC" "$SDK_DEST.new"
    mv "$SDK_DEST" "$SDK_DEST.old"
    mv "$SDK_DEST.new" "$SDK_DEST"
    rm -r "${SDK_DEST:?}.old"
  fi
  echo "$DEST (already installed)"; exit 0
fi
[ -e "$DEST" ] && { echo "$DEST exists but is not this toolchain ($STAMP_V); remove it first" >&2; exit 1; }
command -v bsdtar >/dev/null || { echo "bsdtar is needed (libarchive)" >&2; exit 1; }

fetch() { # file url sha
  local f=$CACHE/$1
  if echo "$3  $f" | sha256sum -c --status 2>/dev/null; then return; fi
  mkdir -p "$CACHE"
  curl -fL --retry 3 -o "$f.part" "$2"
  echo "$3  $f.part" | sha256sum -c --status || { echo "sha256 mismatch: $2" >&2; exit 1; }
  mv "$f.part" "$f"
}
fetch "$LINUX_TGZ" "$LINUX_URL" "$LINUX_SHA"
fetch "$MAC_PKG" "$MAC_URL" "$MAC_SHA"

mkdir -p "$(dirname "$DEST")"
TMP=$(mktemp -d "$(dirname "$DEST")/.swift-install.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
T=$TMP/tc
mkdir -p "$T" "$TMP/mac"

echo "unpacking the Linux toolchain" >&2
tar xzf "$CACHE/$LINUX_TGZ" -C "$T" --strip-components=1 --no-same-owner
# It wants libncurses.so.6, and Arch only has the wide-character one (same ABI for it). Both
# directories are in the tools' own RUNPATH, so nothing outside the toolchain changes.
W=$(ldconfig -p | awk '/libncurses\.so\.6 .*x86-64/{n=1} /libncursesw\.so\.6 .*x86-64/{w=$NF} END{if(!n)print w}')
[ -z "$W" ] || for d in lib lib/swift/linux; do ln -s "$W" "$T/usr/$d/libncurses.so.6"; done

echo "unpacking the macOS package" >&2
# By pattern: libarchive 3.7 (Debian 13) lists the names in a .pkg doubled
( cd "$TMP/mac" && mkdir payload \
  && bsdtar -xOf "$CACHE/$MAC_PKG" '*.pkg/Payload' | bsdtar -xf - -C payload usr/lib/swift usr/lib/clang )
M=$TMP/mac/payload/usr/lib

# compiler-rt for Darwin next to the Linux clang's own runtimes, so links find
# libclang_rt.ios.a without extra flags
cp -a "$M/clang/$CLANG_MAJOR/lib/darwin" "$T/usr/lib/clang/$CLANG_MAJOR/lib/darwin"

# The iOS resource dir. `clang` points at the Linux clang resource dir (headers for
# the Linux clang 21 that swiftc embeds, now with lib/darwin).
R=$T/usr/lib/swift-ios
mkdir -p "$R"
# No shims/ and no top-level module.modulemap: swiftc then takes SwiftShims from the
# SDK (-isystem <SDK>/usr/lib/swift/shims), as with Xcode. With both, anything that
# also puts <SDK>/usr/lib on the include path (SwiftCompilerSources does) loads the
# SDK's module map too: "redefinition of module 'SwiftShims'".
for x in iphoneos apinotes embedded swiftToCxx FrameworkABIBaseline migrator; do
  cp -a "$M/swift/$x" "$R/$x"
done
cp -a "$T/usr/lib/swift/host" "$R/host"
cp -a "$T/usr/lib/swift/_InternalSwiftScan" "$R/_InternalSwiftScan"
ln -s ../clang/$CLANG_MAJOR "$R/clang"

echo "making the SDK" >&2
SDK_SRC=$("$HERE/make-swift-sdk.sh" "$CACHE")
mkdir -p "$T/sdk"
cp -a "$SDK_SRC" "$T/sdk/"

# Darwin binutils for the Swift driver, which looks up `libtool` (static libraries),
# `ld`, `lipo` and the rest in -tools-directory before PATH; on this host PATH has GNU
# libtool. Each forwards to cctools, found at run time.
mkdir -p "$T/bin" "$T/darwin-tools"
for t in ld libtool lipo ar ranlib nm strip otool install_name_tool codesign_allocate; do
  cat > "$T/darwin-tools/$t" <<EOF
#!/bin/sh
exec "\$(command -v aarch64-apple-darwin-$t || echo "\$HOME/cctools/bin/aarch64-apple-darwin-$t")" "\$@"
EOF
  chmod +x "$T/darwin-tools/$t"
done
cat > "$T/bin/ios-swiftc" <<'EOF'
#!/bin/sh
# swiftc for iOS (x11/tools/install-swift-toolchain.sh). Later -target/-sdk arguments win.
T=$(cd "$(dirname "$0")/.." && pwd)
D=$(basename "$0"); D=${D#ios-}
case "$1" in -frontend|-modulewrap) exec "$T/usr/bin/$D" "$@";; esac
LD=${XIOS_SWIFT_LD:-$(command -v aarch64-apple-darwin-ld || echo "$HOME/cctools/bin/aarch64-apple-darwin-ld")}
exec "$T/usr/bin/$D" -resource-dir "$T/usr/lib/swift-ios" \
  -sdk "${XIOS_SWIFT_SDK:-$T/sdk/iPhoneOS27.2.sdk}" -target "${XIOS_SWIFT_TARGET:-arm64-apple-ios16.0}" \
  -use-ld="$LD" -tools-directory "$T/darwin-tools" "$@"
EOF
cat > "$T/bin/ios-clang" <<'EOF'
#!/bin/sh
# clang 21 for iOS (x11/tools/install-swift-toolchain.sh).
T=$(cd "$(dirname "$0")/.." && pwd)
D=$(basename "$0"); D=${D#ios-}
LD=${XIOS_SWIFT_LD:-$(command -v aarch64-apple-darwin-ld || echo "$HOME/cctools/bin/aarch64-apple-darwin-ld")}
exec "$T/usr/bin/$D" -target "${XIOS_SWIFT_TARGET:-arm64-apple-ios16.0}" \
  -isysroot "${XIOS_SWIFT_SDK:-$T/sdk/iPhoneOS27.2.sdk}" -fuse-ld="$LD" -Wno-unused-command-line-argument "$@"
EOF
chmod +x "$T/bin/ios-swiftc" "$T/bin/ios-clang"
ln -s ios-swiftc "$T/bin/ios-swift"
ln -s ios-clang "$T/bin/ios-clang++"

echo "smoke test" >&2
cat > "$TMP/hello.swift" <<'EOF'
enum E: Error { case a }
func f() throws(E) { throw .a }
do { try f() } catch { print("ok", error) }
EOF
"$T/bin/ios-swiftc" -module-cache-path "$TMP/mc" "$TMP/hello.swift" -o "$TMP/hello"
printf 'int main(void){return 0;}\n' > "$TMP/hello.c"
"$T/bin/ios-clang" "$TMP/hello.c" -o "$TMP/hello-c"
echo 'public func h() -> Int { 1 }' > "$TMP/h.swift"
"$T/bin/ios-swiftc" -module-cache-path "$TMP/mc" -emit-library -static -module-name H "$TMP/h.swift" -o "$TMP/libH.a"
"$T/darwin-tools/ar" t "$TMP/libH.a" | grep -q '\.o$' || { echo "smoke test failed: static library" >&2; exit 1; }
for b in "$TMP/hello" "$TMP/hello-c"; do
  file -b "$b" | grep -q '^Mach-O 64-bit arm64 executable' || { echo "smoke test failed: $b" >&2; exit 1; }
done

echo "$STAMP_V" > "$T/.xios-toolchain"
mv "$T" "$DEST"
echo "$DEST"
