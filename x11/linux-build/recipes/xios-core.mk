ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-core flavor through its dependencies.

SUBPROJECTS += xios-core
XIOS_CORE_VERSION := 0.1.14
DEB_XIOS_CORE_V   ?= $(XIOS_CORE_VERSION)

xios-core:
	mkdir -p $(BUILD_WORK)/xios-core
	touch $(BUILD_WORK)/xios-core/.build_complete

xios-core-package: xios-core
	rm -rf $(BUILD_DIST)/xios-core
	mkdir -p $(BUILD_DIST)/xios-core
	$(call PACK,xios-core,DEB_XIOS_CORE_V)
	rm -rf $(BUILD_DIST)/xios-core

.PHONY: xios-core xios-core-package
