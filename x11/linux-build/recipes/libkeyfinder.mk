ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += libkeyfinder
LIBKEYFINDER_VERSION := 2.2.8
DEB_LIBKEYFINDER_V   ?= $(LIBKEYFINDER_VERSION)+ios1

libkeyfinder-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/libkeyfinder-$(LIBKEYFINDER_VERSION).tar.gz,https://github.com/mixxxdj/libkeyfinder/archive/refs/tags/$(LIBKEYFINDER_VERSION).tar.gz)
	$(call EXTRACT_TAR,libkeyfinder-$(LIBKEYFINDER_VERSION).tar.gz,libkeyfinder-$(LIBKEYFINDER_VERSION),libkeyfinder)

ifneq ($(wildcard $(BUILD_WORK)/libkeyfinder/.build_complete),)
libkeyfinder:
	@echo "Using previously built libkeyfinder."
else
libkeyfinder: libkeyfinder-setup fftw
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/libkeyfinder -B $(BUILD_WORK)/libkeyfinder/build-static \
		$(DEFAULT_CMAKE_FLAGS) -DBUILD_TESTING=OFF \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/libkeyfinder/build-static
	+$(MAKE) -C $(BUILD_WORK)/libkeyfinder/build-static install \
		DESTDIR="$(BUILD_STAGE)/libkeyfinder"
	cmake -S $(BUILD_WORK)/libkeyfinder -B $(BUILD_WORK)/libkeyfinder/build \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		-DBUILD_TESTING=OFF
	+$(MAKE) -C $(BUILD_WORK)/libkeyfinder/build
	+$(MAKE) -C $(BUILD_WORK)/libkeyfinder/build install \
		DESTDIR="$(BUILD_STAGE)/libkeyfinder"
	$(call AFTER_BUILD,copy)
endif

libkeyfinder-package: libkeyfinder-stage
	# libkeyfinder.mk Package Structure
	rm -rf $(BUILD_DIST)/libkeyfinder2 $(BUILD_DIST)/libkeyfinder-dev
	mkdir -p $(BUILD_DIST)/libkeyfinder2 $(BUILD_DIST)/libkeyfinder-dev

	# libkeyfinder.mk Prep libkeyfinder-dev
	cp -a $(BUILD_STAGE)/libkeyfinder/. $(BUILD_DIST)/libkeyfinder-dev

	# libkeyfinder.mk Prep libkeyfinder2
	mkdir -p $(BUILD_DIST)/libkeyfinder2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libkeyfinder-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libkeyfinder.[0-9]*.dylib $(BUILD_DIST)/libkeyfinder2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libkeyfinder-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libkeyfinder-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# libkeyfinder.mk Sign
	$(call SIGN,libkeyfinder2,general.xml)

	# libkeyfinder.mk Make .debs
	$(call PACK,libkeyfinder2,DEB_LIBKEYFINDER_V)
	$(call PACK,libkeyfinder-dev,DEB_LIBKEYFINDER_V)

	# libkeyfinder.mk Build cleanup
	rm -rf $(BUILD_DIST)/libkeyfinder2 $(BUILD_DIST)/libkeyfinder-dev

.PHONY: libkeyfinder libkeyfinder-package
