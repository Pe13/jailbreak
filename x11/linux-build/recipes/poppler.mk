ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# C++23 since 25.12, so it is compiled with the private libc++ headers (cxx-modern-libcxx.mk,
# fix strategy 8.26). The soname moves with most releases (libpoppler.167 for 26.12): it names the
# core package, and whatever links the core library (poppler-qt6, okular, kfilemetadata) is
# rebuilt with it. libpoppler-glib8 keeps its soname, so papers and zathura-pdf-poppler are not.
# 26.05 and later need cairo 1.18 and glib 2.80.
# glib bindings (libpoppler-glib) for Papers, and the command-line utils (poppler-utils:
# pdftoppm/pdfinfo for Luciole's PDF thumbnails and details); qt5/qt6/cpp frontends, tests,
# and the optional parts that would pull a new lib (nss/gpgme/libcurl/lcms/openjpeg/
# libtiff/boost) are off. lcms needs 2.14 (we have 2.12); libtiff 4.5 is met since 2026-12-17. Without
# openjpeg, JPEG 2000 images in a PDF are not drawn (as before).
# GObject-Introspection is OFF: Papers links poppler-glib directly, not via typelib.

SUBPROJECTS      += poppler
POPPLER_VERSION  := 26.12.0
POPPLER_SOV      := 167
DEB_POPPLER_V    ?= $(POPPLER_VERSION)+ios1

poppler-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://poppler.freedesktop.org/poppler-$(POPPLER_VERSION).tar.xz)
	$(call EXTRACT_TAR,poppler-$(POPPLER_VERSION).tar.xz,poppler-$(POPPLER_VERSION),poppler)

ifneq ($(wildcard $(BUILD_WORK)/poppler/.build_complete),)
poppler:
	@echo "Using previously built poppler."
else
poppler: poppler-setup $(WEBKIT_LIBCXX_DIR)/.complete brotli cairo fontconfig freetype glib2.0 harfbuzz libgtkintl libjpeg-turbo libpng16 zlib
	# Wipe the build dir so a prior crashed configure can't leave a poisoned CMake cache.
	rm -rf $(BUILD_WORK)/poppler/build
	cd $(BUILD_WORK)/poppler && cmake -B build \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_CXX_COMPILER=$(WEBKIT_LIBCXX_DIR)/bin/cxx \
		-DPKG_CONFIG_EXECUTABLE=$(BUILD_TOOLS)/cross-pkg-config \
		-DBUILD_SHARED_LIBS=ON \
		-DENABLE_GLIB=ON \
		-DENABLE_GOBJECT_INTROSPECTION=OFF \
		-DENABLE_QT5=OFF \
		-DENABLE_QT6=OFF \
		-DENABLE_CPP=OFF \
		-DENABLE_UTILS=ON \
		-DBUILD_GTK_TESTS=OFF \
		-DBUILD_QT5_TESTS=OFF \
		-DBUILD_QT6_TESTS=OFF \
		-DBUILD_CPP_TESTS=OFF \
		-DBUILD_MANUAL_TESTS=OFF \
		-DENABLE_BOOST=OFF \
		-DENABLE_NSS3=OFF \
		-DENABLE_GPGME=OFF \
		-DENABLE_LIBCURL=OFF \
		-DENABLE_LCMS=OFF \
		-DENABLE_LIBTIFF=OFF \
		-DENABLE_LIBOPENJPEG=OFF \
		-DENABLE_LIBJPEG=ON \
		-DENABLE_BROTLI=ON \
		-DENABLE_HARFBUZZ=ON \
		-DENABLE_ZLIB_UNCOMPRESS=OFF
	+$(MAKE) -C $(BUILD_WORK)/poppler/build
	+$(MAKE) -C $(BUILD_WORK)/poppler/build install DESTDIR="$(BUILD_STAGE)/poppler"
	$(call AFTER_BUILD,copy)
endif

poppler-package: poppler-stage
	rm -rf $(BUILD_DIST)/libpoppler$(POPPLER_SOV) $(BUILD_DIST)/libpoppler-glib8 $(BUILD_DIST)/libpoppler-dev \
		$(BUILD_DIST)/poppler-utils
	mkdir -p $(BUILD_DIST)/poppler-utils/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	mkdir -p $(BUILD_DIST)/libpoppler$(POPPLER_SOV)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libpoppler-glib8/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libpoppler-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libpoppler<N>: the core C++ dylib (real file + soname symlink). The glob's literal '.'
	# after "libpoppler" excludes libpoppler-glib.* (which begins "libpoppler-").
	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpoppler.*.dylib \
		$(BUILD_DIST)/libpoppler$(POPPLER_SOV)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpoppler-glib.*.dylib \
		$(BUILD_DIST)/libpoppler-glib8/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# -dev: headers, .pc files, the bare (unversioned) symlinks, and the gdk helper header.
	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libpoppler-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpoppler.dylib \
		$(BUILD_DIST)/libpoppler-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib 2>/dev/null || true
	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpoppler-glib.dylib \
		$(BUILD_DIST)/libpoppler-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib 2>/dev/null || true
	if [ -d "$(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig" ]; then \
		cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig \
			$(BUILD_DIST)/libpoppler-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib; \
	fi

	# poppler-utils: pdftoppm, pdfinfo, pdftotext, pdftocairo and the rest, with their man pages.
	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_DIST)/poppler-utils/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/poppler/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man \
		$(BUILD_DIST)/poppler-utils/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share

	$(call SIGN,libpoppler$(POPPLER_SOV),general.xml)
	$(call SIGN,libpoppler-glib8,general.xml)
	$(call SIGN,poppler-utils,general.xml)
	$(call PACK,libpoppler$(POPPLER_SOV),DEB_POPPLER_V)
	$(call PACK,libpoppler-glib8,DEB_POPPLER_V)
	$(call PACK,libpoppler-dev,DEB_POPPLER_V)
	$(call PACK,poppler-utils,DEB_POPPLER_V)
	rm -rf $(BUILD_DIST)/libpoppler$(POPPLER_SOV) $(BUILD_DIST)/libpoppler-glib8 $(BUILD_DIST)/libpoppler-dev \
		$(BUILD_DIST)/poppler-utils

.PHONY: poppler poppler-package
