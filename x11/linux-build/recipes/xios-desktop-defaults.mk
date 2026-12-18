ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Ambient Xios desktop defaults. Data only: the payload is x11/packages/xios-desktop-defaults.

SUBPROJECTS  += xios-desktop-defaults
XIOS_DESKTOP_DEFAULTS_VERSION := 1.1.22
DEB_XIOS_DESKTOP_DEFAULTS_V   ?= $(XIOS_DESKTOP_DEFAULTS_VERSION)

ifneq ($(wildcard $(BUILD_WORK)/xios-desktop-defaults/.build_complete),)
xios-desktop-defaults:
	@echo "Using previously built xios-desktop-defaults."
else
xios-desktop-defaults:
	rm -rf $(BUILD_STAGE)/xios-desktop-defaults
	mkdir -p $(BUILD_WORK)/xios-desktop-defaults $(BUILD_STAGE)/xios-desktop-defaults/$(MEMO_PREFIX)
	cp -a $(XIOS_X11_DIR)/packages/xios-desktop-defaults/var/jb/. $(BUILD_STAGE)/xios-desktop-defaults/$(MEMO_PREFIX)/
	touch $(BUILD_WORK)/xios-desktop-defaults/.build_complete
endif

xios-desktop-defaults-package: xios-desktop-defaults-stage
	rm -rf $(BUILD_DIST)/xios-desktop-defaults
	mkdir -p $(BUILD_DIST)/xios-desktop-defaults
	cp -a $(BUILD_STAGE)/xios-desktop-defaults/. $(BUILD_DIST)/xios-desktop-defaults/
	$(call PACK,xios-desktop-defaults,DEB_XIOS_DESKTOP_DEFAULTS_V)
	rm -rf $(BUILD_DIST)/xios-desktop-defaults

.PHONY: xios-desktop-defaults xios-desktop-defaults-package
