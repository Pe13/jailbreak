ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# swift-driver 6.4.3 for the iPad (ROADMAP R24, D8 next step 1): the Swift driver in Swift,
# which swift-toolchain's swiftc runs when it finds bin/swift-driver next to it (without it,
# swiftc warns "using (deprecated) legacy driver"). Also what SwiftPM builds on later.
#   - Cross-built with CMake exactly as swift-toolchain's iOS stage: the host cross toolchain's
#     ios-swiftc and ios-clang (patched iPhoneOS27.2 SDK, iOS 16.0).
#   - Dependencies, at the versions swift 6.4.3's update-checkout config pins: llbuild,
#     swift-tools-support-core (release tag) and swift-argument-parser 1.6.1. All are
#     built as static libraries, so the package holds only the commands.
#   - Installs into swift-toolchain's tree (lib/swift-6.4.3/bin), where swiftc looks.

SUBPROJECTS              += swift-driver
SWIFT_DRIVER_VERSION     := 6.4.3
SWIFT_DRIVER_TAG         := swift-$(SWIFT_DRIVER_VERSION)-RELEASE
SWIFT_DRIVER_ARGP_V      := 1.6.1
DEB_SWIFT_DRIVER_V       ?= $(SWIFT_DRIVER_VERSION)+ios2

SWIFT_DRIVER_WORK        := $(BUILD_WORK)/swift-driver
SWIFT_DRIVER_PREFIX      := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/swift-$(SWIFT_DRIVER_VERSION)
SWIFT_DRIVER_TARGET      := arm64-apple-ios$(IPHONEOS_DEPLOYMENT_TARGET)
# The iOS CMake setup of swift-toolchain.mk (step 2), minus LLVM's own options.
SWIFT_DRIVER_CMAKE       := cmake -G Ninja \
	-DCMAKE_BUILD_TYPE=Release \
	-DBUILD_SHARED_LIBS=OFF \
	-DBUILD_TESTING=OFF \
	-DCMAKE_CROSSCOMPILING=ON \
	-DCMAKE_SYSTEM_NAME=Darwin \
	-DCMAKE_SYSTEM_PROCESSOR=arm64 \
	-DCMAKE_OSX_SYSROOT="$(XIOS_SWIFT_SDK)" \
	-DCMAKE_OSX_ARCHITECTURES=arm64 \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET) \
	-DCMAKE_C_COMPILER="$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang" \
	-DCMAKE_CXX_COMPILER="$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++" \
	-DCMAKE_C_FLAGS="" \
	-DCMAKE_CXX_FLAGS="" \
	-DCMAKE_Swift_COMPILER="$(XIOS_SWIFTC)" \
	-DCMAKE_Swift_COMPILER_TARGET=$(SWIFT_DRIVER_TARGET) \
	-DCMAKE_AR="$(shell command -v $(AR))" \
	-DCMAKE_RANLIB="$(shell command -v $(RANLIB))" \
	-DCMAKE_LIBTOOL="$(shell command -v $(LIBTOOL))" \
	-DCMAKE_INSTALL_NAME_TOOL="$(shell command -v $(I_N_T))" \
	-DCMAKE_FIND_ROOT_PATH="$(XIOS_SWIFT_SDK)" \
	-DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \
	-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
	-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY \
	-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=BOTH \
	-DCMAKE_INSTALL_PREFIX=$(SWIFT_DRIVER_PREFIX) \
	-DCMAKE_INSTALL_RPATH="$(SWIFT_DRIVER_PREFIX)/lib;$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib;/usr/lib/swift" \
	-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON

swift-driver-setup: setup
	@test -x $(XIOS_SWIFTC) || { echo "Missing $(XIOS_SWIFTC): run x11/tools/install-swift-toolchain.sh"; exit 1; }
	$(call GITHUB_ARCHIVE,swiftlang,swift-driver,$(SWIFT_DRIVER_VERSION),$(SWIFT_DRIVER_TAG),swiftdrv-swift-driver)
	$(call GITHUB_ARCHIVE,swiftlang,swift-llbuild,$(SWIFT_DRIVER_VERSION),$(SWIFT_DRIVER_TAG),swiftdrv-swift-llbuild)
	$(call GITHUB_ARCHIVE,swiftlang,swift-tools-support-core,$(SWIFT_DRIVER_VERSION),$(SWIFT_DRIVER_TAG),swiftdrv-swift-tools-support-core)
	$(call GITHUB_ARCHIVE,apple,swift-argument-parser,$(SWIFT_DRIVER_ARGP_V),$(SWIFT_DRIVER_ARGP_V),swiftdrv-swift-argument-parser)
	$(call EXTRACT_TAR,swiftdrv-swift-driver-$(SWIFT_DRIVER_VERSION).tar.gz,swift-driver-$(SWIFT_DRIVER_TAG),swift-driver)
	$(call EXTRACT_TAR,swiftdrv-swift-llbuild-$(SWIFT_DRIVER_VERSION).tar.gz,swift-llbuild-$(SWIFT_DRIVER_TAG),swift-driver/llbuild)
	$(call EXTRACT_TAR,swiftdrv-swift-tools-support-core-$(SWIFT_DRIVER_VERSION).tar.gz,swift-tools-support-core-$(SWIFT_DRIVER_TAG),swift-driver/swift-tools-support-core)
	$(call EXTRACT_TAR,swiftdrv-swift-argument-parser-$(SWIFT_DRIVER_ARGP_V).tar.gz,swift-argument-parser-$(SWIFT_DRIVER_ARGP_V),swift-driver/swift-argument-parser)
	$(call DO_PATCH,swift-driver,swift-driver,-p1)

ifneq ($(wildcard $(SWIFT_DRIVER_WORK)/.build_complete),)
swift-driver:
	@echo "Using previously built swift-driver."
else
swift-driver: swift-driver-setup
	# Order and options as swift-driver's Utilities/build-script-helper.py: llbuild (its
	# library products and Swift bindings only), TSC, ArgumentParser, then the driver,
	# each finding the previous ones through their exported CMake config in the build tree.
	unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS; \
	B=$(SWIFT_DRIVER_WORK)/build && mkdir -p $$B/{llbuild,tsc,argp,driver} && \
	cd $$B/llbuild && $(SWIFT_DRIVER_CMAKE) -DLLBUILD_SUPPORT_BINDINGS=Swift \
		-DSQLite3_INCLUDE_DIR="$(XIOS_SWIFT_SDK)/usr/include" \
		-DSQLite3_LIBRARY="$(XIOS_SWIFT_SDK)/usr/lib/libsqlite3.tbd" \
		$(SWIFT_DRIVER_WORK)/llbuild && ninja products/all && \
	cd $$B/tsc && $(SWIFT_DRIVER_CMAKE) $(SWIFT_DRIVER_WORK)/swift-tools-support-core && ninja && \
	cd $$B/argp && $(SWIFT_DRIVER_CMAKE) -DBUILD_EXAMPLES=NO $(SWIFT_DRIVER_WORK)/swift-argument-parser && ninja && \
	cd $$B/driver && $(SWIFT_DRIVER_CMAKE) \
		-DLLBuild_DIR=$$B/llbuild/cmake/modules \
		-DTSC_DIR=$$B/tsc/cmake/modules \
		-DArgumentParser_DIR=$$B/argp/cmake/modules \
		$(SWIFT_DRIVER_WORK) && ninja
	rm -rf $(BUILD_STAGE)/swift-driver
	mkdir -p $(BUILD_STAGE)/swift-driver$(SWIFT_DRIVER_PREFIX)/bin
	cp -a $(SWIFT_DRIVER_WORK)/build/driver/bin/{swift-driver,swift-help,swift-build-sdk-interfaces} \
		$(BUILD_STAGE)/swift-driver$(SWIFT_DRIVER_PREFIX)/bin/
	$(call AFTER_BUILD)
endif

swift-driver-package: swift-driver
	# swift-driver.mk Package Structure
	rm -rf $(BUILD_DIST)/swift-driver-$(SWIFT_DRIVER_VERSION)
	cp -a $(BUILD_STAGE)/swift-driver $(BUILD_DIST)/swift-driver-$(SWIFT_DRIVER_VERSION)

	# swift-driver.mk Sign
	$(call SIGN,swift-driver-$(SWIFT_DRIVER_VERSION),general.xml)

	# swift-driver.mk Make .debs
	$(call PACK,swift-driver-$(SWIFT_DRIVER_VERSION),DEB_SWIFT_DRIVER_V)

	# swift-driver.mk Build cleanup
	rm -rf $(BUILD_DIST)/swift-driver-$(SWIFT_DRIVER_VERSION)

.PHONY: swift-driver swift-driver-package
