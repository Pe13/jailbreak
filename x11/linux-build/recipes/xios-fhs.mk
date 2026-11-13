ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Standard Linux paths and the hardware bridges for the Xios desktop. The compile steps stay in
# packages/xios-fhs/build-hwbridge.sh; the rest of the payload is the tree in that directory.

SUBPROJECTS      += xios-fhs
XIOS_FHS_VERSION := 1.0.6
DEB_XIOS_FHS_V   ?= $(XIOS_FHS_VERSION)-1
XIOS_FHS_OUT     := $(BUILD_WORK)/xios-fhs/out
XIOS_FHS_LIBEXEC := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec

ifneq ($(wildcard $(BUILD_WORK)/xios-fhs/.build_complete),)
xios-fhs:
	@echo "Using previously built xios-fhs."
else
xios-fhs: glib2.0 libgtkintl
	rm -rf $(BUILD_STAGE)/xios-fhs $(XIOS_FHS_OUT)
	mkdir -p $(XIOS_FHS_OUT) $(BUILD_STAGE)/xios-fhs/$(MEMO_PREFIX)
	XIOS_FHS_PROCURSUS=$(BUILD_ROOT) XIOS_FHS_SRC=$(XIOS_X11_DIR)/packages/xios-fhs XIOS_FHS_OUT=$(XIOS_FHS_OUT) \
		bash $(XIOS_X11_DIR)/packages/xios-fhs/build-hwbridge.sh
	cp -a $(XIOS_X11_DIR)/packages/xios-fhs/var/jb/. $(BUILD_STAGE)/xios-fhs/$(MEMO_PREFIX)/
	install -m 0755 $(XIOS_FHS_OUT)/xios-hwbridged $(XIOS_FHS_OUT)/xios-sensord $(BUILD_STAGE)/xios-fhs/$(XIOS_FHS_LIBEXEC)/
	touch $(BUILD_WORK)/xios-fhs/.build_complete
endif

xios-fhs-package: xios-fhs-stage
	rm -rf $(BUILD_DIST)/xios-fhs
	mkdir -p $(BUILD_DIST)/xios-fhs
	cp -a $(BUILD_STAGE)/xios-fhs/. $(BUILD_DIST)/xios-fhs/
	ldid -S$(XIOS_X11_DIR)/packages/xios-fhs/entitlements.plist $(BUILD_DIST)/xios-fhs/$(XIOS_FHS_LIBEXEC)/xios-hwbridged
	ldid -S$(XIOS_X11_DIR)/packages/xios-fhs/sensor-entitlements.plist $(BUILD_DIST)/xios-fhs/$(XIOS_FHS_LIBEXEC)/xios-sensord
	$(call PACK,xios-fhs,DEB_XIOS_FHS_V)
	rm -rf $(BUILD_DIST)/xios-fhs

.PHONY: xios-fhs xios-fhs-package
