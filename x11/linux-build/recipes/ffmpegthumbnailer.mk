ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# ffmpegthumbnailer: a small video thumbnailer on FFmpeg's libraries. Luciole runs it (when
# present) to draw the film-strip border on the video frame it already took with ffmpeg
# (owner request 2026-12-10, question 41; x11/docs/handoff/niri-noctalia.md, "Session 11").
# PNG and JPEG output; no GIO (local files only), no .thumbnailer registration (Luciole's
# installed-thumbnailer path needs bubblewrap, which iOS lacks).
# Source: the GitHub tag archive, sha256 as fetched 2026-12-10.

SUBPROJECTS               += ffmpegthumbnailer
FFMPEGTHUMBNAILER_VERSION := 2.4.2
FFMPEGTHUMBNAILER_SHA256  := 56816a9e3f9fc2a86d37cbc970933f826937ddc4e48733748085ca72ffa776d6
FFMPEGTHUMBNAILER_SOV     := 5
DEB_FFMPEGTHUMBNAILER_V   ?= $(FFMPEGTHUMBNAILER_VERSION)+ios1

ffmpegthumbnailer-setup: setup
	$(call GITHUB_ARCHIVE,dirkvdb,ffmpegthumbnailer,$(FFMPEGTHUMBNAILER_VERSION),v$(FFMPEGTHUMBNAILER_VERSION))
	$(call CHECKSUM_VERIFY,sha256,ffmpegthumbnailer-$(FFMPEGTHUMBNAILER_VERSION).tar.gz,$(FFMPEGTHUMBNAILER_SHA256))
	$(call EXTRACT_TAR,ffmpegthumbnailer-$(FFMPEGTHUMBNAILER_VERSION).tar.gz,ffmpegthumbnailer-$(FFMPEGTHUMBNAILER_VERSION),ffmpegthumbnailer)

ifneq ($(wildcard $(BUILD_WORK)/ffmpegthumbnailer/.build_complete),)
ffmpegthumbnailer:
	@echo "Using previously built ffmpegthumbnailer."
else
ffmpegthumbnailer: ffmpegthumbnailer-setup ffmpeg libpng16 libjpeg-turbo
	rm -rf $(BUILD_WORK)/ffmpegthumbnailer/build
	cd $(BUILD_WORK)/ffmpegthumbnailer && cmake -B build . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DPKG_CONFIG_EXECUTABLE=$(BUILD_TOOLS)/cross-pkg-config \
		-DENABLE_SHARED=ON \
		-DENABLE_STATIC=OFF \
		-DENABLE_TESTS=OFF \
		-DENABLE_GIO=OFF \
		-DENABLE_THUMBNAILER=OFF \
		-DENABLE_AUDIO_THUMBNAILER=OFF
	+$(MAKE) -C $(BUILD_WORK)/ffmpegthumbnailer/build
	+$(MAKE) -C $(BUILD_WORK)/ffmpegthumbnailer/build install \
		DESTDIR="$(BUILD_STAGE)/ffmpegthumbnailer"
	$(call AFTER_BUILD,copy)
endif

ffmpegthumbnailer-package: ffmpegthumbnailer-stage
	rm -rf $(BUILD_DIST)/{ffmpegthumbnailer,libffmpegthumbnailer$(FFMPEGTHUMBNAILER_SOV),libffmpegthumbnailer-dev}
	mkdir -p $(BUILD_DIST)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share \
		$(BUILD_DIST)/{libffmpegthumbnailer$(FFMPEGTHUMBNAILER_SOV),libffmpegthumbnailer-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_DIST)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man \
		$(BUILD_DIST)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	cp -a $(BUILD_STAGE)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libffmpegthumbnailer.$(FFMPEGTHUMBNAILER_SOV)*.dylib \
		$(BUILD_DIST)/libffmpegthumbnailer$(FFMPEGTHUMBNAILER_SOV)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libffmpegthumbnailer.dylib,pkgconfig} \
		$(BUILD_DIST)/libffmpegthumbnailer-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/ffmpegthumbnailer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libffmpegthumbnailer-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(call SIGN,ffmpegthumbnailer,general.xml)
	$(call SIGN,libffmpegthumbnailer$(FFMPEGTHUMBNAILER_SOV),general.xml)
	$(call PACK,ffmpegthumbnailer,DEB_FFMPEGTHUMBNAILER_V)
	$(call PACK,libffmpegthumbnailer$(FFMPEGTHUMBNAILER_SOV),DEB_FFMPEGTHUMBNAILER_V)
	$(call PACK,libffmpegthumbnailer-dev,DEB_FFMPEGTHUMBNAILER_V)
	rm -rf $(BUILD_DIST)/{ffmpegthumbnailer,libffmpegthumbnailer$(FFMPEGTHUMBNAILER_SOV),libffmpegthumbnailer-dev}

.PHONY: ffmpegthumbnailer ffmpegthumbnailer-package
