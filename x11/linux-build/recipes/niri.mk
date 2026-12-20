ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# niri, the scrollable-tiling Wayland compositor (Rust, Smithay), for the niri + Noctalia
# desktop (ROADMAP R29, x11/docs/handoff/niri-noctalia.md). It runs nested in iosc as a
# Wayland client, like KWin, through the `iosc` backend of port patch 0004, and serves GPU
# clients over iosc_iosurface. Built --no-default-features --features dbus,iosc: no TTY
# backend (DRM/libinput/udev/libseat, patch 0002), no winit, no systemd, no PipeWire
# screencast.
#
# Sources: the GitHub tag archive and the release's vendored-dependencies tarball, so cargo
# builds offline. Both sha256 as published/fetched 2026-12-08 (the vendored tarball's is the
# digest in the GitHub release). Port patches 0001 and 0003 edit vendored crates; cargo
# refuses an edited crate whose .cargo-checksum.json lists files, so setup empties that list
# for exactly those crates.

SUBPROJECTS     += niri
NIRI_VERSION    := 26.04
NIRI_SHA256     := 134c602d8e0d53413a52d6cd58f9ce7e79a07d03288ee0a51ba1abd5db1b1ad9
NIRI_VENDOR_SHA256 := 407c525cd78710e72455c48741756857ca47dc32910a42f82cd40992a34beed6
DEB_NIRI_V      ?= $(NIRI_VERSION)+ios11
NIRI_BIN        := $(BUILD_WORK)/niri/.bin
NIRI_PATCHED_CRATES := wayland-backend calloop calloop-0.13.0 zbus smithay
NIRI_RUSTFLAGS  := -Clink-arg=-B$(NIRI_BIN)/ -Clink-arg=-isysroot -Clink-arg=$(TARGET_SYSROOT) -Clink-arg=-miphoneos-version-min=16.0 -L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -Clink-arg=-liosexec

# CARGO_TARGET_DIR stays in the work tree (on /home): never on the /tmp tmpfs.
NIRI_ENV := \
	PATH="$(BUILD_TOOLS):$$PATH" \
	PKG_CONFIG="$(BUILD_TOOLS)/cross-pkg-config" \
	PKG_CONFIG_ALLOW_CROSS=1 \
	CARGO_TARGET_DIR="$(BUILD_WORK)/niri/target" \
	CARGO_TARGET_AARCH64_APPLE_IOS_LINKER="$(GNU_HOST_TRIPLE)-clang" \
	CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="$(NIRI_RUSTFLAGS)" \
	CC_aarch64_apple_ios="$(CC)" \
	CFLAGS_aarch64_apple_ios="$(CFLAGS)" \
	AR_aarch64_apple_ios="$(GNU_HOST_TRIPLE)-ar" \
	IPHONEOS_DEPLOYMENT_TARGET=16.0 \
	SMITHAY_EGL_LIBRARY="$(MEMO_PREFIX)/lib/angle/libEGL.dylib"

niri-setup: setup
	$(call GITHUB_ARCHIVE,niri-wm,niri,$(NIRI_VERSION),v$(NIRI_VERSION))
	$(call CHECKSUM_VERIFY,sha256,niri-$(NIRI_VERSION).tar.gz,$(NIRI_SHA256))
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/niri-wm/niri/releases/download/v$(NIRI_VERSION)/niri-$(NIRI_VERSION)-vendored-dependencies.tar.xz)
	$(call CHECKSUM_VERIFY,sha256,niri-$(NIRI_VERSION)-vendored-dependencies.tar.xz,$(NIRI_VENDOR_SHA256))
	$(call EXTRACT_TAR,niri-$(NIRI_VERSION).tar.gz,niri-$(NIRI_VERSION),niri)
	if [ ! -d $(BUILD_WORK)/niri/vendor ]; then \
		tar -xf $(BUILD_SOURCE)/niri-$(NIRI_VERSION)-vendored-dependencies.tar.xz -C $(BUILD_WORK)/niri; \
	fi
	# The private buffer protocol the iosc backend serves (patch 0004 generates it).
	cp -f $(XIOS_X11_DIR)/wayland/iosc-iosurface.xml $(BUILD_WORK)/niri/resources/
	$(call DO_PATCH,niri,niri,-p1)
	for crate in $(NIRI_PATCHED_CRATES); do \
		sed -i 's/"files":{[^}]*}/"files":{}/' $(BUILD_WORK)/niri/vendor/$$crate/.cargo-checksum.json || exit 1; \
	done
	mkdir -p $(BUILD_WORK)/niri/.cargo
	printf '%s\n' \
		'[source.crates-io]' \
		'replace-with = "vendored-sources"' \
		'' \
		'[source."git+https://github.com/Smithay/smithay.git?rev=ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef"]' \
		'git = "https://github.com/Smithay/smithay.git"' \
		'rev = "ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef"' \
		'replace-with = "vendored-sources"' \
		'' \
		'[source.vendored-sources]' \
		'directory = "vendor"' > $(BUILD_WORK)/niri/.cargo/config.toml
	# clang must find cctools' ld64 when cargo links for iOS.
	mkdir -p $(NIRI_BIN)
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(NIRI_BIN)/ld

ifneq ($(wildcard $(BUILD_WORK)/niri/.build_complete),)
niri:
	@echo "Using previously built niri."
else
niri: niri-setup wayland libxkbcommon libpixman cairo pango glib2.0 harfbuzz xios-glue libiosexec
	cd $(BUILD_WORK)/niri && $(NIRI_ENV) cargo build --release --offline --locked \
		--target aarch64-apple-ios -p niri \
		--no-default-features --features dbus,iosc
	rm -rf $(BUILD_STAGE)/niri
	mkdir -p $(BUILD_STAGE)/niri$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_STAGE)/niri$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/niri
	cp -a $(BUILD_WORK)/niri/target/aarch64-apple-ios/release/niri \
		$(BUILD_STAGE)/niri$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/niri
	cp -a $(BUILD_WORK)/niri/resources/default-config.kdl \
		$(BUILD_STAGE)/niri$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/niri/
	# The Xios defaults (patch 0005) as the system config: niri reads it when the user has
	# no ~/.config/niri/config.kdl, and then does not write one.
	install -Dm 0644 $(BUILD_WORK)/niri/resources/default-config.kdl \
		$(BUILD_STAGE)/niri$(MEMO_PREFIX)/etc/niri/config.kdl
	# Adds the $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib rpath and strips.
	$(call AFTER_BUILD)
endif

niri-package: niri-stage
	rm -rf $(BUILD_DIST)/niri
	mkdir -p $(BUILD_DIST)/niri
	cp -a $(BUILD_STAGE)/niri/. $(BUILD_DIST)/niri/
	# niri creates the ANGLE EGL display (through the iosc shim) and reaches into client
	# tasks to import their IOSurfaces: the compositor set kwin_wayland uses, no general.xml.
	$(call SIGN,niri,iosc-gl-ent.xml,,,nogeneral)
	$(call PACK,niri,DEB_NIRI_V)
	rm -rf $(BUILD_DIST)/niri

.PHONY: niri niri-package
