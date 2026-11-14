ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-x11 flavor through its dependencies.

SUBPROJECTS += xios-x11
XIOS_X11_VERSION := 0.1.14
DEB_XIOS_X11_V   ?= $(XIOS_X11_VERSION)

xios-x11:
	mkdir -p $(BUILD_WORK)/xios-x11
	touch $(BUILD_WORK)/xios-x11/.build_complete

xios-x11-package: xios-x11
	rm -rf $(BUILD_DIST)/xios-x11
	mkdir -p $(BUILD_DIST)/xios-x11
	$(call PACK,xios-x11,DEB_XIOS_X11_V)
	rm -rf $(BUILD_DIST)/xios-x11

.PHONY: xios-x11 xios-x11-package
