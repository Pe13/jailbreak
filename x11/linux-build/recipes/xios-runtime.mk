ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-runtime flavor through its dependencies.

SUBPROJECTS += xios-runtime
XIOS_RUNTIME_VERSION := 0.1.4
DEB_XIOS_RUNTIME_V   ?= $(XIOS_RUNTIME_VERSION)

xios-runtime:
	mkdir -p $(BUILD_WORK)/xios-runtime
	touch $(BUILD_WORK)/xios-runtime/.build_complete

xios-runtime-package: xios-runtime
	rm -rf $(BUILD_DIST)/xios-runtime
	mkdir -p $(BUILD_DIST)/xios-runtime
	$(call PACK,xios-runtime,DEB_XIOS_RUNTIME_V)
	rm -rf $(BUILD_DIST)/xios-runtime

.PHONY: xios-runtime xios-runtime-package
