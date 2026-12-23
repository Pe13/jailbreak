#!/bin/bash
# Incremental Mixxx dev loop: take the ios-desktop branch from the owner's checkout, build with ninja,
# install into the recipe's stage and package. `make mixxx-package` alone is not enough: it repackages the
# stage, and the recipe's install step is skipped once .build_complete exists (see ROADMAP R20).
# Bump DEB_MIXXX_V in x11/linux-build/recipes/mixxx.mk (and sync it) before installing on the iPad.
set -e
cd "${XIOS_PROCURSUS:-/home/pi/repos/Procursus-roothide}"
W=build_work/iphoneos-arm64-rootless/1900/mixxx
git -C $W fetch -q "${MIXXX_REPO:-$HOME/repos/mixxx}" ios-desktop && git -C $W reset -q --hard FETCH_HEAD
ninja -C $W/build mixxx
DESTDIR=${XIOS_PROCURSUS:-/home/pi/repos/Procursus-roothide}/build_stage/iphoneos-arm64-rootless/1900/mixxx ninja -C $W/build install > /dev/null
make mixxx-package > /dev/null 2>&1
ls build_dist/iphoneos-arm64-rootless/1900/mixxx | tail -1
