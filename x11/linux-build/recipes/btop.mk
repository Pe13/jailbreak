ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# btop++ (the C++ successor of bpytop). Procursus's bpytop needs python3-psutil, which is not
# in our repo; btop is one native binary. Temperatures come from the IOHID thermal sensors
# (src/osx/sensors.cpp). Tested 2026-11-23: they read fine with the standard entitlements, as
# mobile and as root, so no HID entitlement is granted (it would also allow observing key events).
# btop 1.4 needs std::expected, views::split and ranges::to, which the iOS 16 SDK's libc++ 15
# headers lack. They are header-only, so btop compiles with the private libc++ 23 headers over
# the system libc++ dylib (cxx-modern-libcxx.mk, as kwin does) instead of a rewrite patch.
# The prerequisite is webkit-libcxx: this file is read before cxx-modern-libcxx.mk.
SUBPROJECTS  += btop
BTOP_VERSION := 1.4.8
DEB_BTOP_V   ?= $(BTOP_VERSION)+ios6

btop-setup: setup
	$(call GITHUB_ARCHIVE,aristocratos,btop,$(BTOP_VERSION),v$(BTOP_VERSION))
	$(call EXTRACT_TAR,btop-$(BTOP_VERSION).tar.gz,btop-$(BTOP_VERSION),btop)
	$(call DO_PATCH,btop,btop,-p1)

ifneq ($(wildcard $(BUILD_WORK)/btop/.build_complete),)
btop:
	@echo "Using previously built btop."
else
btop: btop-setup webkit-libcxx
	mkdir -p $(BUILD_WORK)/btop/build
	cd $(BUILD_WORK)/btop/build && cmake .. \
		-G Ninja \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_CXX_COMPILER=$(WEBKIT_LIBCXX_DIR)/bin/cxx \
		-DBTOP_STATIC=OFF \
		-DBTOP_LTO=OFF \
		-DBTOP_GPU=OFF \
		-DBTOP_RSMI_STATIC=OFF \
		-DBUILD_TESTING=OFF
	+ninja -C $(BUILD_WORK)/btop/build
	+DESTDIR="$(BUILD_STAGE)/btop" ninja -C $(BUILD_WORK)/btop/build install
	$(call AFTER_BUILD)
endif

btop-package: btop-stage
	# btop.mk Package Structure
	rm -rf $(BUILD_DIST)/btop
	mkdir -p $(BUILD_DIST)/btop
	cp -a $(BUILD_STAGE)/btop/. $(BUILD_DIST)/btop

	# btop.mk Sign
	$(call SIGN,btop,general.xml)

	# btop.mk Make .debs
	$(call PACK,btop,DEB_BTOP_V)

	# btop.mk Build cleanup
	rm -rf $(BUILD_DIST)/btop

.PHONY: btop btop-package
