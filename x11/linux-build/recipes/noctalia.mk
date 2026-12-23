ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Noctalia v5, the desktop shell of the niri session (ROADMAP R29,
# x11/docs/handoff/niri-noctalia.md): a native C++23 Wayland client (layer-shell bar, dock,
# panels, launcher, notifications, lock screen) on EGL/GLES (ANGLE through the iosc EGL shim)
# with cairo/pango text. Audio through PipeWire/WirePlumber (module-xios).
#
# C++23 library features: built with WebKit's private libc++ 23 headers over the system
# libc++ dylib (cxx-modern-libcxx.mk, as kwin and btop are).
# Deployment target 16.3, for Noctalia alone (owner answer 9, 2026-12-09): std::format of
# floating point needs the iOS 16.3 libc++ (std::to_chars for floats); the control keeps the
# deb off older iOS (firmware >= 16.3). Availability checks stay on, so anything newer than
# 16.3 still fails at compile time; what 16.3 lacks (<print>'s terminal check, float
# std::from_chars) is replaced by port patch 0002. The C++20 time zone database (clock,
# calendar, time format) is libc++'s, from Xios's libc++experimental1 (-fexperimental-library,
# libcxx-experimental.mk); patch 0003, a localtime_r/TZ stand-in, was dropped in +ios7.
# Generic Linux calls come from xios-compat (FIX_STRATEGIES 8.79): socket flags/accept4,
# pipe2, memfd_create, force-included; inotify from libinotify-kqueue (owner answer 10).
# Darwin port: x11/ports/noctalia/patches (synced to build_patch/noctalia).
# Vendored Wuffs, Luau, fzy and Material Color Utilities are kept (system_libraries=false).
#
# Source: the GitHub tag archive, sha256 as fetched 2026-12-09.

SUBPROJECTS        += noctalia
NOCTALIA_VERSION   := 5.6.0
NOCTALIA_SHA256    := c2f0fcc30bae289ecc39ab495ae68120c5882902371cde14f4f08b8bf14210a1
DEB_NOCTALIA_V     ?= $(NOCTALIA_VERSION)+ios7
NOCTALIA_MIN       := -miphoneos-version-min=16.3
# Recursive (=): XIOS_COMPAT_INC is set in xios-compat.mk, parsed after this file.
NOCTALIA_INCLUDES   = -D_DARWIN_C_SOURCE -DNOCTALIA_SHELL_PATH=$(MEMO_PREFIX)/bin/sh -include $(XIOS_COMPAT_INC)/xios-socket.h \
	-include $(XIOS_COMPAT_INC)/xios-pipe2.h -include $(XIOS_COMPAT_INC)/xios-memfd.h

noctalia-setup: setup
	$(call GITHUB_ARCHIVE,noctalia-dev,noctalia,$(NOCTALIA_VERSION),v$(NOCTALIA_VERSION))
	$(call CHECKSUM_VERIFY,sha256,noctalia-$(NOCTALIA_VERSION).tar.gz,$(NOCTALIA_SHA256))
	$(call EXTRACT_TAR,noctalia-$(NOCTALIA_VERSION).tar.gz,noctalia-$(NOCTALIA_VERSION),noctalia)
	$(call DO_PATCH,noctalia,noctalia,-p1)
	rm -rf $(BUILD_WORK)/noctalia/build
	mkdir -p $(BUILD_WORK)/noctalia/build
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
		"pkg-config = '$(BUILD_TOOLS)/cross-pkg-config'" > $(BUILD_WORK)/noctalia/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/noctalia/.build_complete),)
noctalia:
	@echo "Using previously built noctalia."
else
noctalia: noctalia-setup xios-egl-shim $(WEBKIT_LIBCXX_DIR)/.complete xios-compat epoll-shim wayland wayland-protocols \
		xios-glue libxkbcommon cairo pango glib2.0 fontconfig freetype harfbuzz librsvg libwebp \
		libsndfile curl libxml2 libical libsecret libsodium polkit openpam sdbus-cpp \
		libqalculate md4c nlohmann-json tomlplusplus stb libjxl pipewire wireplumber libiosexec \
		libinotify-kqueue libcxx-experimental
	cd $(BUILD_WORK)/noctalia/build && \
	IPHONEOS_DEPLOYMENT_TARGET=16.3 \
	CFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(NOCTALIA_MIN),$(CFLAGS)) $(NOCTALIA_INCLUDES)" \
	CXXFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(NOCTALIA_MIN),$(CXXFLAGS)) $(NOCTALIA_INCLUDES) -fexperimental-library" \
	CPPFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(NOCTALIA_MIN),$(CPPFLAGS))" \
	LDFLAGS="$(subst $(PLATFORM_VERSION_MIN),$(NOCTALIA_MIN),$(LDFLAGS)) -fexperimental-library" \
	meson \
		--cross-file cross.txt \
		--buildtype=release \
		-Dtests=disabled \
		-Djemalloc=disabled \
		-Dnative_optimizations=false \
		-Dsystem_libraries=false \
		..
	+ninja -C $(BUILD_WORK)/noctalia/build
	+DESTDIR="$(BUILD_STAGE)/noctalia" ninja -C $(BUILD_WORK)/noctalia/build install
	$(call AFTER_BUILD)
endif

noctalia-package: noctalia-stage
	rm -rf $(BUILD_DIST)/noctalia
	mkdir -p $(BUILD_DIST)/noctalia
	cp -a $(BUILD_STAGE)/noctalia/. $(BUILD_DIST)/noctalia/
	# Xios defaults (power actions end the desktop, no DDC), merged under the user's config.
	install -Dm 0644 $(XIOS_X11_DIR)/linux-build/noctalia-config/50-xios.toml \
		$(BUILD_DIST)/noctalia$(MEMO_PREFIX)/etc/xdg/noctalia/50-xios.toml
	# The shell creates the EGL display (ANGLE through the iosc shim): GPU client
	# entitlements, not general.xml (FIX_STRATEGIES 8.72). SIGN signs every Mach-O the same
	# way, which is fine for noctalia-pam-helper too (no extra rights).
	$(call SIGN,noctalia,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,noctalia,DEB_NOCTALIA_V)
	rm -rf $(BUILD_DIST)/noctalia

.PHONY: noctalia noctalia-package
