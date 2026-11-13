ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Data only, with no Mach-O inside, so it is taken as published instead of rebuilt and needs no signing.
# The hash pins the exact bytes. Other packages from that repo must be built here: see AGENT_GUIDE.md.

SUBPROJECTS += hicolor-icon-theme
HICOLOR_ICON_THEME_DEB   := hicolor-icon-theme_0.17+ios1_iphoneos-arm64.deb
HICOLOR_ICON_THEME_SHA256 := e3db4eac27000aba945659fdf7a447991558284081aacb6cad00dc58b189526f

hicolor-icon-theme:
	@:

hicolor-icon-theme-package:
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(HICOLOR_ICON_THEME_DEB))
	echo "$(HICOLOR_ICON_THEME_SHA256)  $(BUILD_SOURCE)/$(HICOLOR_ICON_THEME_DEB)" | sha256sum -c -
	mkdir -p $(BUILD_WORK)/hicolor-icon-theme $(BUILD_DIST)/../hicolor-icon-theme
	cp -f $(BUILD_SOURCE)/$(HICOLOR_ICON_THEME_DEB) $(BUILD_DIST)/../hicolor-icon-theme/$(HICOLOR_ICON_THEME_DEB)
	touch $(BUILD_WORK)/hicolor-icon-theme/.build_complete

.PHONY: hicolor-icon-theme hicolor-icon-theme-package
