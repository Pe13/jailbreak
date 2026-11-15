#!/bin/bash
# Cross-build and sign audio-probe against the staged PortAudio. Usage: build.sh [outdir]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE}
B=/home/pi/repos/Procursus-roothide/build_stage/iphoneos-arm64-rootless/1900/portaudio/var/jb/usr
/home/pi/cctools/bin/aarch64-apple-darwin-clang -arch arm64 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk \
  -miphoneos-version-min=16.0 -O2 -I"$B/include" -L"$B/lib" "$HERE/audio-probe.c" -o "$OUT/audio-probe" \
  -lportaudio -Wl,-rpath,/var/jb/usr/lib
ldid -S "$OUT/audio-probe"
echo "built $OUT/audio-probe"
