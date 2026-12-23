ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libjxl, the JPEG XL reference codec (libjxl, libjxl_threads, libjxl_cms). Needed by
# noctalia (ROADMAP R29) for JXL images and screenshot encoding. Uses the system Highway,
# Brotli and Little CMS (skcms off), no tools, tests or docs. The GdkPixbuf plugin is its own
# package, libjxl-gdk-pixbuf: GNOME and GTK programs load JXL images through it. GitHub archive (no
# submodules, none needed with the system deps), sha256 fetched 2026-12-08.

SUBPROJECTS     += libjxl
LIBJXL_VERSION  := 0.13.0
LIBJXL_SOV      := 0.13
LIBJXL_SHA256   := 24d18c9af2d1f5a17730b3f8d3f70a5c16e5ac303f5d9d5fe9dc00cf7ca82af2
DEB_LIBJXL_V    ?= $(LIBJXL_VERSION)+ios2

libjxl-setup: setup
	$(call GITHUB_ARCHIVE,libjxl,libjxl,$(LIBJXL_VERSION),v$(LIBJXL_VERSION))
	$(call CHECKSUM_VERIFY,sha256,libjxl-$(LIBJXL_VERSION).tar.gz,$(LIBJXL_SHA256))
	$(call EXTRACT_TAR,libjxl-$(LIBJXL_VERSION).tar.gz,libjxl-$(LIBJXL_VERSION),libjxl)

ifneq ($(wildcard $(BUILD_WORK)/libjxl/.build_complete),)
libjxl:
	@echo "Using previously built libjxl."
else
libjxl: libjxl-setup highway brotli lcms2 glib2.0 gdk-pixbuf
	cd $(BUILD_WORK)/libjxl && cmake -B build . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		-DBUILD_TESTING=OFF \
		-DJPEGXL_FORCE_SYSTEM_HWY=ON \
		-DJPEGXL_FORCE_SYSTEM_BROTLI=ON \
		-DJPEGXL_FORCE_SYSTEM_LCMS2=ON \
		-DJPEGXL_ENABLE_SKCMS=OFF \
		-DJPEGXL_ENABLE_TOOLS=OFF \
		-DJPEGXL_ENABLE_DEVTOOLS=OFF \
		-DJPEGXL_ENABLE_BENCHMARK=OFF \
		-DJPEGXL_ENABLE_EXAMPLES=OFF \
		-DJPEGXL_ENABLE_FUZZERS=OFF \
		-DJPEGXL_ENABLE_JNI=OFF \
		-DJPEGXL_ENABLE_SJPEG=OFF \
		-DJPEGXL_ENABLE_OPENEXR=OFF \
		-DJPEGXL_ENABLE_PLUGINS=ON \
		-DJPEGXL_ENABLE_PLUGIN_GDKPIXBUF=ON \
		-DJPEGXL_ENABLE_PLUGIN_MIME=OFF \
		-DJPEGXL_ENABLE_VIEWERS=OFF \
		-DJPEGXL_ENABLE_DOXYGEN=OFF \
		-DJPEGXL_ENABLE_MANPAGES=OFF \
		-DJPEGXL_ENABLE_TCMALLOC=OFF \
		-DJPEGXL_BUNDLE_LIBPNG=OFF
	+$(MAKE) -C $(BUILD_WORK)/libjxl/build
	+$(MAKE) -C $(BUILD_WORK)/libjxl/build install \
		DESTDIR="$(BUILD_STAGE)/libjxl"
	$(call AFTER_BUILD,copy)
endif

libjxl-package: libjxl-stage
	rm -rf $(BUILD_DIST)/{libjxl$(LIBJXL_SOV),libjxl-dev,libjxl-gdk-pixbuf}
	mkdir -p $(BUILD_DIST)/{libjxl$(LIBJXL_SOV),libjxl-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libjxl-gdk-pixbuf/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib/gdk-pixbuf-2.0/2.10.0/loaders,share/thumbnailers}
	cp -a $(BUILD_STAGE)/libjxl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libjxl*.$(LIBJXL_SOV)*.dylib \
		$(BUILD_DIST)/libjxl$(LIBJXL_SOV)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libjxl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libjxl.dylib,libjxl_threads.dylib,libjxl_cms.dylib,pkgconfig} \
		$(BUILD_DIST)/libjxl-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libjxl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libjxl-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	# The plugin's CMake asks pkg-config for the loader directory, which may come with build_base in front.
	cp -a $$(find $(BUILD_STAGE)/libjxl -name 'libpixbufloader-jxl.*' -type f) \
		$(BUILD_DIST)/libjxl-gdk-pixbuf/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/gdk-pixbuf-2.0/2.10.0/loaders/libpixbufloader-jxl.so
	sed 's|/usr/bin/|$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/|' $(BUILD_WORK)/libjxl/plugins/gdk-pixbuf/jxl.thumbnailer \
		> $(BUILD_DIST)/libjxl-gdk-pixbuf/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/thumbnailers/jxl.thumbnailer
	$(call SIGN,libjxl$(LIBJXL_SOV),general.xml)
	$(call SIGN,libjxl-gdk-pixbuf,general.xml)
	$(call PACK,libjxl$(LIBJXL_SOV),DEB_LIBJXL_V)
	$(call PACK,libjxl-dev,DEB_LIBJXL_V)
	$(call PACK,libjxl-gdk-pixbuf,DEB_LIBJXL_V)
	rm -rf $(BUILD_DIST)/{libjxl$(LIBJXL_SOV),libjxl-dev,libjxl-gdk-pixbuf}

.PHONY: libjxl libjxl-package
