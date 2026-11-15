ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += chromaprint
CHROMAPRINT_VERSION := 1.6.0
DEB_CHROMAPRINT_V   ?= $(CHROMAPRINT_VERSION)+ios1

chromaprint-setup: setup
	$(call GITHUB_ARCHIVE,acoustid,chromaprint,$(CHROMAPRINT_VERSION),v$(CHROMAPRINT_VERSION))
	$(call EXTRACT_TAR,chromaprint-$(CHROMAPRINT_VERSION).tar.gz,chromaprint-$(CHROMAPRINT_VERSION),chromaprint)
	mkdir -p $(BUILD_WORK)/chromaprint/build

ifneq ($(wildcard $(BUILD_WORK)/chromaprint/.build_complete),)
chromaprint:
	@echo "Using previously built chromaprint."
else
chromaprint: chromaprint-setup ffmpeg fftw
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/chromaprint -B $(BUILD_WORK)/chromaprint/build-static \
		$(DEFAULT_CMAKE_FLAGS) -DBUILD_TESTS=OFF \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/chromaprint/build-static
	+$(MAKE) -C $(BUILD_WORK)/chromaprint/build-static install \
		DESTDIR="$(BUILD_STAGE)/chromaprint"
	cd $(BUILD_WORK)/chromaprint/build && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_TESTS=OFF \
		-DBUILD_SHARED_LIBS=ON \
		..
	+$(MAKE) -C $(BUILD_WORK)/chromaprint/build
	+$(MAKE) -C $(BUILD_WORK)/chromaprint/build install \
		DESTDIR="$(BUILD_STAGE)/chromaprint"
	$(call AFTER_BUILD,copy)
endif

chromaprint-package: chromaprint-stage
	# chromaprint.mk Package Structure
	rm -rf $(BUILD_DIST)/libchromaprint1 $(BUILD_DIST)/libchromaprint-dev
	mkdir -p $(BUILD_DIST)/libchromaprint1 $(BUILD_DIST)/libchromaprint-dev

	# chromaprint.mk Prep libchromaprint-dev
	cp -a $(BUILD_STAGE)/chromaprint/. $(BUILD_DIST)/libchromaprint-dev

	# chromaprint.mk Prep libchromaprint1
	mkdir -p $(BUILD_DIST)/libchromaprint1/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libchromaprint-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libchromaprint.[0-9]*.dylib $(BUILD_DIST)/libchromaprint1/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libchromaprint-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libchromaprint-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# chromaprint.mk Sign
	$(call SIGN,libchromaprint1,general.xml)

	# chromaprint.mk Make .debs
	$(call PACK,libchromaprint1,DEB_CHROMAPRINT_V)
	$(call PACK,libchromaprint-dev,DEB_CHROMAPRINT_V)

	# chromaprint.mk Build cleanup
	rm -rf $(BUILD_DIST)/libchromaprint1 $(BUILD_DIST)/libchromaprint-dev

.PHONY: chromaprint chromaprint-package
