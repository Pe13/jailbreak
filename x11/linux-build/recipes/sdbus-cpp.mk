ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# sdbus-c++ 2, the C++ D-Bus binding noctalia uses for every D-Bus service (ROADMAP R29,
# niri-noctalia.md). Built on basu (sd-bus without systemd); sd-event integration is
# compiled out upstream for basu. GitHub archive, sha256 fetched 2026-12-08.

SUBPROJECTS        += sdbus-cpp
SDBUS_CPP_VERSION  := 2.4.0
SDBUS_CPP_SHA256   := 83aa631f6a51646ef3e7b12bb0d2705ae2059ae96c593d493621f27da46338ec
DEB_SDBUS_CPP_V    ?= $(SDBUS_CPP_VERSION)+ios1

sdbus-cpp-setup: setup
	$(call GITHUB_ARCHIVE,Kistler-Group,sdbus-cpp,$(SDBUS_CPP_VERSION),v$(SDBUS_CPP_VERSION))
	$(call CHECKSUM_VERIFY,sha256,sdbus-cpp-$(SDBUS_CPP_VERSION).tar.gz,$(SDBUS_CPP_SHA256))
	$(call EXTRACT_TAR,sdbus-cpp-$(SDBUS_CPP_VERSION).tar.gz,sdbus-cpp-$(SDBUS_CPP_VERSION),sdbus-cpp)
	$(call DO_PATCH,sdbus-cpp,sdbus-cpp,-p1)

ifneq ($(wildcard $(BUILD_WORK)/sdbus-cpp/.build_complete),)
sdbus-cpp:
	@echo "Using previously built sdbus-cpp."
else
sdbus-cpp: sdbus-cpp-setup basu
	cd $(BUILD_WORK)/sdbus-cpp && cmake -B build . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		-DSDBUSCPP_SDBUS_LIB=basu \
		-DSDBUSCPP_BUILD_TESTS=OFF \
		-DSDBUSCPP_BUILD_CODEGEN=OFF \
		-DSDBUSCPP_BUILD_EXAMPLES=OFF \
		-DSDBUSCPP_BUILD_DOCS=OFF
	+$(MAKE) -C $(BUILD_WORK)/sdbus-cpp/build
	+$(MAKE) -C $(BUILD_WORK)/sdbus-cpp/build install \
		DESTDIR="$(BUILD_STAGE)/sdbus-cpp"
	$(call AFTER_BUILD,copy)
endif

sdbus-cpp-package: sdbus-cpp-stage
	rm -rf $(BUILD_DIST)/{libsdbus-c++2,libsdbus-c++-dev}
	mkdir -p $(BUILD_DIST)/{libsdbus-c++2,libsdbus-c++-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/sdbus-cpp/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libsdbus-c++.2*.dylib \
		$(BUILD_DIST)/libsdbus-c++2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/sdbus-cpp/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libsdbus-c++.dylib,pkgconfig,cmake} \
		$(BUILD_DIST)/libsdbus-c++-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/sdbus-cpp/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libsdbus-c++-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(call SIGN,libsdbus-c++2,general.xml)
	$(call PACK,libsdbus-c++2,DEB_SDBUS_CPP_V)
	$(call PACK,libsdbus-c++-dev,DEB_SDBUS_CPP_V)
	rm -rf $(BUILD_DIST)/{libsdbus-c++2,libsdbus-c++-dev}

.PHONY: sdbus-cpp sdbus-cpp-package
