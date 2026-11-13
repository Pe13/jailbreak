ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Xios cursor theme and wallpaper. Data only: the payload is x11/packages/xios-desktop-theme,
# whose wallpapers are committed there (tools/make-wallpaper.py regenerates them).

SUBPROJECTS  += xios-desktop-theme
XIOS_DESKTOP_THEME_VERSION := 1.1.3
DEB_XIOS_DESKTOP_THEME_V   ?= $(XIOS_DESKTOP_THEME_VERSION)

ifneq ($(wildcard $(BUILD_WORK)/xios-desktop-theme/.build_complete),)
xios-desktop-theme:
	@echo "Using previously built xios-desktop-theme."
else
xios-desktop-theme:
	rm -rf $(BUILD_STAGE)/xios-desktop-theme
	mkdir -p $(BUILD_WORK)/xios-desktop-theme $(BUILD_STAGE)/xios-desktop-theme/$(MEMO_PREFIX)
	cp -a $(XIOS_X11_DIR)/packages/xios-desktop-theme/var/jb/. $(BUILD_STAGE)/xios-desktop-theme/$(MEMO_PREFIX)/
	touch $(BUILD_WORK)/xios-desktop-theme/.build_complete
endif

xios-desktop-theme-package: xios-desktop-theme-stage
	rm -rf $(BUILD_DIST)/xios-desktop-theme
	mkdir -p $(BUILD_DIST)/xios-desktop-theme
	cp -a $(BUILD_STAGE)/xios-desktop-theme/. $(BUILD_DIST)/xios-desktop-theme/
	$(call PACK,xios-desktop-theme,DEB_XIOS_DESKTOP_THEME_V)
	rm -rf $(BUILD_DIST)/xios-desktop-theme

.PHONY: xios-desktop-theme xios-desktop-theme-package
