#!/usr/bin/env bash
# Prints the versions of the host tools that build packages, on one line:
#   clang=23.1.5 ld64=955.13 ld64-llvm=23.1.5 ios-sdk=16.4 meson=1.12.1 cmake=... ...
# Procursus's AFTER_BUILD writes it into build_work/<pkg>/.build_complete after a successful
# compile, and PACK copies it into the deb as the control field Xios-Toolchain
# (procursus-common-edits.py, patch_toolchain_stamp). `bin/agent-inspect toolchain` reads both.
# It lists every tool, used by the package or not; a tool that isn't installed is left out.
# ios-sdk is what the SDK calls itself: theos's iPhoneOS16.5.sdk says 16.4.
cd / || exit 1 # a rust-toolchain or go.mod file in the build tree must not change the answer
swift=${XIOS_SWIFT_TOOLCHAIN:-$HOME/xios-toolchains/swift-6.4.3}/.xios-toolchain
ld=$(aarch64-apple-darwin-ld -v 2>&1)
first() { grep -oE '[0-9]+(\.[0-9]+)+' | head -n1; }
add() { [ -z "$2" ] || out+="${out:+ }$1=$2"; }
out=
# Upstream LLVM's clang is recorded as its version; another vendor's with a prefix, because
# version numbers don't compare across them (Apple's swiftlang fork says 21.0.0, Xcode's clang
# 17.0.0): clang=swift-21.0.0, clang=apple-17.0.0.
cv=$(aarch64-apple-darwin-clang --version 2>/dev/null | head -n1)
case $cv in
*swiftlang*|*apple/llvm-project*|*swift-*) cvendor=swift- ;;
"Apple clang"*) cvendor=apple- ;;
*) cvendor= ;;
esac
cnum=$(first <<<"$cv")
add clang "${cnum:+$cvendor$cnum}"
add ld64 "$(sed -n 's/.*PROJECT:ld64-//p' <<<"$ld")"
add ld64-llvm "$(sed -n 's/^LTO support using: LLVM version \([0-9.]*\).*/\1/p' <<<"$ld")"
add ios-sdk "$(sed -n 's/.*"Version":"\([0-9.]*\)".*/\1/p' "${TARGET_SYSROOT:-$HOME/cctools/SDK/iPhoneOS.sdk}/SDKSettings.json" 2>/dev/null)"
add meson "$(meson --version 2>/dev/null | first)"
add cmake "$(cmake --version 2>/dev/null | first)"
add python "$(python3 --version 2>/dev/null | first)"
add rust "$(rustc --version 2>/dev/null | first)"
add go "$(go version 2>/dev/null | first)"
add swift "$(sed -n 's/^swift-\([0-9.]*\).*/\1/p' "$swift" 2>/dev/null)"
add swift-sdk "$(sed -n 's/.* sdk-\([0-9.]*\).*/\1/p' "$swift" 2>/dev/null)"
printf '%s\n' "$out"
