ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += cairo
CAIRO_VERSION := 1.18.6
DEB_CAIRO_V   ?= $(CAIRO_VERSION)+ios1

# No autotools since 1.17.8. FreeType and fontconfig are off by default on Darwin, so they are named.
# Quartz needs ApplicationServices (macOS only). Upstream sets the dylibs' compatibility version to
# 1.0 (1.16 had 11603); iOS 16's dyld doesn't compare it (measured on the iPad, 2026-12-17).
cairo-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://cairographics.org/releases/cairo-$(CAIRO_VERSION).tar.xz)
	$(call EXTRACT_TAR,cairo-$(CAIRO_VERSION).tar.xz,cairo-$(CAIRO_VERSION),cairo)
	mkdir -p $(BUILD_WORK)/cairo/build
	echo -e "[host_machine]\n \
	system = 'darwin'\n \
	cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'\n \
	cpu = '$(MEMO_ARCH)'\n \
	endian = 'little'\n \
	[properties]\n \
	root = '$(BUILD_BASE)'\n \
	needs_exe_wrapper = true\n \
	ipc_rmid_deferred_release = false\n \
	[built-in options]\n \
	prefix ='$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'\n \
	[binaries]\n \
	c = '$(CC)'\n \
	cpp = '$(CXX)'\n \
	pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'\n" > $(BUILD_WORK)/cairo/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/cairo/.build_complete),)
cairo:
	@echo "Using previously built cairo."
else
cairo: cairo-setup freetype gettext fontconfig glib2.0 libpng16 liblzo2 libpixman libxcb libxrender libx11 libxext
	cd $(BUILD_WORK)/cairo/build && meson setup \
		--cross-file cross.txt \
		-Ddefault_library=both \
		-Dfontconfig=enabled \
		-Dfreetype=enabled \
		-Dpng=enabled \
		-Dzlib=enabled \
		-Dtee=enabled \
		-Dxcb=enabled \
		-Dxlib=enabled \
		-Dglib=enabled \
		-Dlzo=enabled \
		-Dquartz=disabled \
		-Ddwrite=disabled \
		-Dspectre=disabled \
		-Dsymbol-lookup=disabled \
		-Dtests=disabled \
		..
	+ninja -C $(BUILD_WORK)/cairo/build
	+DESTDIR="$(BUILD_STAGE)/cairo" ninja -C $(BUILD_WORK)/cairo/build install
	$(call AFTER_BUILD,copy)
endif

cairo-package: cairo-stage
	# cairo.mk Package Structure
	rm -rf $(BUILD_DIST)/libcairo2{,-dev} $(BUILD_DIST)/libcairo{-gobject,-script-interpreter}2 #$(BUILD_DIST)/cairo-perf-utils
	mkdir -p $(BUILD_DIST)/libcairo2{,-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libcairo{-gobject,-script-interpreter}2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib #\
		#$(BUILD_DIST)/cairo-perf-utils/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

	# cairo.mk Prep libcairo2
	cp -a $(BUILD_STAGE)/cairo/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libcairo.2.dylib $(BUILD_DIST)/libcairo2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# cairo.mk Prep libcairo-gobject2
	cp -a $(BUILD_STAGE)/cairo/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libcairo-gobject.2.dylib $(BUILD_DIST)/libcairo-gobject2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# cairo.mk Prep libcairo-script-interpreter2
	cp -a $(BUILD_STAGE)/cairo/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libcairo-script-interpreter.2.dylib $(BUILD_DIST)/libcairo-script-interpreter2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# cairo.mk Prep libcairo2-dev
	cp -a $(BUILD_STAGE)/cairo/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/!(cairo|*.2.dylib) $(BUILD_DIST)/libcairo2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/cairo/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include $(BUILD_DIST)/libcairo2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	# cairo.mk Prep cairo-perf-utils
	#cp -a $(BUILD_STAGE)/cairo/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/cairo-trace $(BUILD_DIST)/cairo-perf-utils/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

	# cairo.mk Sign
	$(call SIGN,libcairo2,general.xml)
	$(call SIGN,libcairo-gobject2,general.xml)
	$(call SIGN,libcairo-script-interpreter2,general.xml)
	#$(call SIGN,cairo-perf-utils,general.xml)

	# cairo.mk Make .debs
	$(call PACK,libcairo2,DEB_CAIRO_V)
	$(call PACK,libcairo2-dev,DEB_CAIRO_V)
	$(call PACK,libcairo-gobject2,DEB_CAIRO_V)
	$(call PACK,libcairo-script-interpreter2,DEB_CAIRO_V)
	#$(call PACK,cairo-perf-utils,DEB_CAIRO_V)

	# cairo.mk Build cleanup
	rm -rf $(BUILD_DIST)/libcairo2{,-dev} $(BUILD_DIST)/libcairo{-gobject,-script-interpreter}2 #$(BUILD_DIST)/cairo-perf-utils

.PHONY: cairo cairo-package
