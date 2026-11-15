ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += soundtouch
SOUNDTOUCH_VERSION := 2.4.0
DEB_SOUNDTOUCH_V   ?= $(SOUNDTOUCH_VERSION)+ios1

soundtouch-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.surina.net/soundtouch/soundtouch-$(SOUNDTOUCH_VERSION).tar.gz)
	$(call EXTRACT_TAR,soundtouch-$(SOUNDTOUCH_VERSION).tar.gz,soundtouch-$(SOUNDTOUCH_VERSION),soundtouch)
	mkdir -p $(BUILD_WORK)/soundtouch/build

ifneq ($(wildcard $(BUILD_WORK)/soundtouch/.build_complete),)
soundtouch:
	@echo "Using previously built soundtouch."
else
soundtouch: soundtouch-setup
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/soundtouch -B $(BUILD_WORK)/soundtouch/build-static \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/soundtouch/build-static
	+$(MAKE) -C $(BUILD_WORK)/soundtouch/build-static install \
		DESTDIR="$(BUILD_STAGE)/soundtouch"
	cd $(BUILD_WORK)/soundtouch/build && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		..
	+$(MAKE) -C $(BUILD_WORK)/soundtouch/build
	+$(MAKE) -C $(BUILD_WORK)/soundtouch/build install \
		DESTDIR="$(BUILD_STAGE)/soundtouch"
	$(call AFTER_BUILD,copy)
endif

soundtouch-package: soundtouch-stage
	# soundtouch.mk Package Structure
	rm -rf $(BUILD_DIST)/libsoundtouch2 $(BUILD_DIST)/libsoundtouch-dev
	mkdir -p $(BUILD_DIST)/libsoundtouch2 $(BUILD_DIST)/libsoundtouch-dev

	# soundtouch.mk Prep libsoundtouch-dev
	cp -a $(BUILD_STAGE)/soundtouch/. $(BUILD_DIST)/libsoundtouch-dev

	# soundtouch.mk Prep libsoundtouch2
	mkdir -p $(BUILD_DIST)/libsoundtouch2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libsoundtouch-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libSoundTouch.[0-9]*.dylib $(BUILD_DIST)/libsoundtouch2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libsoundtouch-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libsoundtouch-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# soundtouch.mk Sign
	$(call SIGN,libsoundtouch2,general.xml)
	$(call SIGN,libsoundtouch-dev,general.xml)

	# soundtouch.mk Make .debs
	$(call PACK,libsoundtouch2,DEB_SOUNDTOUCH_V)
	$(call PACK,libsoundtouch-dev,DEB_SOUNDTOUCH_V)

	# soundtouch.mk Build cleanup
	rm -rf $(BUILD_DIST)/libsoundtouch2 $(BUILD_DIST)/libsoundtouch-dev

.PHONY: soundtouch soundtouch-package
