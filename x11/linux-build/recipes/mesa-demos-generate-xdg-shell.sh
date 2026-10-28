#!/usr/bin/env bash
# Generate xdg-shell protocol glue for mesa-demos' EGLUT Wayland backend.
set -euo pipefail
if [ -r "${XIOS_TARGET_ENV:-/work/target-env.sh}" ]; then
  . "$XIOS_TARGET_ENV"
fi

tree="${1:?usage: mesa-demos-generate-xdg-shell.sh <mesa-demos tree>}"
root="$tree/src/egl/eglut"

scanner=""
for candidate in \
  "$(command -v wayland-scanner 2>/dev/null || true)" \
  "${XIOS_BUILD_WORK:-}/wayland/native-root/bin/wayland-scanner" \
  "${BUILD_WORK:-}/wayland/native-root/bin/wayland-scanner" \
  "${XIOS_SYSROOT:-}/usr/bin/wayland-scanner"; do
  if [ -n "$candidate" ] && [ -x "$candidate" ]; then
    scanner="$candidate"
    break
  fi
done

xml=""
for candidate in \
  "${BUILD_BASE:-}/var/jb/usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml" \
  /usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml \
  "${XIOS_SYSROOT:-}/usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml" \
  "${BUILD_STAGE:-}/wayland-protocols/var/jb/usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml" \
  "${XIOS_BUILD_STAGE:-}/wayland-protocols${XIOS_PREFIX:-}/usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml" \
  "${BUILD_WORK:-}/wayland-protocols/stable/xdg-shell/xdg-shell.xml"; do
  if [ -n "$candidate" ] && [ -f "$candidate" ]; then
    xml="$candidate"
    break
  fi
done

[ -n "$scanner" ] || { echo "mesa-demos: missing wayland-scanner" >&2; exit 1; }
[ -n "$xml" ] || { echo "mesa-demos: missing xdg-shell.xml" >&2; exit 1; }

"$scanner" client-header "$xml" "$root/xdg-shell-client-protocol.h"
if ! "$scanner" private-code "$xml" "$root/xdg-shell-protocol.c"; then
  "$scanner" code "$xml" "$root/xdg-shell-protocol.c"
fi
