ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# XiosPrefs: the Settings pane (a PreferenceLoader bundle, tweaks/XiosPrefs) for choosing which desktop apps
# appear on the Home Screen. A Theos project, built with Theos's own make (xios-theos.mk, which also
# checks its toolchain).

SUBPROJECTS               += com.max.xiosprefs
DEB_COM_MAX_XIOSPREFS_V   ?= 0.1.4
COM_MAX_XIOSPREFS_SRC     := $(XIOS_X11_DIR)/../tweaks/XiosPrefs
COM_MAX_XIOSPREFS_WORK    := $(BUILD_WORK)/com.max.xiosprefs
XIOSPREFS_EXTRA_DEPENDS   :=

ifneq ($(wildcard $(COM_MAX_XIOSPREFS_WORK)/.build_complete),)
com.max.xiosprefs:
	@echo "Using previously built com.max.xiosprefs."
else
com.max.xiosprefs:
	$(call XIOS_THEOS_STAGE,$(COM_MAX_XIOSPREFS_SRC),$(COM_MAX_XIOSPREFS_WORK))
	$(call BUILD_DONE,$(COM_MAX_XIOSPREFS_WORK))
endif

com.max.xiosprefs-package: com.max.xiosprefs
	rm -rf $(BUILD_DIST)/com.max.xiosprefs
	mkdir -p $(BUILD_DIST)/com.max.xiosprefs$(MEMO_PREFIX) $(BUILD_DIST)/com.max.xiosprefs/DEBIAN \
		$(BUILD_DIST)/../com.max.xiosprefs
	cp -a $(COM_MAX_XIOSPREFS_WORK)/stage/Library $(BUILD_DIST)/com.max.xiosprefs$(MEMO_PREFIX)/
	sed -e 's/@DEB_COM_MAX_XIOSPREFS_V@/$(DEB_COM_MAX_XIOSPREFS_V)/' -e 's/@DEB_ARCH@/$(DEB_ARCH)/' \
		-e 's/@XIOSPREFS_EXTRA_DEPENDS@/$(XIOSPREFS_EXTRA_DEPENDS)/' \
		$(BUILD_INFO)/com.max.xiosprefs.control > $(BUILD_DIST)/com.max.xiosprefs/DEBIAN/control
	$(call TOOLCHAIN_FIELD,$(COM_MAX_XIOSPREFS_WORK),$(BUILD_DIST)/com.max.xiosprefs/DEBIAN/control)
	fakeroot dpkg-deb -Zzstd -b $(BUILD_DIST)/com.max.xiosprefs \
		$(BUILD_DIST)/../com.max.xiosprefs/com.max.xiosprefs_$(DEB_COM_MAX_XIOSPREFS_V)_$(DEB_ARCH).deb
	rm -rf $(BUILD_DIST)/com.max.xiosprefs

.PHONY: com.max.xiosprefs com.max.xiosprefs-package
