ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Noto Sans and Noto Sans Mono, the fonts KDE asks for by name. iOS only has Noto faces for single
# scripts, so without this package "Noto Sans" resolves to Verdana.
# Data only: the variable fonts and their licence come from x11/packages/xios-fonts-noto. Its
# 05-xios-font-dir.conf is not shipped: our fontconfig already reads the packaged font directory.

SUBPROJECTS             += xios-fonts-noto
XIOS_FONTS_NOTO_VERSION := 1.0.1
DEB_XIOS_FONTS_NOTO_V   ?= $(XIOS_FONTS_NOTO_VERSION)-1
XIOS_FONTS_NOTO_SRC     := $(XIOS_X11_DIR)/packages/xios-fonts-noto/var/jb/usr/share

ifneq ($(wildcard $(BUILD_WORK)/xios-fonts-noto/.build_complete),)
xios-fonts-noto:
	@echo "Using previously built xios-fonts-noto."
else
xios-fonts-noto:
	rm -rf $(BUILD_STAGE)/xios-fonts-noto
	mkdir -p $(BUILD_WORK)/xios-fonts-noto $(BUILD_STAGE)/xios-fonts-noto$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fonts/truetype/noto
	# PACK ships a work tree's LICENSE as the package's licence.
	cp $(XIOS_FONTS_NOTO_SRC)/doc/xios-fonts-noto/OFL.txt $(BUILD_WORK)/xios-fonts-noto/LICENSE
	install -m 0644 $(XIOS_FONTS_NOTO_SRC)/fonts/truetype/noto/*.ttf \
		$(BUILD_STAGE)/xios-fonts-noto$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fonts/truetype/noto/
	touch $(BUILD_WORK)/xios-fonts-noto/.build_complete
endif

xios-fonts-noto-package: xios-fonts-noto-stage
	rm -rf $(BUILD_DIST)/xios-fonts-noto
	mkdir -p $(BUILD_DIST)/xios-fonts-noto
	cp -a $(BUILD_STAGE)/xios-fonts-noto/. $(BUILD_DIST)/xios-fonts-noto/
	$(call PACK,xios-fonts-noto,DEB_XIOS_FONTS_NOTO_V)
	rm -rf $(BUILD_DIST)/xios-fonts-noto

.PHONY: xios-fonts-noto xios-fonts-noto-package
