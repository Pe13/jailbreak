#!/bin/bash
# Make the iOS SDK that the Swift 6.4 toolchain builds against (ROADMAP R24, D8).
#
# Source: xybp888/iOS-SDKs, iPhoneOS27.2.sdk (Xcode 27.2, Apple Swift 6.4.2,
# private framework symbols included, like the Theos SDKs). Pinned by sha256.
# Its interfaces are 6.4.2, which our 6.4.3 compiler reads; target iOS 16.0
# (the SDK allows 15.0 and up).
#
# Patches, all idempotent:
#   1. The zip ships only arm64e Swift interfaces. Each module gets an
#      arm64-apple-ios.swiftinterface copied from the arm64e one, with
#      `-target arm64e-...` made `arm64-...` and `-target-arch-variant` dropped.
#   2. SwiftUICore declares `@State` as a macro whose plugin (SwiftUIMacros)
#      ships only inside Xcode. The three `macro State` declarations are
#      removed, so `@State` resolves to the `State` property wrapper, which
#      the SDK still has (and which iOS 16 runs).
#   3. The .tbd stubs list a new architecture, `arm64e.x1-ios`, which older ld64/tapi
#      reject as "unknown architecture" and then ignore the whole stub (libSystem
#      included): the iPad's ld64 951.9 does. It is removed from the target lists;
#      nothing here builds for it, and every list also names arm64-ios.
#
# Usage: x11/tools/make-swift-sdk.sh [OUT_DIR]   (default ~/.cache/xios-sdks)
# Prints the SDK path on success.
#
# Compiling against it with the Linux toolchain: the resource dir must NOT
# contain `shims`, so that swiftc adds `-isystem <SDK>/usr/lib/swift/shims`
# (clang turns module map subdirectory search off for this SDK, and a
# `<resource>/shims` dir is then never found: "no such module 'SwiftShims'").
set -euo pipefail

VER=27.2
URL="https://github.com/xybp888/iOS-SDKs/releases/download/iOS$VER-SDKs/iPhoneOS$VER.sdk.zip"
SHA=5423a4ea3bf33a215380cd9bab1819df2ddd6a0c522b3afeb0b86647934f4349
OUT=${1:-$HOME/.cache/xios-sdks}
SDK=$OUT/iPhoneOS$VER.sdk
STAMP=$SDK/.xios-patched-2

if [ -e "$STAMP" ]; then echo "$SDK"; exit 0; fi
mkdir -p "$OUT"
ZIP=$OUT/iPhoneOS$VER.sdk.zip
if ! echo "$SHA  $ZIP" | sha256sum -c --status 2>/dev/null; then
  curl -fL --retry 3 -o "$ZIP.part" "$URL"
  echo "$SHA  $ZIP.part" | sha256sum -c --status || { echo "sha256 mismatch for $URL" >&2; exit 1; }
  mv "$ZIP.part" "$ZIP"
fi

# Extract into a fresh, separate directory; the zip is untrusted data.
TMP=$(mktemp -d "$OUT/.extract.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
unzip -q -d "$TMP" "$ZIP" -x '__MACOSX/*'
[ -d "$TMP/iPhoneOS$VER.sdk" ] || { echo "unexpected zip layout" >&2; exit 1; }

# 1. arm64 Swift interfaces
n=0
while IFS= read -r -d '' f; do
  d=${f%/*}
  [ -e "$d/arm64-apple-ios.swiftinterface" ] && continue
  sed -E 's/-target arm64e-apple-ios([0-9.]+)/-target arm64-apple-ios\1/; s/ -target-arch-variant arm64e[.a-z0-9]*//' \
    "$f" > "$d/arm64-apple-ios.swiftinterface"
  [ -e "$d/arm64e-apple-ios.swiftdoc" ] && cp "$d/arm64e-apple-ios.swiftdoc" "$d/arm64-apple-ios.swiftdoc"
  n=$((n + 1))
done < <(find "$TMP/iPhoneOS$VER.sdk" -name 'arm64e-apple-ios.swiftinterface' -print0)
echo "arm64 interfaces added: $n" >&2

# 2. @State macro -> property wrapper
UI=$TMP/iPhoneOS$VER.sdk/System/Library/Frameworks/SwiftUICore.framework/Modules/SwiftUICore.swiftmodule
for a in arm64 arm64e; do
  python3 -I - "$UI/$a-apple-ios.swiftinterface" <<'EOF'
import re, sys
p = sys.argv[1]
s = open(p).read()
pat = re.compile(r'^@attached\(accessor[^\n]*public macro State(?:<Value>)?\([^\n]*= #externalMacro\(\n'
                 r'\s*module: "SwiftUIMacros", type: "StateMacro"\n\)\n', re.M)
s, n = pat.subn('', s)
if n != 3:
    sys.exit(f"{p}: expected 3 State macros, removed {n}")
open(p, 'w').write(s)
EOF
done

# 3. arm64e.x1 out of the .tbd target lists (always the last item of a [ ... ] list)
find "$TMP/iPhoneOS$VER.sdk" -name '*.tbd' -print0 | xargs -0 sed -i 's/, arm64e\.x1-ios \]/ ]/'
if grep -rq 'arm64e\.x1' --include='*.tbd' "$TMP/iPhoneOS$VER.sdk"; then
  echo "arm64e.x1 left in a .tbd file" >&2; exit 1
fi

rm -rf "$SDK"
mv "$TMP/iPhoneOS$VER.sdk" "$SDK"
date -u +%FT%TZ > "$STAMP"
echo "$SDK"
