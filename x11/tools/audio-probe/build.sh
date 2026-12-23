#!/bin/bash
# Cross-build and sign audio-probe (against the staged PortAudio) and rio (direct RemoteIO,
# signed with the audio entitlements). Usage: build.sh [outdir]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE}
B=${XIOS_PROCURSUS:-/home/pi/repos/Procursus-roothide}/build_stage/iphoneos-arm64-rootless/1900/portaudio/var/jb/usr
CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
SDK="-arch arm64 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 -O2"
$CC $SDK -I"$B/include" -L"$B/lib" "$HERE/audio-probe.c" -o "$OUT/audio-probe" -lportaudio -Wl,-rpath,/var/jb/usr/lib
ldid -S "$OUT/audio-probe"
$CC $SDK "$HERE/rio.m" -o "$OUT/rio" -framework AVFoundation -framework AudioToolbox -framework Foundation
ldid -S"$HERE/../../linux-build/audio/audio.xml" "$OUT/rio"
echo "built $OUT/audio-probe and $OUT/rio"
