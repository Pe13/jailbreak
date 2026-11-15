ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += taglib
TAGLIB_VERSION := 2.1.1
DEB_TAGLIB_V   ?= $(TAGLIB_VERSION)+ios1

taglib-setup: setup
	$(call GITHUB_ARCHIVE,taglib,taglib,$(TAGLIB_VERSION),v$(TAGLIB_VERSION))
	$(call EXTRACT_TAR,taglib-$(TAGLIB_VERSION).tar.gz,taglib-$(TAGLIB_VERSION),taglib)
	mkdir -p $(BUILD_WORK)/taglib/build

ifneq ($(wildcard $(BUILD_WORK)/taglib/.build_complete),)
taglib:
	@echo "Using previously built taglib."
else
taglib: taglib-setup utfcpp
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/taglib -B $(BUILD_WORK)/taglib/build-static \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/taglib/build-static
	+$(MAKE) -C $(BUILD_WORK)/taglib/build-static install \
		DESTDIR="$(BUILD_STAGE)/taglib"
	cd $(BUILD_WORK)/taglib/build && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		..
	+$(MAKE) -C $(BUILD_WORK)/taglib/build
	+$(MAKE) -C $(BUILD_WORK)/taglib/build install \
		DESTDIR="$(BUILD_STAGE)/taglib"
	$(call AFTER_BUILD,copy)
endif

taglib-package: taglib-stage
	# taglib.mk Package Structure
	rm -rf $(BUILD_DIST)/libtag2 $(BUILD_DIST)/libtag-dev
	mkdir -p $(BUILD_DIST)/libtag2 $(BUILD_DIST)/libtag-dev

	# taglib.mk Prep libtag-dev
	cp -a $(BUILD_STAGE)/taglib/. $(BUILD_DIST)/libtag-dev

	# taglib.mk Prep libtag2
	mkdir -p $(BUILD_DIST)/libtag2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libtag-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libtag.[0-9]*.dylib $(BUILD_DIST)/libtag2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	mv $(BUILD_DIST)/libtag-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libtag_c.[0-9]*.dylib $(BUILD_DIST)/libtag2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libtag-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libtag-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# taglib.mk Sign
	$(call SIGN,libtag2,general.xml)

	# taglib.mk Make .debs
	$(call PACK,libtag2,DEB_TAGLIB_V)
	$(call PACK,libtag-dev,DEB_TAGLIB_V)

	# taglib.mk Build cleanup
	rm -rf $(BUILD_DIST)/libtag2 $(BUILD_DIST)/libtag-dev

.PHONY: taglib taglib-package
