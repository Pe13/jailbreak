ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libnm, NetworkManager's client library, alone: for the Wi-Fi clients of KDE
# (networkmanager-qt, plasma-nm) and GNOME (gnome-shell Quick Settings, via the NM-1.0
# typelib) on the iPad. Nothing here talks to the network: org.freedesktop.NetworkManager on
# the desktop's bus is xios-nm-bridge (xios-session-stubs), which maps it to iOS Wi-Fi.
# The daemon, nmcli/nmtui and the data files are not built (they need Linux's network
# stack). Port: x11/ports/networkmanager/patches (meson option libnm_only, Linux UAPI
# headers for constants, no udev, Darwin libc names); docs/handoff/niri-noctalia.md,
# Session 12.
#
# Introspection is off in the cross build (the scanner can't run here); NM-1.0.gir and
# NM-1.0.typelib are scanned on the iPad from libnm-dev by gir-data/regen.sh, pinned by
# gir-data/SHA256SUMS, and packaged here (libnm-dev, gir1.2-nm-1.0). Rerun regen.sh when
# libnm's API changes.
#
# Source: the GitLab tag archive, sha256 as fetched 2026-12-10.

SUBPROJECTS            += networkmanager
NETWORKMANAGER_VERSION := 1.58.1
NETWORKMANAGER_SHA256  := 8d112eefc0e0e15d44e93453a8a16760ec07a4037e1f93097abdf55abd5dca2d
DEB_NETWORKMANAGER_V   ?= $(NETWORKMANAGER_VERSION)+ios3

networkmanager-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://gitlab.freedesktop.org/NetworkManager/NetworkManager/-/archive/$(NETWORKMANAGER_VERSION)/NetworkManager-$(NETWORKMANAGER_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,NetworkManager-$(NETWORKMANAGER_VERSION).tar.gz,$(NETWORKMANAGER_SHA256))
	$(call EXTRACT_TAR,NetworkManager-$(NETWORKMANAGER_VERSION).tar.gz,NetworkManager-$(NETWORKMANAGER_VERSION),networkmanager)
	$(call DO_PATCH,networkmanager,networkmanager,-p1)
	rm -rf $(BUILD_WORK)/networkmanager/build
	mkdir -p $(BUILD_WORK)/networkmanager/build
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
		"pkg-config = '$(BUILD_TOOLS)/cross-pkg-config'" \
		"gdbus-codegen = '$(BUILD_TOOLS)/gdbus-codegen'" > $(BUILD_WORK)/networkmanager/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/networkmanager/.build_complete),)
networkmanager:
	@echo "Using previously built networkmanager."
else
networkmanager: networkmanager-setup xios-compat glib2.0 $(BUILD_TOOLS)/gdbus-codegen
	cd $(BUILD_WORK)/networkmanager/build && \
	CFLAGS="$(CFLAGS) -D_DARWIN_C_SOURCE" \
	meson \
		--cross-file cross.txt \
		--buildtype=release \
		-Dlibnm_only=true \
		-Dsystemdsystemunitdir=no \
		-Dsystemdsystemgeneratordir=no \
		-Dudev_dir=no \
		-Dld_gc=false \
		-Dsession_tracking=no \
		-Dsession_tracking_consolekit=false \
		-Dpolkit=false \
		-Dselinux=false \
		-Dsystemd_journal=false \
		-Dlibaudit=no \
		-Dppp=false \
		-Dmodem_manager=false \
		-Dconcheck=false \
		-Dovs=false \
		-Dnmcli=false \
		-Dnmtui=false \
		-Dnm_cloud_setup=false \
		-Dnbft=false \
		-Debpf=false \
		-Dclat=false \
		-Dintrospection=false \
		-Dvapi=false \
		-Ddocs=false \
		-Dman=false \
		-Dtests=no \
		-Dfirewalld_zone=false \
		-Dlibpsl=false \
		-Dcrypto=null \
		-Dqt=false \
		-Dreadline=none \
		-Diwd=false \
		-Dwext=false \
		..
	+ninja -C $(BUILD_WORK)/networkmanager/build
	+DESTDIR="$(BUILD_STAGE)/networkmanager" ninja -C $(BUILD_WORK)/networkmanager/build install
	# NetworkManager's D-Bus interface XML goes to dbus-1.pc's interfaces_dir, which the
	# cross pkg-config prefixes with the sysroot (a build path); no client needs it. The
	# daemon's empty etc/var/lib directories go too.
	rm -rf $(BUILD_STAGE)/networkmanager/home \
		$(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)/etc \
		$(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)/var \
		$(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/NetworkManager
	$(call AFTER_BUILD,copy)
endif

networkmanager-package: networkmanager-stage
	rm -rf $(BUILD_DIST)/libnm0 $(BUILD_DIST)/libnm-dev $(BUILD_DIST)/gir1.2-nm-1.0
	mkdir -p $(BUILD_DIST)/libnm0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib,share} \
		$(BUILD_DIST)/libnm-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libnm.0.dylib \
		$(BUILD_DIST)/libnm0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/locale \
		$(BUILD_DIST)/libnm0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/
	cp -a $(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libnm-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/
	cp -a $(BUILD_STAGE)/networkmanager/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libnm.dylib,pkgconfig} \
		$(BUILD_DIST)/libnm-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cd $(XIOS_X11_DIR)/linux-build/gir-data && sha256sum -c --quiet SHA256SUMS
	mkdir -p $(BUILD_DIST)/libnm-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/gir-1.0 \
		$(BUILD_DIST)/gir1.2-nm-1.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/girepository-1.0
	xz -dc $(XIOS_X11_DIR)/linux-build/gir-data/NM-1.0.gir.xz \
		> $(BUILD_DIST)/libnm-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/gir-1.0/NM-1.0.gir
	cp $(XIOS_X11_DIR)/linux-build/gir-data/NM-1.0.typelib \
		$(BUILD_DIST)/gir1.2-nm-1.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/girepository-1.0/
	$(call SIGN,libnm0,general.xml)
	$(call PACK,libnm0,DEB_NETWORKMANAGER_V)
	$(call PACK,libnm-dev,DEB_NETWORKMANAGER_V)
	$(call PACK,gir1.2-nm-1.0,DEB_NETWORKMANAGER_V)
	rm -rf $(BUILD_DIST)/libnm0 $(BUILD_DIST)/libnm-dev $(BUILD_DIST)/gir1.2-nm-1.0

.PHONY: networkmanager networkmanager-package
