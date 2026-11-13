ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Data only, with no Mach-O inside, so it is taken as published instead of rebuilt and needs no signing.
# The hash pins the exact bytes. Other packages from that repo must be built here: see AGENT_GUIDE.md.

SUBPROJECTS += gir1.2-freedesktop
GIR1_2_FREEDESKTOP_DEB   := gir1.2-freedesktop_1.78.0+ios1_iphoneos-arm64.deb
GIR1_2_FREEDESKTOP_SHA256 := 5de8ed1ee674cf93074aaae596b4b5cad0e5e21253061103d8921159982fcb1b

gir1.2-freedesktop:
	@:

gir1.2-freedesktop-package:
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(GIR1_2_FREEDESKTOP_DEB))
	echo "$(GIR1_2_FREEDESKTOP_SHA256)  $(BUILD_SOURCE)/$(GIR1_2_FREEDESKTOP_DEB)" | sha256sum -c -
	mkdir -p $(BUILD_WORK)/gir1.2-freedesktop $(BUILD_DIST)/../gir1.2-freedesktop
	cp -f $(BUILD_SOURCE)/$(GIR1_2_FREEDESKTOP_DEB) $(BUILD_DIST)/../gir1.2-freedesktop/$(GIR1_2_FREEDESKTOP_DEB)
	touch $(BUILD_WORK)/gir1.2-freedesktop/.build_complete

.PHONY: gir1.2-freedesktop gir1.2-freedesktop-package
