#!/bin/sh
# Run from the directory holding A/ B/ libsysins.dylib main-rpath main-norpath main-rpath-gpu.
P=$PWD
t() { echo "-- $*"; "$@"; echo "   exit $?"; }
echo "== no DYLD_* at all"
t ./main-rpath
t ./main-norpath
echo "== DYLD_LIBRARY_PATH"
DYLD_LIBRARY_PATH=$P/B t ./main-rpath          # rpath says A; does the env var win?
DYLD_LIBRARY_PATH=$P/A t ./main-norpath        # no rpath: found only through the env var
DYLD_LIBRARY_PATH=$P/B t ./main-norpath
echo "== DYLD_INSERT_LIBRARIES"
DYLD_INSERT_LIBRARIES=$P/libsysins.dylib t ./main-rpath
echo "== GPU-entitled signature (as the desktops' binaries are)"
DYLD_LIBRARY_PATH=$P/B t ./main-rpath-gpu
DYLD_INSERT_LIBRARIES=$P/libsysins.dylib t ./main-rpath-gpu
DYLD_LIBRARY_PATH=$P/A t ./main-norpath-gpu
