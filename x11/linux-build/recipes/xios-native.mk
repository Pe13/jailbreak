ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Meta package with no files: it installs the xios-native flavor through its dependencies.

SUBPROJECTS += xios-native
XIOS_NATIVE_VERSION := 0.1.10
DEB_XIOS_NATIVE_V   ?= $(XIOS_NATIVE_VERSION)

xios-native:
	mkdir -p $(BUILD_WORK)/xios-native
	touch $(BUILD_WORK)/xios-native/.build_complete

xios-native-package: xios-native
	rm -rf $(BUILD_DIST)/xios-native
	mkdir -p $(BUILD_DIST)/xios-native
	$(call PACK,xios-native,DEB_XIOS_NATIVE_V)
	rm -rf $(BUILD_DIST)/xios-native

.PHONY: xios-native xios-native-package
