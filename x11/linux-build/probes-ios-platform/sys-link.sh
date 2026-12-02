#!/bin/bash
# sys-link: build probe for linking-and-dyld.md, run on the HOST (nothing runs on the device).
# Sources are written into a scratch dir (argument 1, default: a mktemp dir) and linked with
# the cctools ld64 (aarch64-apple-darwin-clang, SDK iPhoneOS.sdk 16.x), and, for the contrast the
# page draws, with GNU ld and lld on Linux.
#   usage: bash sys-link.sh [scratchdir]
# Cases:
#   1  main -> libB -> libA : main calls fb (in B) and fa (in A) and links only -lB
#   2  the same with -Wl,-undefined,dynamic_lookup
#   3  libB built WITHOUT -lA (a shared library with an undefined symbol)
#   4  libB with -Wl,-reexport-lA
#   5  __attribute__((alias)) ; 6 -Wl,--version-script ; 7 host objdump on a Mach-O file
#   8  the same cases 1 and 3 with GNU ld and lld on Linux
set -u
W=${1:-$(mktemp -d)}
mkdir -p "$W" && cd "$W"
CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
SDK=/home/pi/cctools/SDK/iPhoneOS.sdk
F="-arch arm64 -miphoneos-version-min=16.0 -isysroot $SDK -O0"
cat > a.c <<'X'
int fa(void) { return 1; }
X
cat > b.c <<'X'
int fa(void);
int fb(void) { return fa() + 10; }
X
cat > m.c <<'X'
int fa(void); int fb(void);
int main(void) { return fb() + fa(); }
X
cat > m2.c <<'X'
int fb(void);
int main(void) { return fb(); }
X
cat > alias.c <<'X'
int real(void) { return 1; }
int other(void) __attribute__((alias("real")));
X
cat > vs.map <<'X'
{ global: real; local: *; };
X
$CC $F -dynamiclib a.c -o libA.dylib -install_name @rpath/libA.dylib || exit 1
echo "== 1: main links only libB; libB links libA (main calls fa and fb)"
$CC $F -dynamiclib b.c -o libB.dylib -L. -lA -install_name @rpath/libB.dylib && echo "libB (with -lA) linked"
$CC $F m.c -o m1 -L. -lB -Wl,-rpath,@loader_path 2>&1 | head -5; echo "ld64 exit status: ${PIPESTATUS[0]}"
echo "-- main that only calls fb (no direct use of fa), links only -lB"
$CC $F m2.c -o m1b -L. -lB -Wl,-rpath,@loader_path 2>&1 | head -5; echo "ld64 exit status: ${PIPESTATUS[0]}"
echo "== 2: same as 1 with -Wl,-undefined,dynamic_lookup"
$CC $F m.c -o m2 -L. -lB -Wl,-rpath,@loader_path -Wl,-undefined,dynamic_lookup 2>&1 | head -5; echo "ld64 exit status: ${PIPESTATUS[0]}"
echo "== 3: libB without -lA: a dylib with an undefined symbol"
$CC $F -dynamiclib b.c -o libB_noA.dylib -install_name @rpath/libB.dylib 2>&1 | head -5; echo "ld64 exit status: ${PIPESTATUS[0]}"
$CC $F -dynamiclib b.c -o libB_dl.dylib -undefined dynamic_lookup -install_name @rpath/libB.dylib 2>&1 | head -5; echo "(with -undefined dynamic_lookup) exit status: ${PIPESTATUS[0]}"
echo "== 4: libB with -Wl,-reexport-lA, then main links only -lB"
$CC $F -dynamiclib b.c -o libB_re.dylib -L. -Wl,-reexport-lA -install_name @rpath/libB.dylib && mkdir -p re && cp libB_re.dylib re/libB.dylib && cp libA.dylib re/
$CC $F m.c -o m4 -Lre -lB -Wl,-rpath,@loader_path/re 2>&1 | head -5; echo "ld64 exit status: ${PIPESTATUS[0]}"
echo "== 5: ELF-style alias"
$CC $F -dynamiclib alias.c -o alias.dylib 2>&1 | head -4
echo "== 6: --version-script"
$CC $F -dynamiclib a.c -o vs.dylib -Wl,--version-script=vs.map 2>&1 | head -4
echo "== 7: host objdump / llvm-objdump on a Mach-O arm64 dylib"
objdump -d libA.dylib 2>&1 | head -3
llvm-objdump -d libA.dylib 2>&1 | head -4
/home/pi/cctools/bin/aarch64-apple-darwin-otool -L libA.dylib | head -2
echo "== 8: GNU ld and lld on Linux, same shape"
gcc -shared -fPIC a.c -o liba.so
echo "-- libb.so without -la (shared lib with undefined symbol):"
gcc -shared -fPIC b.c -o libb.so 2>&1 | head -3; echo "exit status: ${PIPESTATUS[0]}"
gcc -shared -fPIC b.c -o libb_la.so -L. -la -Wl,-rpath,'$ORIGIN'
echo "-- GNU ld (bfd), executable using fa and fb, linking only -lb:"
gcc -fuse-ld=bfd m.c -o mg -L. -lb_la -Wl,-rpath,'$ORIGIN' 2>&1 | head -4
gcc -fuse-ld=bfd m.c -o mg -L. -l:libb_la.so -Wl,-rpath,'$ORIGIN' 2>&1 | head -4; echo "exit status: ${PIPESTATUS[0]}"
echo "-- GNU ld (bfd), executable calling only fb:"
gcc -fuse-ld=bfd m2.c -o mg2 -L. -l:libb_la.so -Wl,-rpath,'$ORIGIN' 2>&1 | head -4; echo "exit status: ${PIPESTATUS[0]}"
echo "-- lld, executable using fa and fb:"
clang -fuse-ld=lld m.c -o ml -L. -l:libb_la.so -Wl,-rpath,'$ORIGIN' 2>&1 | head -4; echo "exit status: ${PIPESTATUS[0]}"
echo "-- lld, shared library with undefined symbol:"
clang -fuse-ld=lld -shared -fPIC b.c -o libb_lld.so 2>&1 | head -3; echo "exit status: ${PIPESTATUS[0]}"
