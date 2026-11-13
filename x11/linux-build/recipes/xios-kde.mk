ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-kde flavor through its dependencies.

SUBPROJECTS += xios-kde
XIOS_KDE_VERSION := 0.1.24
DEB_XIOS_KDE_V   ?= $(XIOS_KDE_VERSION)

xios-kde:
	mkdir -p $(BUILD_WORK)/xios-kde
	touch $(BUILD_WORK)/xios-kde/.build_complete

xios-kde-package: xios-kde
	rm -rf $(BUILD_DIST)/xios-kde
	mkdir -p $(BUILD_DIST)/xios-kde
	$(call PACK,xios-kde,DEB_XIOS_KDE_V)
	rm -rf $(BUILD_DIST)/xios-kde

.PHONY: xios-kde xios-kde-package
