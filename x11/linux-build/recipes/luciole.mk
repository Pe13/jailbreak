ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Luciole, the Noctalia project's file manager (owner request 2026-12-09, question 21;
# x11/docs/handoff/niri-noctalia.md, "Session 7"): C++23 on Noctalia's own UI library (lib/,
# Wayland + EGL/GLES through the iosc shim, cairo/pango text), file access through GLib/GIO.
#
# Built like Noctalia: WebKit's private libc++ 23 headers over the system libc++ dylib, and
# deployment target 16.3 (std::format of floats needs the iOS 16.3 libc++; owner answer 9 for
# Noctalia, applied to Luciole by the owner's 2026-12-09 request); the control keeps the deb off
# older iOS (firmware >= 16.3). lib/ takes Noctalia's lib/ fixes (port patches 0001-0006 there).
# xios-compat headers force-included as for Noctalia (FIX_STRATEGIES 8.79); inotify from
# libinotify-kqueue. Off on iOS (port options): the POSIX.1e ACL editor (libacl; Darwin's ACL
# model differs) and UDisks2 (no such service). -Dwerror=false: upstream builds with -Werror
# against GCC only, and new clang warnings must not stop a release build.
# Darwin port: x11/ports/luciole/patches (synced to build_patch/luciole).
#
# Source: the GitHub tag archive, sha256 as fetched 2026-12-09.

SUBPROJECTS        += luciole
LUCIOLE_VERSION    := 1.1.0
LUCIOLE_SHA256     := cb87975e25f1e5108dafbd5671acc1618e33c511744c042815edefa1956665cb
DEB_LUCIOLE_V      ?= $(LUCIOLE_VERSION)+ios4
LUCIOLE_MIN        := -miphoneos-version-min=16.3
# Recursive (=): XIOS_COMPAT_INC is set in xios-compat.mk, parsed after this file.
LUCIOLE_INCLUDES    = -D_DARWIN_C_SOURCE -include $(XIOS_COMPAT_INC)/xios-socket.h \
	-include $(XIOS_COMPAT_INC)/xios-pipe2.h -include $(XIOS_COMPAT_INC)/xios-memfd.h

luciole-setup: setup
	$(call GITHUB_ARCHIVE,noctalia-dev,luciole,$(LUCIOLE_VERSION),v$(LUCIOLE_VERSION))
	$(call CHECKSUM_VERIFY,sha256,luciole-$(LUCIOLE_VERSION).tar.gz,$(LUCIOLE_SHA256))
	$(call EXTRACT_TAR,luciole-$(LUCIOLE_VERSION).tar.gz,luciole-$(LUCIOLE_VERSION),luciole)
	$(call DO_PATCH,luciole,luciole,-p1)
	rm -rf $(BUILD_WORK)/luciole/build
	mkdir -p $(BUILD_WORK)/luciole/build
	printf '%s\n' \
		"[host_machine]" \
		"system = 'darwin'" \
		"cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'" \
		"cpu = '$(MEMO_ARCH)'" \
		"endian = 'little'" \
		"[properties]" \
		"root = '$(BUILD_BASE)'" \
		"needs_exe_wrapper = true" \
		"[built-in options]" \
		"prefix = '$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'" \
		"sysconfdir = '$(MEMO_PREFIX)/etc'" \
		"localstatedir = '$(MEMO_PREFIX)/var'" \
		"[binaries]" \
		"c = '$(CC)'" \
		"cpp = '$(WEBKIT_LIBCXX_DIR)/bin/cxx'" \
		"pkg-config = '$(BUILD_TOOLS)/cross-pkg-config'" > $(BUILD_WORK)/luciole/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/luciole/.build_complete),)
luciole:
	@echo "Using previously built luciole."
else
luciole: luciole-setup $(WEBKIT_LIBCXX_DIR)/.complete xios-compat epoll-shim wayland wayland-protocols \
		xios-glue libxkbcommon cairo pango glib2.0 fontconfig freetype harfbuzz librsvg libwebp \
		curl libxml2 gdk-pixbuf libpng16 libarchive xz nlohmann-json tomlplusplus stb libjxl \
		libinotify-kqueue
	cd $(BUILD_WORK)/luciole/build && \
	IPHONEOS_DEPLOYMENT_TARGET=16.3 \
	CFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(LUCIOLE_MIN),$(CFLAGS)) $(LUCIOLE_INCLUDES)" \
	CXXFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(LUCIOLE_MIN),$(CXXFLAGS)) $(LUCIOLE_INCLUDES)" \
	CPPFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(LUCIOLE_MIN),$(CPPFLAGS))" \
	LDFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(LUCIOLE_MIN),$(LDFLAGS))" \
	meson \
		--cross-file cross.txt \
		--buildtype=release \
		-Dwerror=false \
		-Dtests=disabled \
		-Dnative_optimizations=false \
		-Dbuild_revision=v$(LUCIOLE_VERSION) \
		-Dposix_acl=false \
		-Dudisks=false \
		..
	+ninja -C $(BUILD_WORK)/luciole/build
	+DESTDIR="$(BUILD_STAGE)/luciole" ninja -C $(BUILD_WORK)/luciole/build install
	$(call AFTER_BUILD)
endif

luciole-package: luciole-stage
	rm -rf $(BUILD_DIST)/luciole
	mkdir -p $(BUILD_DIST)/luciole
	cp -a $(BUILD_STAGE)/luciole/. $(BUILD_DIST)/luciole/
	# Creates an EGL display (ANGLE through the iosc shim): GPU client entitlements, as
	# Noctalia (FIX_STRATEGIES 8.72).
	$(call SIGN,luciole,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,luciole,DEB_LUCIOLE_V)
	rm -rf $(BUILD_DIST)/luciole

.PHONY: luciole luciole-package
