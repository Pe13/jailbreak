ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# XiosPrefs: the Settings pane (a PreferenceLoader bundle, tweaks/XiosPrefs) for choosing which desktop apps
# appear on the Home Screen. Built with the Theos toolchain like com.max.xioscmdq, so the same old-arm64e-ABI
# caveat applies (AGENT_GUIDE.md section 14): on a non-macOS host the package also depends on `oldabi`.

SUBPROJECTS               += com.max.xiosprefs
DEB_COM_MAX_XIOSPREFS_V   ?= 0.1.2
COM_MAX_XIOSPREFS_SRC     := $(XIOS_X11_DIR)/../tweaks/XiosPrefs
COM_MAX_XIOSPREFS_WORK    := $(BUILD_WORK)/com.max.xiosprefs
ifeq ($(THEOS),)
$(error THEOS is not set: com.max.xiosprefs is built with the Theos toolchain)
endif
COM_MAX_XIOSPREFS_TC      := $(THEOS)/toolchain/linux/iphone
COM_MAX_XIOSPREFS_SDK     := $(THEOS)/sdks/iPhoneOS16.5.sdk
COM_MAX_XIOSPREFS_BUNDLE  := $(MEMO_PREFIX)/Library/PreferenceBundles/XiosPrefs.bundle
ifneq ($(UNAME),Darwin)
XIOSPREFS_EXTRA_DEPENDS   := , oldabi
else
XIOSPREFS_EXTRA_DEPENDS   :=
endif

ifneq ($(wildcard $(COM_MAX_XIOSPREFS_WORK)/.build_complete),)
com.max.xiosprefs:
	@echo "Using previously built com.max.xiosprefs."
else
com.max.xiosprefs:
	rm -rf $(COM_MAX_XIOSPREFS_WORK)
	mkdir -p $(COM_MAX_XIOSPREFS_WORK)
	for arch in arm64 arm64e; do \
		$(COM_MAX_XIOSPREFS_TC)/bin/clang -target $$arch-apple-ios15.0 -isysroot $(COM_MAX_XIOSPREFS_SDK) -O2 \
			-fobjc-arc -dynamiclib -I$(THEOS)/vendor/include -I$(THEOS)/include -F$(THEOS)/vendor/lib \
			-framework UIKit -framework Foundation -undefined dynamic_lookup \
			-install_name @rpath/XiosPrefs \
			$(COM_MAX_XIOSPREFS_SRC)/XiosRootListController.m -o $(COM_MAX_XIOSPREFS_WORK)/XiosPrefs.$$arch || exit 1; \
	done
	$(COM_MAX_XIOSPREFS_TC)/bin/lipo -create $(COM_MAX_XIOSPREFS_WORK)/XiosPrefs.arm64 \
		$(COM_MAX_XIOSPREFS_WORK)/XiosPrefs.arm64e -output $(COM_MAX_XIOSPREFS_WORK)/XiosPrefs
	$(call BUILD_DONE,$(COM_MAX_XIOSPREFS_WORK))
endif

com.max.xiosprefs-package: com.max.xiosprefs
	rm -rf $(BUILD_DIST)/com.max.xiosprefs
	mkdir -p $(BUILD_DIST)/com.max.xiosprefs$(COM_MAX_XIOSPREFS_BUNDLE) $(BUILD_DIST)/com.max.xiosprefs/DEBIAN \
		$(BUILD_DIST)/com.max.xiosprefs$(MEMO_PREFIX)/Library/PreferenceLoader/Preferences \
		$(BUILD_DIST)/../com.max.xiosprefs
	install -m 0755 $(COM_MAX_XIOSPREFS_WORK)/XiosPrefs $(BUILD_DIST)/com.max.xiosprefs$(COM_MAX_XIOSPREFS_BUNDLE)/XiosPrefs
	$(LDID) -S $(BUILD_DIST)/com.max.xiosprefs$(COM_MAX_XIOSPREFS_BUNDLE)/XiosPrefs
	cp $(COM_MAX_XIOSPREFS_SRC)/Resources/*.plist $(COM_MAX_XIOSPREFS_SRC)/Resources/*.png \
		$(BUILD_DIST)/com.max.xiosprefs$(COM_MAX_XIOSPREFS_BUNDLE)/
	install -m 0644 $(COM_MAX_XIOSPREFS_SRC)/layout/Library/PreferenceLoader/Preferences/Xios.plist \
		$(BUILD_DIST)/com.max.xiosprefs$(MEMO_PREFIX)/Library/PreferenceLoader/Preferences/Xios.plist
	sed -e 's/@DEB_COM_MAX_XIOSPREFS_V@/$(DEB_COM_MAX_XIOSPREFS_V)/' -e 's/@DEB_ARCH@/$(DEB_ARCH)/' \
		-e 's/@XIOSPREFS_EXTRA_DEPENDS@/$(XIOSPREFS_EXTRA_DEPENDS)/' \
		$(BUILD_INFO)/com.max.xiosprefs.control > $(BUILD_DIST)/com.max.xiosprefs/DEBIAN/control
	$(call TOOLCHAIN_FIELD,$(COM_MAX_XIOSPREFS_WORK),$(BUILD_DIST)/com.max.xiosprefs/DEBIAN/control)
	fakeroot dpkg-deb -Zzstd -b $(BUILD_DIST)/com.max.xiosprefs \
		$(BUILD_DIST)/../com.max.xiosprefs/com.max.xiosprefs_$(DEB_COM_MAX_XIOSPREFS_V)_$(DEB_ARCH).deb
	rm -rf $(BUILD_DIST)/com.max.xiosprefs

.PHONY: com.max.xiosprefs com.max.xiosprefs-package
