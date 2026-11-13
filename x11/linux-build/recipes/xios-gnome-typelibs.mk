ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Data only, with no Mach-O inside, so it is taken as published instead of rebuilt and needs no signing.
# The typelibs were generated on a device, because the cross build can't run the gir scanner.
# The hash pins the exact bytes. Other packages from that repo must be built here: see AGENT_GUIDE.md.

SUBPROJECTS += xios-gnome-typelibs
XIOS_GNOME_TYPELIBS_DEB    := xios-gnome-typelibs_0.2.0_iphoneos-arm64.deb
XIOS_GNOME_TYPELIBS_SHA256 := d9b732c61344e4386080d75da1a40b0a7e9ceb372f2d2bf165bf013e7c3a01b7

xios-gnome-typelibs:
	@:

xios-gnome-typelibs-package:
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(XIOS_GNOME_TYPELIBS_DEB))
	echo "$(XIOS_GNOME_TYPELIBS_SHA256)  $(BUILD_SOURCE)/$(XIOS_GNOME_TYPELIBS_DEB)" | sha256sum -c -
	mkdir -p $(BUILD_WORK)/xios-gnome-typelibs $(BUILD_DIST)/../xios-gnome-typelibs
	cp -f $(BUILD_SOURCE)/$(XIOS_GNOME_TYPELIBS_DEB) $(BUILD_DIST)/../xios-gnome-typelibs/$(XIOS_GNOME_TYPELIBS_DEB)
	touch $(BUILD_WORK)/xios-gnome-typelibs/.build_complete

.PHONY: xios-gnome-typelibs xios-gnome-typelibs-package
