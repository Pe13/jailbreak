ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-niri flavor through its dependencies.

SUBPROJECTS += xios-niri
XIOS_NIRI_VERSION := 0.1.4
DEB_XIOS_NIRI_V   ?= $(XIOS_NIRI_VERSION)

xios-niri:
	mkdir -p $(BUILD_WORK)/xios-niri
	touch $(BUILD_WORK)/xios-niri/.build_complete

xios-niri-package: xios-niri
	rm -rf $(BUILD_DIST)/xios-niri
	mkdir -p $(BUILD_DIST)/xios-niri
	$(call PACK,xios-niri,DEB_XIOS_NIRI_V)
	rm -rf $(BUILD_DIST)/xios-niri

.PHONY: xios-niri xios-niri-package
