ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# WirePlumber, the PipeWire session manager, for the niri + Noctalia session (ROADMAP R29,
# x11/docs/handoff/niri-noctalia.md). It configures and links the nodes PipeWire creates
# (module-xios's "xios" sink and "xios_mic" source among them) and is what Noctalia's audio
# widgets talk to (libwireplumber-0.5).
#
# Lua: the system lua5.4 (Xios recipe override with lua5.4.pc), not the bundled subproject.
# Darwin port: x11/ports/wireplumber/patches (synced to build_patch/wireplumber).
# Off: systemd, elogind, GObject introspection, docs, tests. 50-xios.conf
# (linux-build/audio/wireplumber-config) turns off the device monitors the iPad has no
# backend for (ALSA, BlueZ, V4L2, libcamera); the iPad's audio is module-xios in PipeWire.
#
# Source: the GitLab tag archive, sha256 as fetched 2026-12-08.

SUBPROJECTS          += wireplumber
WIREPLUMBER_VERSION  := 0.5.20
WIREPLUMBER_SHA256   := 60382562b4968713d04d314c914db3b2f95f2151e7ca19635b4dd4eddd538cc4
DEB_WIREPLUMBER_V    ?= $(WIREPLUMBER_VERSION)+ios2
WIREPLUMBER_API      := 0.5

wireplumber-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://gitlab.freedesktop.org/pipewire/wireplumber/-/archive/$(WIREPLUMBER_VERSION)/wireplumber-$(WIREPLUMBER_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,wireplumber-$(WIREPLUMBER_VERSION).tar.gz,$(WIREPLUMBER_SHA256))
	$(call EXTRACT_TAR,wireplumber-$(WIREPLUMBER_VERSION).tar.gz,wireplumber-$(WIREPLUMBER_VERSION),wireplumber)
	$(call DO_PATCH,wireplumber,wireplumber,-p1)
	rm -rf $(BUILD_WORK)/wireplumber/build
	mkdir -p $(BUILD_WORK)/wireplumber/build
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
		"cpp = '$(CXX)'" \
		"pkg-config = '$(BUILD_TOOLS)/cross-pkg-config'" > $(BUILD_WORK)/wireplumber/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/wireplumber/.build_complete),)
wireplumber:
	@echo "Using previously built wireplumber."
else
wireplumber: wireplumber-setup pipewire lua5.4 glib2.0 libgtkintl
	cd $(BUILD_WORK)/wireplumber/build && \
	CFLAGS="$(CFLAGS) -D_DARWIN_C_SOURCE" \
	meson \
		--cross-file cross.txt \
		--buildtype=release \
		-Dsystem-lua=true \
		-Dsystem-lua-version=5.4 \
		-Dintrospection=disabled \
		-Ddoc=disabled \
		-Delogind=disabled \
		-Dsystemd=disabled \
		-Dsystemd-system-service=false \
		-Dsystemd-user-service=false \
		-Dtests=false \
		-Ddbus-tests=false \
		..
	+ninja -C $(BUILD_WORK)/wireplumber/build
	+DESTDIR="$(BUILD_STAGE)/wireplumber" ninja -C $(BUILD_WORK)/wireplumber/build install
	mkdir -p $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/wireplumber/wireplumber.conf.d
	cp -f $(XIOS_X11_DIR)/linux-build/audio/wireplumber-config/50-xios.conf \
		$(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/wireplumber/wireplumber.conf.d/
	$(call AFTER_BUILD,copy)
endif

wireplumber-package: wireplumber-stage
	rm -rf $(BUILD_DIST)/{wireplumber,libwireplumber-$(WIREPLUMBER_API)-0,libwireplumber-$(WIREPLUMBER_API)-dev}
	mkdir -p $(BUILD_DIST)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,lib,share} \
		$(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib/pkgconfig,include}

	# wireplumber: daemon, wpctl/wpexec, modules, Lua scripts and configuration.
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/. \
		$(BUILD_DIST)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/wireplumber-$(WIREPLUMBER_API) \
		$(BUILD_DIST)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/wireplumber \
		$(BUILD_DIST)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/

	# libwireplumber-0.5-0 and -dev.
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libwireplumber-$(WIREPLUMBER_API).*dylib \
		$(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libwireplumber-$(WIREPLUMBER_API).dylib
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libwireplumber-$(WIREPLUMBER_API).dylib \
		$(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/wireplumber-$(WIREPLUMBER_API).pc \
		$(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/
	cp -a $(BUILD_STAGE)/wireplumber/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/wireplumber-$(WIREPLUMBER_API) \
		$(BUILD_DIST)/libwireplumber-$(WIREPLUMBER_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/

	$(call SIGN,wireplumber,general.xml)
	$(call SIGN,libwireplumber-$(WIREPLUMBER_API)-0,general.xml)

	$(call PACK,wireplumber,DEB_WIREPLUMBER_V)
	$(call PACK,libwireplumber-$(WIREPLUMBER_API)-0,DEB_WIREPLUMBER_V)
	$(call PACK,libwireplumber-$(WIREPLUMBER_API)-dev,DEB_WIREPLUMBER_V)

	rm -rf $(BUILD_DIST)/{wireplumber,libwireplumber-$(WIREPLUMBER_API)-0,libwireplumber-$(WIREPLUMBER_API)-dev}

.PHONY: wireplumber wireplumber-package
