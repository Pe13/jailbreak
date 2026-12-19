ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Thunar — XFCE file manager (+ libthunarx-3 plugin lib). gudev (udev) is Linux-only, so there are
# no volume events and no removable-media mounting: local browsing only. libnotify exists
# (libnotify4), but Thunar uses it only to announce device events, so --disable-notifications
# loses nothing without gudev. Built with +ios1 from this recipe; the published +ios2 predates it.
# NOTE: verify tarball case (`thunar` vs `Thunar`) at build.
SUBPROJECTS    += thunar
THUNAR_MAJOR_V := 4.16
THUNAR_VERSION := $(THUNAR_MAJOR_V).11
DEB_THUNAR_V   ?= $(THUNAR_VERSION)+ios3

thunar-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://archive.xfce.org/src/xfce/thunar/$(THUNAR_MAJOR_V)/thunar-$(THUNAR_VERSION).tar.bz2)
	$(call EXTRACT_TAR,thunar-$(THUNAR_VERSION).tar.bz2,thunar-$(THUNAR_VERSION),thunar)
	$(call DO_PATCH,thunar,thunar,-p1)

ifneq ($(wildcard $(BUILD_WORK)/thunar/.build_complete),)
thunar:
	@echo "Using previously built thunar."
else
thunar: thunar-setup gtk+3.0 gdk-pixbuf exo libxfce4util libxfce4ui
	cd $(BUILD_WORK)/thunar && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--disable-static \
		--disable-gtk-doc \
		--disable-introspection \
		--disable-debug \
		--disable-gudev \
		--disable-notifications
	+$(MAKE) -C $(BUILD_WORK)/thunar
	+$(MAKE) -C $(BUILD_WORK)/thunar install DESTDIR=$(BUILD_STAGE)/thunar
	$(call AFTER_BUILD,copy)
endif

thunar-package: thunar-stage
	rm -rf $(BUILD_DIST)/thunar
	mkdir -p $(BUILD_DIST)/thunar$(MEMO_PREFIX)
	cp -a $(BUILD_STAGE)/thunar$(MEMO_PREFIX)/. $(BUILD_DIST)/thunar$(MEMO_PREFIX)/

	rm -rf $(BUILD_DIST)/thunar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/thunar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig \
		$(BUILD_DIST)/thunar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.a \
		$(BUILD_DIST)/thunar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/gtk-doc

	$(call SIGN,thunar,general.xml)
	$(call PACK,thunar,DEB_THUNAR_V)
	rm -rf $(BUILD_DIST)/thunar

.PHONY: thunar thunar-package
