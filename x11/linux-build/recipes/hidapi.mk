ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS    += hidapi
HIDAPI_VERSION := 0.15.0
DEB_HIDAPI_V   ?= $(HIDAPI_VERSION)+ios1

hidapi-setup: setup
	$(call GITHUB_ARCHIVE,libusb,hidapi,$(HIDAPI_VERSION),hidapi-$(HIDAPI_VERSION))
	$(call EXTRACT_TAR,hidapi-$(HIDAPI_VERSION).tar.gz,hidapi-hidapi-$(HIDAPI_VERSION),hidapi)

ifneq ($(wildcard $(BUILD_WORK)/hidapi/.build_complete),)
hidapi:
	@echo "Using previously built hidapi."
else
hidapi: hidapi-setup
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/hidapi -B $(BUILD_WORK)/hidapi/build-static \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/hidapi/build-static
	+$(MAKE) -C $(BUILD_WORK)/hidapi/build-static install \
		DESTDIR="$(BUILD_STAGE)/hidapi"
	cmake -S $(BUILD_WORK)/hidapi -B $(BUILD_WORK)/hidapi/build \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON
	+$(MAKE) -C $(BUILD_WORK)/hidapi/build
	+$(MAKE) -C $(BUILD_WORK)/hidapi/build install \
		DESTDIR="$(BUILD_STAGE)/hidapi"
	$(call AFTER_BUILD,copy)
endif

hidapi-package: hidapi-stage
	# hidapi.mk Package Structure
	rm -rf $(BUILD_DIST)/libhidapi{0,-dev}
	mkdir -p $(BUILD_DIST)/libhidapi{0,-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# hidapi.mk Prep libhidapi0
	cp -a $(BUILD_STAGE)/hidapi/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libhidapi.0*.dylib $(BUILD_DIST)/libhidapi0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# hidapi.mk Prep libhidapi-dev
	cp -a $(BUILD_STAGE)/hidapi/. $(BUILD_DIST)/libhidapi-dev
	rm -f $(BUILD_DIST)/libhidapi-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libhidapi.0*.dylib

	# hidapi.mk Sign
	$(call SIGN,libhidapi0,general.xml)

	# hidapi.mk Make .debs
	$(call PACK,libhidapi0,DEB_HIDAPI_V)
	$(call PACK,libhidapi-dev,DEB_HIDAPI_V)

	# hidapi.mk Build cleanup
	rm -rf $(BUILD_DIST)/libhidapi{0,-dev}

.PHONY: hidapi hidapi-package
