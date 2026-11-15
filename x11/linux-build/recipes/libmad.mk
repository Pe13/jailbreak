ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += libmad
LIBMAD_VERSION := 0.16.4
DEB_LIBMAD_V   ?= $(LIBMAD_VERSION)+ios1

libmad-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/libmad-$(LIBMAD_VERSION).tar.gz,https://codeberg.org/tenacityteam/libmad/archive/$(LIBMAD_VERSION).tar.gz)
	$(call EXTRACT_TAR,libmad-$(LIBMAD_VERSION).tar.gz,libmad-$(LIBMAD_VERSION),libmad)
	mkdir -p $(BUILD_WORK)/libmad/build

ifneq ($(wildcard $(BUILD_WORK)/libmad/.build_complete),)
libmad:
	@echo "Using previously built libmad."
else
libmad: libmad-setup
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/libmad -B $(BUILD_WORK)/libmad/build-static \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/libmad/build-static
	+$(MAKE) -C $(BUILD_WORK)/libmad/build-static install \
		DESTDIR="$(BUILD_STAGE)/libmad"
	cd $(BUILD_WORK)/libmad/build && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		..
	+$(MAKE) -C $(BUILD_WORK)/libmad/build
	+$(MAKE) -C $(BUILD_WORK)/libmad/build install \
		DESTDIR="$(BUILD_STAGE)/libmad"
	$(call AFTER_BUILD,copy)
endif

libmad-package: libmad-stage
	# libmad.mk Package Structure
	rm -rf $(BUILD_DIST)/libmad0 $(BUILD_DIST)/libmad-dev
	mkdir -p $(BUILD_DIST)/libmad0 $(BUILD_DIST)/libmad-dev

	# libmad.mk Prep libmad-dev
	cp -a $(BUILD_STAGE)/libmad/. $(BUILD_DIST)/libmad-dev

	# libmad.mk Prep libmad0
	mkdir -p $(BUILD_DIST)/libmad0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libmad-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libmad.[0-9]*.dylib $(BUILD_DIST)/libmad0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libmad-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libmad-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# libmad.mk Sign
	$(call SIGN,libmad0,general.xml)

	# libmad.mk Make .debs
	$(call PACK,libmad0,DEB_LIBMAD_V)
	$(call PACK,libmad-dev,DEB_LIBMAD_V)

	# libmad.mk Build cleanup
	rm -rf $(BUILD_DIST)/libmad0 $(BUILD_DIST)/libmad-dev

.PHONY: libmad libmad-package
