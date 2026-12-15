#!/bin/sh
# firefox-pkg-config.sh: Procursus's cross-pkg-config for the Firefox build (recipes/firefox.mk),
# with build_base's top include directory moved after the SDK's headers.
#
# Firefox builds against the iPhoneOS 27.2 SDK, and build_base/<prefix>/usr/include holds macOS
# libc headers copied there for the 16.4 SDK (AvailabilityInternal.h, sys/*, ...). GLib, GTK,
# Pango and DBus all report -I<that directory> in their cflags, so those headers shadowed the
# SDK's and broke every compile (guide 8.75). As -idirafter it is searched after the SDK: the
# SDK's headers win, and the ones only build_base has (libintl.h, ffi.h, ...) are still found.
# Subdirectories (-I.../include/glib-2.0, ...) are left alone.
#
# Needs BUILD_BASE, MEMO_PREFIX, MEMO_SUB_PREFIX, MEMO_ALT_PREFIX (as cross-pkg-config) and
# XIOS_CROSS_PKG_CONFIG, the path of cross-pkg-config.

inc="${BUILD_BASE}${MEMO_PREFIX}${MEMO_SUB_PREFIX}/include"
out=$("${XIOS_CROSS_PKG_CONFIG:?}" "$@") || exit $?
[ -n "$out" ] || exit 0
printf '%s\n' "$out" | sed -E -e "s#-I${inc}( |\$)#-idirafter ${inc}\1#g"
