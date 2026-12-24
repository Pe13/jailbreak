ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Desktop Firefox (browser/, GTK3, Wayland only) for the Wayland desktops: upstream's
# aarch64-apple-ios target with the GTK toolkit instead of UIKit (ports/firefox patch 0001).
# Tracks the latest release. ROADMAP R26 has the plan and the state of the port.
# Host tools: Rust with aarch64-apple-ios, cbindgen, libclang (bindgen), Node.js in
# ~/xios-toolchains/node, and the iPhoneOS 27.2 SDK of x11/tools/install-swift-toolchain.sh.
# Heavy build (hours on 8 cores). FIREFOX_JOBS=<n> limits it when memory is short (mach ignores
# MOZ_PARALLEL_BUILD): the largest Rust crate alone takes 9 GB.

SUBPROJECTS      += firefox
FIREFOX_VERSION  := 162.0.2
DEB_FIREFOX_V    ?= $(FIREFOX_VERSION)+ios2
FIREFOX_WORK     := $(BUILD_WORK)/firefox
FIREFOX_OBJ      := $(FIREFOX_WORK)/obj
FIREFOX_IOS_SDK  ?= $(HOME)/xios-toolchains/swift-6.4.3/sdk/iPhoneOS27.2.sdk
FIREFOX_NODEJS   ?= $(HOME)/xios-toolchains/node/bin/node
FIREFOX_CLANG_RT ?= $(HOME)/xios-toolchains/swift-6.4.3/usr/lib/clang/21/lib/darwin/libclang_rt.ios.a
FIREFOX_LIBDIR   := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/firefox

firefox-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://ftp.mozilla.org/pub/firefox/releases/$(FIREFOX_VERSION)/source/firefox-$(FIREFOX_VERSION).source.tar.xz)
	$(call EXTRACT_TAR,firefox-$(FIREFOX_VERSION).source.tar.xz,firefox-$(FIREFOX_VERSION),firefox)
	$(call DO_PATCH,firefox,firefox,-p1)
	@test -d $(FIREFOX_IOS_SDK) || { echo "Missing $(FIREFOX_IOS_SDK): run x11/tools/install-swift-toolchain.sh"; exit 1; }
	@test -x $(FIREFOX_NODEJS) || { echo "Missing $(FIREFOX_NODEJS): Node.js LTS (docs/handoff/firefox.md)"; exit 1; }
	@test -f $(FIREFOX_CLANG_RT) || { echo "Missing $(FIREFOX_CLANG_RT): run x11/tools/install-swift-toolchain.sh"; exit 1; }
	# Mozilla's ld64 probe runs `ld` from -B: cctools ld64 in an isolated dir.
	mkdir -p $(FIREFOX_WORK)/.bin
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(FIREFOX_WORK)/.bin/ld
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(FIREFOX_WORK)/.bin/ld64
	# pkg-config that keeps build_base's macOS libc headers behind the SDK's (guide 8.75).
	install -m755 $(BUILD_INFO)/firefox-pkg-config.sh $(FIREFOX_WORK)/.bin/pkg-config-firefox
	RUST_HOST=$$(rustc -vV 2>/dev/null | sed -n 's/host: //p'); \
	LIBCLANG_DIR=$$(dirname "$$(ls /usr/lib/libclang.so* | head -1)"); \
	sed -e "s|@HOST_RUST_TRIPLE@|$${RUST_HOST:-x86_64-unknown-linux-gnu}|g" \
	    -e "s|@HOST_LIBCLANG_DIR@|$$LIBCLANG_DIR|g" \
	    -e 's|@IOS_SDK@|$(FIREFOX_IOS_SDK)|g' \
	    -e 's|@HOST_CLANG@|clang|g' \
	    -e 's|@HOST_CLANGXX@|clang++|g' \
	    -e 's|@CCTOOLS_BIN@|$(FIREFOX_WORK)/.bin/|g' \
	    -e 's|@CROSS_PREFIX@|$(GNU_HOST_TRIPLE)|g' \
	    -e 's|@NODEJS@|$(FIREFOX_NODEJS)|g' \
	    -e 's|@CLANG_RT_IOS@|$(FIREFOX_CLANG_RT)|g' \
	    -e 's|@SYS_LIBDIR@|$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib|g' \
	    -e 's|@ANGLE_LIBDIR@|$(MEMO_PREFIX)/lib/angle|g' \
	    -e 's|@MOZ_OBJDIR@|$(FIREFOX_OBJ)|g' \
	    $(BUILD_INFO)/firefox.mozconfig > $(FIREFOX_WORK)/.mozconfig

ifneq ($(wildcard $(FIREFOX_WORK)/.build_complete),)
firefox:
	@echo "Using previously built firefox."
else
firefox: firefox-setup xios-compat gtk+3.0 wayland libxkbcommon fontconfig freetype pango glib2.0 dbus pulseaudio
	# Procursus exports the iOS compiler and flags for target builds; mach sets its own
	# from the mozconfig, and host compiles (Rust build scripts) must not see them.
	cd $(FIREFOX_WORK); \
		export PATH="$(FIREFOX_WORK)/.bin:$$(dirname $(FIREFOX_NODEJS)):$$PATH"; \
		export MOZCONFIG=$(FIREFOX_WORK)/.mozconfig; \
		export MOZBUILD_STATE_PATH=$(FIREFOX_WORK)/.mozbuild; \
		export PKG_CONFIG=$(FIREFOX_WORK)/.bin/pkg-config-firefox XIOS_CROSS_PKG_CONFIG=$(BUILD_TOOLS)/cross-pkg-config; \
		export BUILD_BASE MEMO_PREFIX MEMO_SUB_PREFIX MEMO_ALT_PREFIX; \
		export CRATE_CC_NO_DEFAULTS=1; \
		export $(MEMO_DEPLOYMENT); \
		unset CC CXX CPP OBJC OBJCXX LD AR RANLIB STRIP NM LIPO OTOOL INSTALL \
			CFLAGS CXXFLAGS CPPFLAGS ASFLAGS LDFLAGS ACLOCAL_PATH PKG_CONFIG_PATH \
			CC_FOR_BUILD CPP_FOR_BUILD CXX_FOR_BUILD AR_FOR_BUILD \
			MAKEFLAGS MFLAGS MAKELEVEL; \
		python3 ./mach configure && \
		python3 ./mach build $(if $(FIREFOX_JOBS),-j$(FIREFOX_JOBS)) && \
		python3 ./mach package
	# The packaged tree (omni.ja, no test files) goes to lib/firefox, as Linux distributions
	# do. /usr/bin/firefox execs it by its real path: Gecko finds its files from there.
	rm -rf $(BUILD_STAGE)/firefox
	mkdir -p $(BUILD_STAGE)/firefox$(FIREFOX_LIBDIR) $(BUILD_STAGE)/firefox$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp -a $(FIREFOX_OBJ)/dist/firefox/. $(BUILD_STAGE)/firefox$(FIREFOX_LIBDIR)/
	# Our default prefs (build_info/firefox-xios-prefs.js), read from defaults/pref like channel-prefs.js.
	install -m644 $(BUILD_INFO)/firefox-xios-prefs.js $(BUILD_STAGE)/firefox$(FIREFOX_LIBDIR)/defaults/pref/xios-prefs.js
	# Gecko dlopens libEGL.dylib/libGLESv2.dylib by name: ANGLE (iosc's Wayland EGL shim) is
	# found through the binaries' rpath to $(MEMO_PREFIX)/lib/angle (mozconfig LDFLAGS), not
	# DYLD_LIBRARY_PATH, which every program Firefox starts would inherit.
	printf '#!/bin/sh\nexec %s/firefox "$$@"\n' '$(FIREFOX_LIBDIR)' >$(BUILD_STAGE)/firefox$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/firefox
	chmod 755 $(BUILD_STAGE)/firefox$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/firefox
	# Launcher entry and icons (the KDE launcher and the dock read .desktop files). GTK sends the
	# program name, firefox-default, as the Wayland app_id: StartupWMClass matches the window to it.
	install -Dm644 $(BUILD_INFO)/firefox.desktop $(BUILD_STAGE)/firefox$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/firefox.desktop
	for s in 16 32 48 64 128; do \
		install -Dm644 $(FIREFOX_OBJ)/dist/firefox/browser/chrome/icons/default/default$$s.png \
			$(BUILD_STAGE)/firefox$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/icons/hicolor/$${s}x$${s}/apps/firefox.png; \
	done
	$(call AFTER_BUILD)
endif

firefox-package: firefox-stage
	rm -rf $(BUILD_DIST)/firefox
	mkdir -p $(BUILD_DIST)/firefox
	cp -a $(BUILD_STAGE)/firefox/. $(BUILD_DIST)/firefox/
	# WebRender draws through EGL (ANGLE), as WebKitGTK does for epiphany: the GPU client profile,
	# plus VideoToolbox's VP9 key (build_info/firefox-ent.xml).
	$(call SIGN,firefox,firefox-ent.xml,,,nogeneral)
	$(call PACK,firefox,DEB_FIREFOX_V)
	rm -rf $(BUILD_DIST)/firefox

.PHONY: firefox firefox-package
