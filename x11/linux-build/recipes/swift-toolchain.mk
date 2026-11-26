ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Swift 6.4.3 and its clang (LLVM 21, swiftlang/llvm-project) built to run on the iPad
# (ROADMAP R24, D8). Started from Procursus's llvm.mk (Swift 5.9.2, macOS hosts only),
# rewritten for a Linux host:
#   - The Swift parts of the compiler (SwiftCompilerSources, swift-syntax, the macro
#     plugin server) are built by the host cross compiler, $(XIOS_SWIFTC), from
#     x11/tools/install-swift-toolchain.sh (BOOTSTRAPPING_MODE=HOSTTOOLS). They link
#     against the iPad's own /usr/lib/swift.
#   - The iOS standard library is not built: the toolchain ships Apple's iphoneos
#     resource dir from swift.org's macOS package (owner's OK, 2026-11-26).
#   - A small native stage builds only the tools that must run here during the build:
#     llvm-tblgen, clang-tblgen, swift-def-to-strings-converter, swift-serialize-diagnostics,
#     swift-compatibility-symbols.
#   - Not yet: packaging (-package), lldb, clang-tools-extra, swift-driver, SwiftPM.
#   - Target C and C++ use the toolchain's clang 21 and the patched iPhoneOS27.2 SDK, the
#     same headers swiftc's C++ interop sees, with iOS 16.0 as the deployment target.

SUBPROJECTS                 += swift-toolchain
SWIFT_TOOLCHAIN_VERSION     := 6.4.3
SWIFT_TOOLCHAIN_TAG         := swift-$(SWIFT_TOOLCHAIN_VERSION)-RELEASE
SWIFT_TOOLCHAIN_LLVM_MAJOR  := 21
DEB_SWIFT_TOOLCHAIN_V       ?= $(SWIFT_TOOLCHAIN_VERSION)+ios1

SWIFT_TOOLCHAIN_WORK        := $(BUILD_WORK)/swift-toolchain
SWIFT_TOOLCHAIN_NATIVE      := $(SWIFT_TOOLCHAIN_WORK)/build-native
SWIFT_TOOLCHAIN_BUILD       := $(SWIFT_TOOLCHAIN_WORK)/build
SWIFT_TOOLCHAIN_PREFIX      := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/swift-$(SWIFT_TOOLCHAIN_VERSION)
SWIFT_TOOLCHAIN_TARGET      := arm64-apple-ios$(IPHONEOS_DEPLOYMENT_TARGET)
SWIFT_TOOLCHAIN_CC          := $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang
SWIFT_TOOLCHAIN_CXX         := $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++

# Each repository is a GitHub archive of the same release tag, saved as
# swifttc-<repo>-<version>.tar.gz and unpacked to <repo>-<tag>/.


swift-toolchain-setup: setup
	@test -x $(XIOS_SWIFTC) || { echo "Missing $(XIOS_SWIFTC): run x11/tools/install-swift-toolchain.sh"; exit 1; }
	$(call GITHUB_ARCHIVE,swiftlang,llvm-project,$(SWIFT_TOOLCHAIN_VERSION),$(SWIFT_TOOLCHAIN_TAG),swifttc-llvm-project)
	$(call GITHUB_ARCHIVE,swiftlang,swift,$(SWIFT_TOOLCHAIN_VERSION),$(SWIFT_TOOLCHAIN_TAG),swifttc-swift)
	$(call GITHUB_ARCHIVE,swiftlang,swift-cmark,$(SWIFT_TOOLCHAIN_VERSION),$(SWIFT_TOOLCHAIN_TAG),swifttc-swift-cmark)
	$(call GITHUB_ARCHIVE,swiftlang,swift-syntax,$(SWIFT_TOOLCHAIN_VERSION),$(SWIFT_TOOLCHAIN_TAG),swifttc-swift-syntax)
	$(call GITHUB_ARCHIVE,swiftlang,swift-experimental-string-processing,$(SWIFT_TOOLCHAIN_VERSION),$(SWIFT_TOOLCHAIN_TAG),swifttc-swift-experimental-string-processing)
	$(call EXTRACT_TAR,swifttc-llvm-project-$(SWIFT_TOOLCHAIN_VERSION).tar.gz,llvm-project-$(SWIFT_TOOLCHAIN_TAG),swift-toolchain)
	$(call EXTRACT_TAR,swifttc-swift-$(SWIFT_TOOLCHAIN_VERSION).tar.gz,swift-$(SWIFT_TOOLCHAIN_TAG),swift-toolchain/swift)
	$(call EXTRACT_TAR,swifttc-swift-cmark-$(SWIFT_TOOLCHAIN_VERSION).tar.gz,swift-cmark-$(SWIFT_TOOLCHAIN_TAG),swift-toolchain/cmark)
	$(call EXTRACT_TAR,swifttc-swift-syntax-$(SWIFT_TOOLCHAIN_VERSION).tar.gz,swift-syntax-$(SWIFT_TOOLCHAIN_TAG),swift-toolchain/swift-syntax)
	$(call EXTRACT_TAR,swifttc-swift-experimental-string-processing-$(SWIFT_TOOLCHAIN_VERSION).tar.gz,swift-experimental-string-processing-$(SWIFT_TOOLCHAIN_TAG),swift-toolchain/swift-experimental-string-processing)
	$(call DO_PATCH,swift-toolchain,swift-toolchain,-p1)
	mkdir -p $(SWIFT_TOOLCHAIN_NATIVE) $(SWIFT_TOOLCHAIN_BUILD)

ifneq ($(wildcard $(SWIFT_TOOLCHAIN_WORK)/.build_complete),)
swift-toolchain:
	@echo "Using previously built swift-toolchain."
else
swift-toolchain: swift-toolchain-setup zstd
	# 1. Native tools, run on this machine during the build (host clang, no Swift).
ifeq ($(wildcard $(SWIFT_TOOLCHAIN_NATIVE)/.build_complete),)
	cd $(SWIFT_TOOLCHAIN_NATIVE) && unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS && cmake -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_C_COMPILER=clang \
		-DCMAKE_CXX_COMPILER=clang++ \
		-DLLVM_TARGETS_TO_BUILD="AArch64" \
		-DLLVM_ENABLE_PROJECTS="clang" \
		-DLLVM_EXTERNAL_PROJECTS="cmark;swift" \
		-DLLVM_EXTERNAL_SWIFT_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/swift" \
		-DLLVM_EXTERNAL_CMARK_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/cmark" \
		-DLLVM_INCLUDE_TESTS=OFF \
		-DLLVM_INCLUDE_BENCHMARKS=OFF \
		-DLLVM_ENABLE_ZSTD=OFF \
		-DLLVM_ENABLE_LIBXML2=OFF \
		-DSWIFT_ENABLE_SWIFT_IN_SWIFT=OFF \
		-DSWIFT_INCLUDE_TESTS=OFF \
		-DSWIFT_INCLUDE_DOCS=OFF \
		-DSWIFT_BUILD_DYNAMIC_STDLIB=OFF \
		-DSWIFT_BUILD_STATIC_STDLIB=OFF \
		-DSWIFT_BUILD_DYNAMIC_SDK_OVERLAY=OFF \
		-DSWIFT_BUILD_STATIC_SDK_OVERLAY=OFF \
		-DSWIFT_BUILD_REMOTE_MIRROR=OFF \
		-DSWIFT_BUILD_STDLIB_CXX_MODULE=OFF \
		-DSWIFT_BUILD_SOURCEKIT=OFF \
		-DSWIFT_ENABLE_DISPATCH=OFF \
		$(SWIFT_TOOLCHAIN_WORK)/llvm
	ninja -C $(SWIFT_TOOLCHAIN_NATIVE) llvm-tblgen clang-tblgen swift-def-to-strings-converter swift-serialize-diagnostics swift-compatibility-symbols
	touch $(SWIFT_TOOLCHAIN_NATIVE)/.build_complete
endif
	# 2. The compiler for iOS. build_base's usr/include also holds macOS libc headers
	# copied for the 16.4 SDK, which break against the 27.2 SDK, so the only
	# dependency headers it sees are zstd's, from a private directory.
ifeq ($(wildcard $(SWIFT_TOOLCHAIN_BUILD)/.build_complete),)
	mkdir -p $(SWIFT_TOOLCHAIN_WORK)/deps-include
	cp -a $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/{zstd,zdict,zstd_errors}.h $(SWIFT_TOOLCHAIN_WORK)/deps-include/
	cd $(SWIFT_TOOLCHAIN_BUILD) && unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS && cmake -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_CROSSCOMPILING=ON \
		-DCMAKE_SYSTEM_NAME=Darwin \
		-DCMAKE_SYSTEM_PROCESSOR=arm64 \
		-DCMAKE_OSX_SYSROOT="$(XIOS_SWIFT_SDK)" \
		-DCMAKE_OSX_ARCHITECTURES=arm64 \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET) \
		-DCMAKE_C_COMPILER="$(SWIFT_TOOLCHAIN_CC)" \
		-DCMAKE_CXX_COMPILER="$(SWIFT_TOOLCHAIN_CXX)" \
		-DCMAKE_C_FLAGS="" \
		-DCMAKE_CXX_FLAGS="" \
		-DCMAKE_EXE_LINKER_FLAGS="-L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib" \
		-DCMAKE_SHARED_LINKER_FLAGS="-L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib" \
		-DCMAKE_Swift_COMPILER="$(XIOS_SWIFTC)" \
		-DCMAKE_Swift_COMPILER_TARGET=$(SWIFT_TOOLCHAIN_TARGET) \
		-DCMAKE_AR="$(shell command -v $(AR))" \
		-DCMAKE_RANLIB="$(shell command -v $(RANLIB))" \
		-DCMAKE_LIBTOOL="$(shell command -v $(LIBTOOL))" \
		-DCMAKE_INSTALL_NAME_TOOL="$(shell command -v $(I_N_T))" \
		-DCMAKE_FIND_ROOT_PATH="$(XIOS_SWIFT_SDK)" \
		-DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \
		-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
		-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY \
		-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
		-DPKG_CONFIG_EXECUTABLE="$(BUILD_TOOLS)/cross-pkg-config" \
		-DCMAKE_INSTALL_PREFIX=$(SWIFT_TOOLCHAIN_PREFIX) \
		-DCMAKE_INSTALL_NAME_DIR=$(SWIFT_TOOLCHAIN_PREFIX)/lib \
		-DCMAKE_INSTALL_RPATH="$(SWIFT_TOOLCHAIN_PREFIX)/lib;$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib;/usr/lib/swift" \
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
		-DLLVM_HOST_TRIPLE=$(SWIFT_TOOLCHAIN_TARGET) \
		-DLLVM_DEFAULT_TARGET_TRIPLE=$(SWIFT_TOOLCHAIN_TARGET) \
		-DLLVM_TARGETS_TO_BUILD="AArch64;ARM;X86" \
		-DLLVM_ENABLE_PROJECTS="clang" \
		-DLLVM_EXTERNAL_PROJECTS="cmark;swift" \
		-DLLVM_EXTERNAL_SWIFT_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/swift" \
		-DLLVM_EXTERNAL_CMARK_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/cmark" \
		-DLLVM_NATIVE_TOOL_DIR="$(SWIFT_TOOLCHAIN_NATIVE)/bin" \
		-DLLVM_TABLEGEN="$(SWIFT_TOOLCHAIN_NATIVE)/bin/llvm-tblgen" \
		-DCLANG_TABLEGEN="$(SWIFT_TOOLCHAIN_NATIVE)/bin/clang-tblgen" \
		-DLLVM_INCLUDE_TESTS=OFF \
		-DLLVM_INCLUDE_BENCHMARKS=OFF \
		-DLLVM_INCLUDE_EXAMPLES=OFF \
		-DLLVM_ENABLE_RTTI=ON \
		-DLLVM_ENABLE_EH=ON \
		-DLLVM_ENABLE_FFI=OFF \
		-DLLVM_ENABLE_ZSTD=FORCE_ON \
		-Dzstd_INCLUDE_DIR="$(SWIFT_TOOLCHAIN_WORK)/deps-include" \
		-Dzstd_LIBRARY="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libzstd.dylib" \
		-DLLVM_ENABLE_LIBXML2=OFF \
		-DLLVM_ENABLE_LIBEDIT=OFF \
		-DLLVM_ENABLE_ZLIB=FORCE_ON \
		-DLLVM_BUILD_LLVM_DYLIB=ON \
		-DLLVM_LINK_LLVM_DYLIB=ON \
		-DCLANG_LINK_CLANG_DYLIB=ON \
		-DLLVM_VERSION_SUFFIX="" \
		-DSWIFT_HOST_VARIANT=iphoneos \
		-DSWIFT_HOST_VARIANT_SDK=IOS \
		-DSWIFT_HOST_VARIANT_ARCH=arm64 \
		-DSWIFT_PRIMARY_VARIANT_SDK=IOS \
		-DSWIFT_PRIMARY_VARIANT_ARCH=arm64 \
		-DSWIFT_SDKS=IOS \
		-DSWIFT_SDK_IOS_PATH="$(XIOS_SWIFT_SDK)" \
		-DSWIFT_DARWIN_DEPLOYMENT_VERSION_IOS=$(IPHONEOS_DEPLOYMENT_TARGET) \
		-DSWIFT_ENABLE_IOS32=OFF \
		-DBOOTSTRAPPING_MODE=HOSTTOOLS \
		-DSWIFT_NATIVE_SWIFT_TOOLS_PATH="$(SWIFT_TOOLCHAIN_NATIVE)/bin" \
		-DSWIFT_NATIVE_LLVM_TOOLS_PATH="$(SWIFT_TOOLCHAIN_NATIVE)/bin" \
		-DSWIFT_NATIVE_CLANG_TOOLS_PATH="$(SWIFT_TOOLCHAIN_NATIVE)/bin" \
		-DSWIFT_BUILD_SWIFT_SYNTAX=ON \
		-DSWIFT_PATH_TO_SWIFT_SYNTAX_SOURCE="$(SWIFT_TOOLCHAIN_WORK)/swift-syntax" \
		-DSWIFT_PATH_TO_STRING_PROCESSING_SOURCE="$(SWIFT_TOOLCHAIN_WORK)/swift-experimental-string-processing" \
		-DSWIFT_INCLUDE_TOOLS=ON \
		-DSWIFT_INCLUDE_TESTS=OFF \
		-DSWIFT_INCLUDE_DOCS=OFF \
		-DSWIFT_BUILD_DYNAMIC_STDLIB=OFF \
		-DSWIFT_BUILD_STATIC_STDLIB=OFF \
		-DSWIFT_BUILD_DYNAMIC_SDK_OVERLAY=OFF \
		-DSWIFT_BUILD_STATIC_SDK_OVERLAY=OFF \
		-DSWIFT_BUILD_REMOTE_MIRROR=OFF \
		-DSWIFT_BUILD_STDLIB_CXX_MODULE=OFF \
		-DSWIFT_BUILD_SOURCEKIT=OFF \
		-DSWIFT_ENABLE_DISPATCH=OFF \
		-DPACKAGE_VENDOR="Xios" \
		$(SWIFT_TOOLCHAIN_WORK)/llvm
	ninja -C $(SWIFT_TOOLCHAIN_BUILD) swift-frontend clang
	touch $(SWIFT_TOOLCHAIN_BUILD)/.build_complete
endif
	touch $(SWIFT_TOOLCHAIN_WORK)/.build_complete
endif

.PHONY: swift-toolchain
