#!/usr/bin/env bash
# check-device-libcxx.sh <device-ssh> <mach-o or dir>...
#
# Lists the libc++ symbols the given Mach-O files import (undefined `__ZNSt3__1...`/`__ZTV...`
# and friends) and asks the device's own /usr/lib/libc++.1.dylib, with dlsym, whether it exports
# each one. Prints the missing ones; exit status 1 if any are missing.
#
# Why: code compiled with newer private libc++ headers (cxx-modern-libcxx.mk) is held back by
# availability annotations for most runtime pieces, but not all: std::pmr compiles silently and
# then fails at load with "dyld: Symbol not found" (x11/docs/ios-wiki/c-and-cxx-libraries.md).
#
# The device helper is built from the C below, run as mobile from /var/jb/var/mobile/tmp, and
# deleted afterwards.
set -euo pipefail
dev=$1; shift
NM=${NM:-/home/pi/cctools/bin/aarch64-apple-darwin-nm}
CC=${CC_IOS:-/home/pi/cctools/bin/aarch64-apple-darwin-clang}
SDK=${SDK:-/home/pi/cctools/SDK/iPhoneOS.sdk}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

files=()
for p in "$@"; do
  if [ -d "$p" ]; then
    while IFS= read -r f; do files+=("$f"); done < <(find "$p" -type f)
  elif [ -f "$p" ]; then
    files+=("$p")
  else
    echo "no such file: $p" >&2; exit 2
  fi
done
: > "$work/syms"
for f in "${files[@]}"; do
  file -b "$f" | grep -q 'Mach-O' || continue
  # cctools nm doesn't name the source library: take imports that are themselves in std::__1
  # (functions, vtables, typeinfo, thunks) or in std (libc++abi), not other libraries'
  # functions that merely take std types as parameters.
  "$NM" -u "$f" 2>/dev/null \
    | grep -E '^_+Z(T[VIS]|Thn?[0-9]+_|Tv[0-9n_]+)?N?K?St3__1|^_+ZSt[0-9a-z]' >> "$work/syms" || true
done
sort -u "$work/syms" -o "$work/syms"
echo "libc++ imports: $(wc -l < "$work/syms") unique symbols in ${#files[@]} files"
[ -s "$work/syms" ] || exit 0

cat > "$work/chk.c" <<'C'
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
int main(void) {
  void *h = dlopen("/usr/lib/libc++.1.dylib", RTLD_NOW);
  void *a = dlopen("/usr/lib/libc++abi.dylib", RTLD_NOW);
  char line[4096]; int missing = 0;
  while (fgets(line, sizeof line, stdin)) {
    line[strcspn(line, "\n")] = 0;
    const char *n = line[0] == '_' ? line + 1 : line;  /* dlsym takes the C name */
    if (!dlsym(h, n) && !(a && dlsym(a, n))) { printf("MISSING %s\n", line); missing++; }
  }
  return missing ? 1 : 0;
}
C
"$CC" -arch arm64 -miphoneos-version-min=16.0 -isysroot "$SDK" "$work/chk.c" -o "$work/chk"
ldid -S "$work/chk"
d=/var/jb/var/mobile/tmp/check-libcxx-$$
ssh "$dev" "mkdir -p $d"
scp -q "$work/chk" "$dev:$d/chk"
ssh "$dev" "chown -R mobile $d; su mobile -c $d/chk; r=\$?; rm -rf $d; exit \$r" < "$work/syms" \
  && { echo "all present on the device"; exit 0; } || exit 1
