ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-gnome flavor through its dependencies.

SUBPROJECTS += xios-gnome
XIOS_GNOME_VERSION := 0.1.14
DEB_XIOS_GNOME_V   ?= $(XIOS_GNOME_VERSION)

xios-gnome:
	mkdir -p $(BUILD_WORK)/xios-gnome
	touch $(BUILD_WORK)/xios-gnome/.build_complete

xios-gnome-package: xios-gnome
	rm -rf $(BUILD_DIST)/xios-gnome
	mkdir -p $(BUILD_DIST)/xios-gnome
	$(call PACK,xios-gnome,DEB_XIOS_GNOME_V)
	rm -rf $(BUILD_DIST)/xios-gnome

.PHONY: xios-gnome xios-gnome-package
