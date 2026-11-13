ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Data only, with no Mach-O inside, so it is taken as published instead of rebuilt and needs no signing.
# The hash pins the exact bytes. Other packages from that repo must be built here: see AGENT_GUIDE.md.

SUBPROJECTS += adwaita-icon-theme
ADWAITA_ICON_THEME_DEB   := adwaita-icon-theme_46.0+ios1_iphoneos-arm64.deb
ADWAITA_ICON_THEME_SHA256 := 14a63cec2280bc92ab19af74b3c73b17aa42444f73d90737fa2c47c0ea903545

adwaita-icon-theme:
	@:

adwaita-icon-theme-package:
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://repo.maxleiter.com/debs/$(ADWAITA_ICON_THEME_DEB))
	echo "$(ADWAITA_ICON_THEME_SHA256)  $(BUILD_SOURCE)/$(ADWAITA_ICON_THEME_DEB)" | sha256sum -c -
	mkdir -p $(BUILD_WORK)/adwaita-icon-theme $(BUILD_DIST)/../adwaita-icon-theme
	cp -f $(BUILD_SOURCE)/$(ADWAITA_ICON_THEME_DEB) $(BUILD_DIST)/../adwaita-icon-theme/$(ADWAITA_ICON_THEME_DEB)
	touch $(BUILD_WORK)/adwaita-icon-theme/.build_complete

.PHONY: adwaita-icon-theme adwaita-icon-theme-package
