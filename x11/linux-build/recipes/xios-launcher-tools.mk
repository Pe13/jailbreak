ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# ioscd, the Home Screen launcher tools and the shared app payloads. Native version of
# apps/iosc-desktop/build-stub.sh and package-launcher-tools.sh.
# IOSCHost and its default.metallib are Swift and Metal from an Xcode project (apps/iosc-host), so like
# com.max.xios they cannot be built on Linux: those two files come from the published deb, pinned by hash
# and keeping their signature. Everything else is built here.

SUBPROJECTS                += xios-launcher-tools
XIOS_LAUNCHER_TOOLS_VERSION := 0.1.15
DEB_XIOS_LAUNCHER_TOOLS_V   ?= $(XIOS_LAUNCHER_TOOLS_VERSION)-11
XIOS_LAUNCHER_TOOLS_DEB     := xios-launcher-tools_0.1.15_iphoneos-arm64.deb
XIOS_LAUNCHER_TOOLS_SHA256  := 3a49539d5e4828aa60d64ceb7e8b8dfadf360222c590e5f22af45b95d8ddc754
XIOS_LAUNCHER_TOOLS_SRC     := $(XIOS_X11_DIR)/apps/iosc-desktop
XIOS_LAUNCHER_TOOLS_BIN     := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/local/bin
XIOS_LAUNCHER_TOOLS_PAYLOAD := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/xios-launchers
# Not $$(CFLAGS): these use the plain SDK headers, not the Procursus libc redirects.
XIOS_LAUNCHER_TOOLS_CC      := $(CC) -arch $(MEMO_ARCH) -isysroot $(TARGET_SYSROOT) $(PLATFORM_VERSION_MIN) -O2 -Wall $(XIOS_ROOT_CFLAGS)

ifneq ($(wildcard $(BUILD_WORK)/xios-launcher-tools/.build_complete),)
xios-launcher-tools:
	@echo "Using previously built xios-launcher-tools."
else
xios-launcher-tools: gdk-pixbuf glib2.0 libpng16 libgtkintl
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(XIOS_LAUNCHER_TOOLS_DEB))
	echo "$(XIOS_LAUNCHER_TOOLS_SHA256)  $(BUILD_SOURCE)/$(XIOS_LAUNCHER_TOOLS_DEB)" | sha256sum -c -
	rm -rf $(BUILD_STAGE)/xios-launcher-tools $(BUILD_WORK)/xios-launcher-tools
	mkdir -p $(BUILD_WORK)/xios-launcher-tools/published $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN) \
		$(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD) $(BUILD_STAGE)/xios-launcher-tools/$(MEMO_PREFIX)/Library/LaunchDaemons
	$(XIOS_LAUNCHER_TOOLS_CC) -fobjc-arc -framework UIKit -framework Foundation $(XIOS_LAUNCHER_TOOLS_SRC)/src/IOSCLaunch.m \
		-o $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/IOSCLaunch
	$(XIOS_LAUNCHER_TOOLS_CC) $(XIOS_LAUNCHER_TOOLS_SRC)/src/ioscd.c $(XIOS_LAUNCHER_TOOLS_SRC)/src/xios-desktop-entry.c \
		-L$(XIOS_LAUNCHER_TOOLS_SRC)/sdk -weak-liosexec -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-o $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN)/ioscd
	$(XIOS_LAUNCHER_TOOLS_CC) -fobjc-arc $(XIOS_LAUNCHER_TOOLS_SRC)/src/xios-launcher-sync.c $(XIOS_LAUNCHER_TOOLS_SRC)/src/xios-desktop-entry.c \
		-L$(XIOS_LAUNCHER_TOOLS_SRC)/sdk -weak-liosexec -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -o $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN)/xios-launcher-sync
	$(XIOS_LAUNCHER_TOOLS_CC) -fobjc-arc $(XIOS_LAUNCHER_TOOLS_SRC)/src/xios-icon-render.c \
		$$($(BUILD_TOOLS)/cross-pkg-config --cflags gdk-pixbuf-2.0) \
		$$($(BUILD_TOOLS)/cross-pkg-config --libs gdk-pixbuf-2.0 | sed 's/-lintl/-lgtkintl/') -L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -liosexec \
		-Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -lm -o $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN)/xios-icon-render
	dpkg-deb -x $(BUILD_SOURCE)/$(XIOS_LAUNCHER_TOOLS_DEB) $(BUILD_WORK)/xios-launcher-tools/published
	install -m 0755 $(BUILD_WORK)/xios-launcher-tools/published/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/IOSCHost $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/IOSCHost
	install -m 0644 $(BUILD_WORK)/xios-launcher-tools/published/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/default.metallib $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/default.metallib
	install -m 0644 $(XIOS_LAUNCHER_TOOLS_SRC)/launcher-ent.xml $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/launcher-entitlements.plist
	install -m 0644 $(XIOS_X11_DIR)/apps/iosc-host/entitlements.plist $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/host-entitlements.plist
	install -m 0644 $(XIOS_LAUNCHER_TOOLS_SRC)/ioscd-ent.xml $(BUILD_STAGE)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/ioscd-entitlements.plist
	install -m 0644 $(XIOS_LAUNCHER_TOOLS_SRC)/com.max.ioscd.plist $(BUILD_STAGE)/xios-launcher-tools/$(MEMO_PREFIX)/Library/LaunchDaemons/com.max.ioscd.plist
	touch $(BUILD_WORK)/xios-launcher-tools/.build_complete
endif

xios-launcher-tools-package: xios-launcher-tools-stage
	rm -rf $(BUILD_DIST)/xios-launcher-tools
	mkdir -p $(BUILD_DIST)/xios-launcher-tools
	cp -a $(BUILD_STAGE)/xios-launcher-tools/. $(BUILD_DIST)/xios-launcher-tools/
	ldid -S$(XIOS_LAUNCHER_TOOLS_SRC)/ioscd-ent.xml $(BUILD_DIST)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN)/ioscd
	ldid -S$(XIOS_LAUNCHER_TOOLS_SRC)/launcher-ent.xml $(BUILD_DIST)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_PAYLOAD)/IOSCLaunch
	ldid -S $(BUILD_DIST)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN)/xios-launcher-sync
	ldid -S $(BUILD_DIST)/xios-launcher-tools/$(XIOS_LAUNCHER_TOOLS_BIN)/xios-icon-render
	$(call PACK,xios-launcher-tools,DEB_XIOS_LAUNCHER_TOOLS_V)
	rm -rf $(BUILD_DIST)/xios-launcher-tools

.PHONY: xios-launcher-tools xios-launcher-tools-package
