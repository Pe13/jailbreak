#!/bin/bash
# libc-headers-checks: build probes (no device needed) for whether the SDK headers declare
# kIOMainPortDefault / kIOMasterPortDefault, locale_t+newlocale via <locale.h> vs <xlocale.h>,
# <uchar.h>, sem_init, against both SDKs. Output saved in libc-symbols-results-2026-12-02.txt.
# Run: bash libc-headers-checks.sh   (writes scratch files under $TMPDIR or /tmp)
CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
W=$(mktemp -d)
printf '#include <IOKit/IOKitLib.h>\nmach_port_t a(void){return kIOMainPortDefault;}\n' > $W/io.c
printf '#include <IOKit/IOKitLib.h>\nmach_port_t a(void){return kIOMasterPortDefault;}\n' > $W/io2.c
printf '#include <locale.h>\nlocale_t f(void){ locale_t l = newlocale(LC_ALL_MASK,"C",0); uselocale(l); freelocale(l); return l; }\n' > $W/loc.c
printf '#include <xlocale.h>\nlocale_t f(void){ locale_t l = newlocale(LC_ALL_MASK,"C",0); uselocale(l); freelocale(l); return l; }\n' > $W/loc2.c
printf '#include <uchar.h>\n' > $W/uc.c
printf '#include <semaphore.h>\nint f(sem_t*s){return sem_init(s,0,1);}\n' > $W/sem.c
printf '#include <cuchar>\n#include <uchar.h>\nsize_t f(char32_t*c,const char*s,mbstate_t*m){return std::mbrtoc32(c,s,1,m);}\n' > $W/uc3.cpp
for S in /home/pi/cctools/SDK/iPhoneOS.sdk /home/pi/xios-toolchains/swift-6.4.3/sdk/iPhoneOS27.2.sdk; do
  echo "=== $(basename $S)"
  for f in io.c io2.c loc.c loc2.c uc.c sem.c; do echo "-- $f"
    $CC -arch arm64 -miphoneos-version-min=16.0 -isysroot $S -c $W/$f -o /dev/null 2>&1 | grep -E "error|warning" | head -3; done
  echo "-- uc3.cpp"; ${CC%clang}clang++ -std=c++20 -arch arm64 -miphoneos-version-min=16.0 -isysroot $S -c $W/uc3.cpp -o /dev/null 2>&1 | grep -E "error" | head -3
done
rm -rf $W
