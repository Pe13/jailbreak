ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += libdjinterop
LIBDJINTEROP_VERSION := 0.24.3
DEB_LIBDJINTEROP_V   ?= $(LIBDJINTEROP_VERSION)+ios1

libdjinterop-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/libdjinterop-$(LIBDJINTEROP_VERSION).tar.gz,https://github.com/xsco/libdjinterop/archive/refs/tags/$(LIBDJINTEROP_VERSION).tar.gz)
	$(call EXTRACT_TAR,libdjinterop-$(LIBDJINTEROP_VERSION).tar.gz,libdjinterop-$(LIBDJINTEROP_VERSION),libdjinterop)

ifneq ($(wildcard $(BUILD_WORK)/libdjinterop/.build_complete),)
libdjinterop:
	@echo "Using previously built libdjinterop."
else
libdjinterop: libdjinterop-setup
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/libdjinterop -B $(BUILD_WORK)/libdjinterop/build-static \
		$(DEFAULT_CMAKE_FLAGS) -DCMAKE_CXX_FLAGS="$(CXXFLAGS) -Wno-error=deprecated-literal-operator" \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/libdjinterop/build-static
	+$(MAKE) -C $(BUILD_WORK)/libdjinterop/build-static install \
		DESTDIR="$(BUILD_STAGE)/libdjinterop"
	cmake -S $(BUILD_WORK)/libdjinterop -B $(BUILD_WORK)/libdjinterop/build \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		-DCMAKE_CXX_FLAGS="$(CXXFLAGS) -Wno-error=deprecated-literal-operator"
	+$(MAKE) -C $(BUILD_WORK)/libdjinterop/build
	+$(MAKE) -C $(BUILD_WORK)/libdjinterop/build install \
		DESTDIR="$(BUILD_STAGE)/libdjinterop"
	$(call AFTER_BUILD,copy)
endif

libdjinterop-package: libdjinterop-stage
	# libdjinterop.mk Package Structure
	rm -rf $(BUILD_DIST)/libdjinterop0 $(BUILD_DIST)/libdjinterop-dev
	mkdir -p $(BUILD_DIST)/libdjinterop0 $(BUILD_DIST)/libdjinterop-dev

	# libdjinterop.mk Prep libdjinterop-dev
	cp -a $(BUILD_STAGE)/libdjinterop/. $(BUILD_DIST)/libdjinterop-dev

	# libdjinterop.mk Prep libdjinterop0
	mkdir -p $(BUILD_DIST)/libdjinterop0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libdjinterop-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libdjinterop.[0-9]*.dylib $(BUILD_DIST)/libdjinterop0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libdjinterop-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libdjinterop-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# libdjinterop.mk Sign
	$(call SIGN,libdjinterop0,general.xml)

	# libdjinterop.mk Make .debs
	$(call PACK,libdjinterop0,DEB_LIBDJINTEROP_V)
	$(call PACK,libdjinterop-dev,DEB_LIBDJINTEROP_V)

	# libdjinterop.mk Build cleanup
	rm -rf $(BUILD_DIST)/libdjinterop0 $(BUILD_DIST)/libdjinterop-dev

.PHONY: libdjinterop libdjinterop-package
