ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# The Xios display app. Swift and C are built here with the Theos Swift toolchain. Only two things need Apple's
# tools: default.metallib (the Metal shader compiler) and Assets.car (the asset compiler). Those, Info.plist and
# the icons come from the published deb, pinned by hash, under the Binary Exception in AGENT_GUIDE.md.
# Editing Shaders.metal fails this build, because the pinned metallib would no longer match it.

SUBPROJECTS          += com.max.xios
DEB_COM_MAX_XIOS_V   ?= 0.2.2+ios42
COM_MAX_XIOS_DEB     := com.max.xios_0.2.2_iphoneos-arm64.deb
COM_MAX_XIOS_SHA256  := 4d72517188873e2f55e4cd2772e84be06ba146a682619147b4560fe6e39d4f0d
COM_MAX_XIOS_SHADERS := e742e49c565eca0cf3a77eb2140135ae2f0262973dc66e09b196fbfc6607ba1c
COM_MAX_XIOS_WORK    := $(BUILD_WORK)/com.max.xios
COM_MAX_XIOS_SRC     := $(XIOS_X11_DIR)/apps/Xios
COM_MAX_XIOS_SHARED  := $(XIOS_X11_DIR)/apps/shared
# Theos is assumed to be installed at $THEOS on the build host (also what bin/build.sh uses).
ifeq ($(THEOS),)
$(error THEOS is not set: com.max.xios is built with the Theos toolchain)
endif
COM_MAX_XIOS_THEOS   := $(THEOS)
COM_MAX_XIOS_TC      := $(COM_MAX_XIOS_THEOS)/toolchain/linux/iphone
COM_MAX_XIOS_SDK     := $(COM_MAX_XIOS_THEOS)/sdks/iPhoneOS16.5.sdk
COM_MAX_XIOS_TARGET  := arm64-apple-ios16.0
COM_MAX_XIOS_CC      := $(COM_MAX_XIOS_TC)/bin/clang -target $(COM_MAX_XIOS_TARGET) -isysroot $(COM_MAX_XIOS_SDK) \
	-I$(COM_MAX_XIOS_SRC)/Sources/C -I$(COM_MAX_XIOS_SHARED) -O2

ifneq ($(wildcard $(COM_MAX_XIOS_WORK)/.build_complete),)
com.max.xios:
	@echo "Using previously built com.max.xios."
else
com.max.xios:
	echo "$(COM_MAX_XIOS_SHADERS)  $(COM_MAX_XIOS_SRC)/Sources/Present/Shaders.metal" | sha256sum -c -
	rm -rf $(COM_MAX_XIOS_WORK)
	mkdir -p $(COM_MAX_XIOS_WORK)/obj
	for f in $$(find $(COM_MAX_XIOS_SRC)/Sources -name '*.c') $(COM_MAX_XIOS_SHARED)/iosc_status.c; do \
		$(COM_MAX_XIOS_CC) -fobjc-arc -c $$f -o $(COM_MAX_XIOS_WORK)/obj/$$(basename $$f).o || exit 1; \
	done
	$(COM_MAX_XIOS_CC) -fno-objc-arc -c $(COM_MAX_XIOS_SHARED)/XiosMetalEventBroker.m -o $(COM_MAX_XIOS_WORK)/obj/XiosMetalEventBroker.m.o
	cd $(COM_MAX_XIOS_WORK)/obj && $(COM_MAX_XIOS_TC)/bin/swiftc -module-name Xios -target $(COM_MAX_XIOS_TARGET) -sdk $(COM_MAX_XIOS_SDK) \
		-swift-version 5 -resource-dir $(COM_MAX_XIOS_TC)/lib/swift -tools-directory $(COM_MAX_XIOS_TC)/bin \
		-O -whole-module-optimization -parse-as-library \
		-Xcc -I$(COM_MAX_XIOS_SRC)/Sources/C -Xcc -I$(COM_MAX_XIOS_SHARED) -I$(COM_MAX_XIOS_SRC)/Sources/C \
		-import-objc-header $(COM_MAX_XIOS_SRC)/Sources/C/Xios-Bridging-Header.h \
		-c -o Xios-swift.o \
		$$(find $(COM_MAX_XIOS_SRC)/Sources -name '*.swift') \
		$(COM_MAX_XIOS_SHARED)/XiosHardwareKeyboard.swift $(COM_MAX_XIOS_SHARED)/XiosHardwareKeymap.swift
	$(COM_MAX_XIOS_TC)/bin/clang -target $(COM_MAX_XIOS_TARGET) -isysroot $(COM_MAX_XIOS_SDK) -fuse-ld=$(COM_MAX_XIOS_TC)/bin/ld \
		-resource-dir $(COM_MAX_XIOS_TC)/lib/swift/clang -L$(COM_MAX_XIOS_SDK)/usr/lib/swift -L$(COM_MAX_XIOS_TC)/lib/swift/iphoneos \
		-Wl,-rpath,/usr/lib/swift -Wl,-rpath,@executable_path/Frameworks -dead_strip \
		-weak_framework MetalFX -framework IOSurface -framework Foundation -framework Metal \
		$(COM_MAX_XIOS_WORK)/obj/*.o -o $(COM_MAX_XIOS_WORK)/Xios
	# The share sheet's "Open on Desktop".
	mkdir -p $(COM_MAX_XIOS_WORK)/share
	cd $(COM_MAX_XIOS_WORK)/share && $(COM_MAX_XIOS_TC)/bin/swiftc -module-name XiosShare -target $(COM_MAX_XIOS_TARGET) -sdk $(COM_MAX_XIOS_SDK) \
		-swift-version 5 -resource-dir $(COM_MAX_XIOS_TC)/lib/swift -tools-directory $(COM_MAX_XIOS_TC)/bin \
		-O -whole-module-optimization -parse-as-library -application-extension -c -o XiosShare.o \
		$(COM_MAX_XIOS_SRC)/Share/ShareViewController.swift $(COM_MAX_XIOS_SRC)/Sources/Core/LinkHandoff.swift
	$(COM_MAX_XIOS_TC)/bin/clang -target $(COM_MAX_XIOS_TARGET) -isysroot $(COM_MAX_XIOS_SDK) -fuse-ld=$(COM_MAX_XIOS_TC)/bin/ld \
		-resource-dir $(COM_MAX_XIOS_TC)/lib/swift/clang -L$(COM_MAX_XIOS_SDK)/usr/lib/swift -L$(COM_MAX_XIOS_TC)/lib/swift/iphoneos \
		-Wl,-rpath,/usr/lib/swift -dead_strip -fapplication-extension -Wl,-e,_NSExtensionMain \
		-framework Foundation -framework UIKit $(COM_MAX_XIOS_WORK)/share/XiosShare.o -o $(COM_MAX_XIOS_WORK)/share/XiosShare
	$(call BUILD_DONE,$(COM_MAX_XIOS_WORK))
endif

# The SpringBoard tweak that gives the desktop Cmd+Q and Cmd+H is built with the app. Only its build rule is a
# prerequisite, not its -package rule (the .deb is made by its own target, which .xios_targets.txt lists).
# iosc 0.9.54-25 delivers the F24 key the app taps to mask a Cmd release after Cmd+Tab.
com.max.xios-package: com.max.xios com.max.xioscmdq
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(COM_MAX_XIOS_DEB))
	echo "$(COM_MAX_XIOS_SHA256)  $(BUILD_SOURCE)/$(COM_MAX_XIOS_DEB)" | sha256sum -c -
	mkdir -p $(BUILD_DIST)/../com.max.xios
	rm -rf $(BUILD_DIST)/com.max.xios-repack
	dpkg-deb -R $(BUILD_SOURCE)/$(COM_MAX_XIOS_DEB) $(BUILD_DIST)/com.max.xios-repack
	sed -i -e 's/^Version: .*/Version: $(DEB_COM_MAX_XIOS_V)/' \
		-e 's/iosc (>= [^)]*)/iosc (>= 0.9.54-25)/' \
		-e 's/^Depends: \(.*\)$$/Depends: \1, xios-launcher-tools (>= $(DEB_XIOS_LAUNCHER_TOOLS_V)), xios-session (>= $(DEB_XIOS_SESSION_V)), com.max.xioscmdq (>= $(DEB_COM_MAX_XIOSCMDQ_V))/' $(BUILD_DIST)/com.max.xios-repack/DEBIAN/control
	install -m 0755 $(COM_MAX_XIOS_WORK)/Xios $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/Xios
	# The published Info.plist has no URL scheme. xios://open?url=... opens a link on a desktop;
	# http and https let the app be the iPad's default browser.
	python3 -c 'import plistlib,sys; p=sys.argv[1]; d=plistlib.load(open(p,"rb")); \
		d["CFBundleURLTypes"]=[{"CFBundleURLName":"com.max.xios.open","CFBundleTypeRole":"Viewer","CFBundleURLSchemes":["xios"]}, \
			{"CFBundleURLName":"com.max.xios.web","CFBundleTypeRole":"Viewer","CFBundleURLSchemes":["http","https"]}]; \
		plistlib.dump(d,open(p,"wb"),fmt=plistlib.FMT_BINARY)' $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/Info.plist
	aarch64-apple-darwin-nm $(COM_MAX_XIOS_WORK)/Xios > $(COM_MAX_XIOS_WORK)/symbols.txt
	$(COM_MAX_XIOS_SRC)/make-intents-metadata.py $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app $(COM_MAX_XIOS_WORK)/symbols.txt
	mkdir -p $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/PlugIns/XiosShare.appex
	install -m 0755 $(COM_MAX_XIOS_WORK)/share/XiosShare $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/PlugIns/XiosShare.appex/XiosShare
	install -m 0644 $(COM_MAX_XIOS_SRC)/Share/Info.plist $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/PlugIns/XiosShare.appex/Info.plist
	ldid -S$(COM_MAX_XIOS_SRC)/Share/entitlements.plist $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/PlugIns/XiosShare.appex/XiosShare
	ldid -S$(COM_MAX_XIOS_SRC)/entitlements.plist $(BUILD_DIST)/com.max.xios-repack$(MEMO_PREFIX)/Applications/Xios.app/Xios
	$(call TOOLCHAIN_FIELD,$(COM_MAX_XIOS_WORK),$(BUILD_DIST)/com.max.xios-repack/DEBIAN/control)
	dpkg-deb --root-owner-group -Zzstd -b $(BUILD_DIST)/com.max.xios-repack $(BUILD_DIST)/../com.max.xios/com.max.xios_$(DEB_COM_MAX_XIOS_V)_iphoneos-arm64.deb
	rm -rf $(BUILD_DIST)/com.max.xios-repack

.PHONY: com.max.xios com.max.xios-package
