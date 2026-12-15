ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# KeyRemap: remaps hardware keyboard keys system-wide, through iOS's own Modifier Keys list, plus
# an Fn layer applied by its helper keyremapd (apps/KeyRemap, x11/docs/handoff/keyboard.md).
# A Theos project (scaffolded with nic.pl): this recipe runs its own `make stage` with a clean
# environment (Procursus' CC/CFLAGS must not reach Theos) and packages the stage. Theos signs
# the app and the helper with their entitlements; PACK neither strips nor re-signs.

SUBPROJECTS               += com.pe13.keyremap
DEB_COM_PE13_KEYREMAP_V   ?= 0.5.4
COM_PE13_KEYREMAP_SRC     := $(XIOS_X11_DIR)/../apps/KeyRemap
COM_PE13_KEYREMAP_WORK    := $(BUILD_WORK)/com.pe13.keyremap
ifeq ($(THEOS),)
$(error THEOS is not set: com.pe13.keyremap is built with Theos)
endif

ifneq ($(wildcard $(COM_PE13_KEYREMAP_WORK)/.build_complete),)
com.pe13.keyremap:
	@echo "Using previously built com.pe13.keyremap."
else
com.pe13.keyremap:
	rm -rf $(COM_PE13_KEYREMAP_WORK)
	mkdir -p $(COM_PE13_KEYREMAP_WORK)
	cd $(COM_PE13_KEYREMAP_SRC) && env -i HOME="$(HOME)" PATH="/usr/bin:/bin" THEOS="$(THEOS)" \
		make clean stage FINALPACKAGE=1 THEOS_STAGING_DIR=$(COM_PE13_KEYREMAP_WORK)/stage
	touch $(COM_PE13_KEYREMAP_WORK)/.build_complete
endif

com.pe13.keyremap-package: com.pe13.keyremap
	rm -rf $(BUILD_DIST)/com.pe13.keyremap
	mkdir -p $(BUILD_DIST)/com.pe13.keyremap$(MEMO_PREFIX)
	# Theos lays the stage out without the rootless prefix (it adds /var/jb only in its own
	# packaging step), so the stage goes under MEMO_PREFIX here.
	cp -a $(COM_PE13_KEYREMAP_WORK)/stage/. $(BUILD_DIST)/com.pe13.keyremap$(MEMO_PREFIX)/
	rm -rf $(BUILD_DIST)/com.pe13.keyremap$(MEMO_PREFIX)/DEBIAN
	$(call PACK,com.pe13.keyremap,DEB_COM_PE13_KEYREMAP_V)
	rm -rf $(BUILD_DIST)/com.pe13.keyremap

.PHONY: com.pe13.keyremap com.pe13.keyremap-package
