ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Makes San Francisco the default X11 font. Data only: the payload is x11/packages/x11-fonts-sf.

SUBPROJECTS  += x11-fonts-sf
X11_FONTS_SF_VERSION := 1.0.0
DEB_X11_FONTS_SF_V   ?= $(X11_FONTS_SF_VERSION)

ifneq ($(wildcard $(BUILD_WORK)/x11-fonts-sf/.build_complete),)
x11-fonts-sf:
	@echo "Using previously built x11-fonts-sf."
else
x11-fonts-sf:
	rm -rf $(BUILD_STAGE)/x11-fonts-sf
	mkdir -p $(BUILD_WORK)/x11-fonts-sf $(BUILD_STAGE)/x11-fonts-sf/$(MEMO_PREFIX)
	cp -a $(XIOS_X11_DIR)/packages/x11-fonts-sf/var/jb/. $(BUILD_STAGE)/x11-fonts-sf/$(MEMO_PREFIX)/
	touch $(BUILD_WORK)/x11-fonts-sf/.build_complete
endif

x11-fonts-sf-package: x11-fonts-sf-stage
	rm -rf $(BUILD_DIST)/x11-fonts-sf
	mkdir -p $(BUILD_DIST)/x11-fonts-sf
	cp -a $(BUILD_STAGE)/x11-fonts-sf/. $(BUILD_DIST)/x11-fonts-sf/
	$(call PACK,x11-fonts-sf,DEB_X11_FONTS_SF_V)
	rm -rf $(BUILD_DIST)/x11-fonts-sf

.PHONY: x11-fonts-sf x11-fonts-sf-package
