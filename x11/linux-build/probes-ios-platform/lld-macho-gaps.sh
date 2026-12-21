#!/usr/bin/env bash
# lld-macho-gaps.sh (host build probe): what each Mach-O linker on the build host does with an
# iOS link, -stack_size and -r. Usage: lld-macho-gaps.sh [scratch dir]
#   cctools ld64           aarch64-apple-darwin-ld (cctools-port)
#   upstream ld64.lld      the host's LLVM (ld64.lld)
#   Apple fork ld64.lld    the Swift toolchain's ($XIOS_SWIFT_TOOLCHAIN/usr/bin/ld64.lld)
# For each: link a program with -Wl,-stack_size,0x800000 and print LC_MAIN's stacksize (0 means
# iOS's default, about 1 MiB), then try a relocatable link (-r) of two objects.
set -u
T=${1:-$(mktemp -d)}; mkdir -p "$T"; cd "$T" || exit 1
SDK=${SDK:-$HOME/cctools/SDK/iPhoneOS.sdk}
SWIFT=${XIOS_SWIFT_TOOLCHAIN:-$HOME/xios-toolchains/swift-6.4.3}
CC="clang -target arm64-apple-ios16.0 -isysroot $SDK"
printf 'int main(void){return 0;}\n' > m.c; printf 'int a(void){return 1;}\n' > a.c; printf 'int b(void){return 2;}\n' > b.c
$CC -c m.c a.c b.c || exit 1
echo "host: $(clang --version | head -1); $(aarch64-apple-darwin-ld -v 2>&1 | grep -o 'PROJECT:ld64-[0-9.]*'); $(ld64.lld --version 2>&1 | head -1)"
for l in "cctools-ld64:$(command -v aarch64-apple-darwin-ld)" "upstream-ld64.lld:$(command -v ld64.lld)" "apple-fork-ld64.lld:$SWIFT/usr/bin/ld64.lld"; do
	name=${l%%:*} ld=${l#*:}
	echo "== $name ($ld)"
	# clang passes lld's flags (-platform_version ...) only for -fuse-ld=lld; --ld-path picks the binary
	case $name in *lld*) use="-fuse-ld=lld --ld-path=$ld" ;; *) use="-fuse-ld=$ld" ;; esac
	if ! "$ld" --version >/dev/null 2>&1 && ! "$ld" -v >/dev/null 2>&1; then echo "  does not start: $("$ld" --version 2>&1 | head -1)"; continue; fi
	out=$($CC $use -Wl,-stack_size,0x800000 m.o -o m-$name 2>&1); rc=$?
	echo "  link with -stack_size 0x800000: rc=$rc ${out:+| $(echo "$out" | head -2 | tr '\n' ' ')}"
	[ $rc = 0 ] && echo "  LC_MAIN $(aarch64-apple-darwin-otool -l m-$name | grep -A3 LC_MAIN | grep -o 'stacksize [0-9]*')"
	out=$($CC $use -r a.o b.o -o r-$name.o 2>&1); rc=$?
	echo "  -r: rc=$rc ${out:+| $(echo "$out" | head -2 | tr '\n' ' ')}"
	[ $rc = 0 ] && echo "  symbols: $(aarch64-apple-darwin-nm r-$name.o | awk '{print $3}' | tr '\n' ' ')"
done
