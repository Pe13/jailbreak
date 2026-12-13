ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libc++experimental as a shared library: what clang's -fexperimental-library links
# (owner, 2026-12-13; x11/docs/handoff/ipad-toolchain-issues.md, T10 and question 5).
#   - Built from LLVM 22.1.6's libcxx/src, the version of the libc++ headers in the patched
#     iPhoneOS27.2 SDK (their time zone and PSTL headers are the same, byte for byte), with
#     the toolchain's ios-clang++, for iOS 16.0, against the system libc++.1.dylib. The SDK's
#     libc++ stubs list only what iOS 16.6 has, so a missing symbol fails the link here.
#   - Contents: the PSTL libdispatch backend (std::execution::par on GCD), the hardening
#     failure logger (observe semantic), and the C++20 time zone database (std::chrono
#     tzdb, zoned_time, utc_clock leap seconds). Apple's own libc++experimental.a, which
#     the SDK ships, has no time zone code: Apple builds libc++ without it.
#   - The time zone database: iOS's time zone updates ship tzdata.zi in /usr/share/zoneinfo
#     (-> /var/db/timezone/zoneinfo), but the OS image's copy has none, so the tzdata package
#     (tzdata.mk) installs one in the prefix; the newer of the two is read. The port also reads
#     the current zone from /var/db/timezone/localtime and, without leap-seconds.list, leap
#     seconds from zic's leapseconds file (x11/ports/libcxx-experimental/patches). The SDK
#     side, which declares the database, is x11/ports/ios-sdk/patches/0004.
#   - Versioned install name (libc++experimental.1.dylib) in its own package,
#     libc++experimental1; libc++experimental-dev has the link -lc++experimental finds
#     first, through the -L <prefix>/usr/lib the toolchain's clang wrapper adds.
#   - Marked dead-strippable (MH_DEAD_STRIPPABLE_DYLIB; it has no load-time side effects): a
#     program linked with -fexperimental-library that uses none of it doesn't load it, so
#     clang++ can pass the flag by default without every C++ program depending on it.

SUBPROJECTS                 += libcxx-experimental
LIBCXX_EXPERIMENTAL_VERSION := 22.1.6
LIBCXX_EXPERIMENTAL_SHA256  := 6e0b376a1f6d9873e7dfb09ae6e04b9c7024400f01733fa4c29be69d5c138bc2
DEB_LIBCXX_EXPERIMENTAL_V   ?= $(LIBCXX_EXPERIMENTAL_VERSION)+ios3

LIBCXX_EXPERIMENTAL_WORK    := $(BUILD_WORK)/libcxx-experimental
LIBCXX_EXPERIMENTAL_TARBALL := llvm-project-$(LIBCXX_EXPERIMENTAL_VERSION).src.tar.xz
LIBCXX_EXPERIMENTAL_LIB     := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
# Where the tzdata package's copy is (patch 0001): the prefix, or jbroot() on roothide.
ifneq (,$(findstring roothide,$(MEMO_TARGET)))
LIBCXX_EXPERIMENTAL_TZ      := -DXIOS_TZDB_JBROOT -I$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include
LIBCXX_EXPERIMENTAL_TZ_LIBS := -L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -lroothide
else
LIBCXX_EXPERIMENTAL_TZ      := -DXIOS_TZDB_PREFIX=$(MEMO_PREFIX)
LIBCXX_EXPERIMENTAL_TZ_LIBS :=
endif

libcxx-experimental-setup: setup
	@test -x $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ || { echo "Missing $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++: run x11/tools/install-swift-toolchain.sh"; exit 1; }
	@grep -q '_LIBCPP_HAS_TIME_ZONE_DATABASE 1' $(XIOS_SWIFT_SDK)/usr/include/c++/v1/__config_site || { echo "$(XIOS_SWIFT_SDK) lacks ios-sdk patch 0004: run x11/tools/install-swift-toolchain.sh"; exit 1; }
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/llvm/llvm-project/releases/download/llvmorg-$(LIBCXX_EXPERIMENTAL_VERSION)/$(LIBCXX_EXPERIMENTAL_TARBALL))
	$(call CHECKSUM_VERIFY,sha256,$(LIBCXX_EXPERIMENTAL_TARBALL),$(LIBCXX_EXPERIMENTAL_SHA256))
	# Only libcxx/src and the license, not the whole 1.5 GB tree.
	if [ ! -d $(LIBCXX_EXPERIMENTAL_WORK)/libcxx/src ]; then \
		mkdir -p $(LIBCXX_EXPERIMENTAL_WORK) && \
		tar -xJf $(BUILD_SOURCE)/$(LIBCXX_EXPERIMENTAL_TARBALL) -C $(LIBCXX_EXPERIMENTAL_WORK) --strip-components=1 \
			llvm-project-$(LIBCXX_EXPERIMENTAL_VERSION).src/libcxx/src \
			llvm-project-$(LIBCXX_EXPERIMENTAL_VERSION).src/libcxx/LICENSE.TXT; \
	fi
	$(call DO_PATCH,libcxx-experimental,libcxx-experimental,-p1)

ifneq ($(wildcard $(LIBCXX_EXPERIMENTAL_WORK)/.build_complete),)
libcxx-experimental:
	@echo "Using previously built libcxx-experimental."
else
libcxx-experimental: libcxx-experimental-setup
	unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS; \
	S=$(LIBCXX_EXPERIMENTAL_WORK)/libcxx/src B=$(LIBCXX_EXPERIMENTAL_WORK)/build && \
	rm -rf $$B && mkdir -p $$B && \
	for f in experimental/keep experimental/log_hardening_failure pstl/libdispatch \
		experimental/chrono_exception experimental/time_zone experimental/tzdb experimental/tzdb_list; do \
		$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ -std=c++23 -O2 -fPIC -fvisibility-inlines-hidden \
			-fexperimental-library -D_LIBCPP_BUILDING_LIBRARY -DNDEBUG -I$$S -I$$S/experimental \
			$(LIBCXX_EXPERIMENTAL_TZ) \
			-Wall -Wno-user-defined-literals -c $$S/$$f.cpp -o $$B/$$(basename $$f).o || exit 1; \
	done && \
	$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ -dynamiclib -o $$B/libc++experimental.1.dylib \
		-install_name $(LIBCXX_EXPERIMENTAL_LIB)/libc++experimental.1.dylib \
		-compatibility_version 1 -current_version $(LIBCXX_EXPERIMENTAL_VERSION) \
		-Wl,-mark_dead_strippable_dylib $$B/*.o $(LIBCXX_EXPERIMENTAL_TZ_LIBS)
	rm -rf $(BUILD_STAGE)/libcxx-experimental
	mkdir -p $(BUILD_STAGE)/libcxx-experimental$(LIBCXX_EXPERIMENTAL_LIB)
	cp -a $(LIBCXX_EXPERIMENTAL_WORK)/build/libc++experimental.1.dylib $(BUILD_STAGE)/libcxx-experimental$(LIBCXX_EXPERIMENTAL_LIB)/
	ln -sf libc++experimental.1.dylib $(BUILD_STAGE)/libcxx-experimental$(LIBCXX_EXPERIMENTAL_LIB)/libc++experimental.dylib
	touch $(LIBCXX_EXPERIMENTAL_WORK)/.build_complete
	# copy: into build_base, so ports built with -fexperimental-library (noctalia) link it.
	$(call AFTER_BUILD,copy)
endif

libcxx-experimental-package: libcxx-experimental
	# libcxx-experimental.mk Package Structure
	rm -rf $(BUILD_DIST)/libc++experimental{1,-dev}
	mkdir -p $(BUILD_DIST)/libc++experimental{1,-dev}$(LIBCXX_EXPERIMENTAL_LIB)
	cp -a $(BUILD_STAGE)/libcxx-experimental$(LIBCXX_EXPERIMENTAL_LIB)/libc++experimental.1.dylib $(BUILD_DIST)/libc++experimental1$(LIBCXX_EXPERIMENTAL_LIB)/
	cp -a $(BUILD_STAGE)/libcxx-experimental$(LIBCXX_EXPERIMENTAL_LIB)/libc++experimental.dylib $(BUILD_DIST)/libc++experimental-dev$(LIBCXX_EXPERIMENTAL_LIB)/

	# libcxx-experimental.mk Sign
	$(call SIGN,libc++experimental1,general.xml)

	# libcxx-experimental.mk Make .debs
	$(call PACK,libc++experimental1,DEB_LIBCXX_EXPERIMENTAL_V)
	$(call PACK,libc++experimental-dev,DEB_LIBCXX_EXPERIMENTAL_V)

	# libcxx-experimental.mk Build cleanup
	rm -rf $(BUILD_DIST)/libc++experimental{1,-dev}

.PHONY: libcxx-experimental libcxx-experimental-package
