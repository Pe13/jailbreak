ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Data only, with no Mach-O inside, so it is taken as published instead of rebuilt and needs no signing.
# The hash pins the exact bytes. Other packages from that repo must be built here: see AGENT_GUIDE.md.

SUBPROJECTS += gir1.2-glib-2.0
GIR1_2_GLIB_2_0_DEB   := gir1.2-glib-2.0_1.78.0+ios1_iphoneos-arm64.deb
GIR1_2_GLIB_2_0_SHA256 := 1a54ec9b92fdddc658e4114e42f478dc4f7adaa2295f9eff8e0d5279f7c1c451

gir1.2-glib-2.0:
	@:

gir1.2-glib-2.0-package:
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(GIR1_2_GLIB_2_0_DEB))
	echo "$(GIR1_2_GLIB_2_0_SHA256)  $(BUILD_SOURCE)/$(GIR1_2_GLIB_2_0_DEB)" | sha256sum -c -
	mkdir -p $(BUILD_WORK)/gir1.2-glib-2.0 $(BUILD_DIST)/../gir1.2-glib-2.0
	cp -f $(BUILD_SOURCE)/$(GIR1_2_GLIB_2_0_DEB) $(BUILD_DIST)/../gir1.2-glib-2.0/$(GIR1_2_GLIB_2_0_DEB)
	touch $(BUILD_WORK)/gir1.2-glib-2.0/.build_complete

.PHONY: gir1.2-glib-2.0 gir1.2-glib-2.0-package
