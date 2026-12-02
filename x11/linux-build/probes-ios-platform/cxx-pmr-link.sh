#!/usr/bin/env bash
# cxx-pmr-link: where a program that uses std::pmr fails, by SDK, when compiled with newer
# libc++ headers (the private libc++ 23 headers of cxx-modern-libcxx.mk). The device's libc++
# lacks std::pmr (cxx-runtime-symbols-results-2026-12-02.txt). Host build probe.
set -u
W=/home/pi/repos/Procursus-roothide/build_tools/webkit-libcxx-23.1.4/bin/cxx
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
printf '#include <memory_resource>\n#include <vector>\nint main(){ std::pmr::vector<int> v{1,2,3}; return (int)v.size(); }\n' > "$d/p.cpp"
for sdk in /home/pi/cctools/SDK/iPhoneOS.sdk /home/pi/xios-toolchains/swift-6.4.3/sdk/iPhoneOS27.2.sdk; do
  echo "== libc++ 23 headers, link against $(basename "$sdk")"
  PATH=/home/pi/cctools/bin:$PATH "$W" -arch arm64 -miphoneos-version-min=16.0 -isysroot "$sdk" -std=c++20 "$d/p.cpp" -o "$d/p" 2>&1 | grep -E "error|not found|pmr" | head -3
  [ -f "$d/p" ] && echo "  linked" || echo "  link failed"
  rm -f "$d/p"
done
