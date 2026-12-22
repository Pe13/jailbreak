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
#   - LLVM projects: clang, clang-tools-extra, lld, lldb (no debugserver yet: building it
#     needs Apple's mig; lldb finds the installed debugserver-16). Not built: flang, mlir,
#     bolt, polly, openmp, libclc. swift-driver and SwiftPM are their own recipes.
#   - Targets: AArch64, ARM, X86 and WebAssembly (wasm-ld is lld's). lldb has libedit,
#     curses (`gui`), Python 3.14 scripting and libxml2 (the SDK's); LLVM has libedit and
#     libxml2. SourceKit is built in-process (sourcekitdInProc, for sourcekit-lsp), on the
#     system's libdispatch. Not the XPC service (HAVE_XPC_H=OFF): the SDK has xpc.h, but
#     xpc_main and xpc_transaction_* are "not available on iOS". Man pages come from Sphinx
#     (LLVM_BUILD_DOCS, man only).
#   - Packages: small ones, split by recipes/swift-toolchain/packages.txt (every staged file
#     must be assigned): libllvm21, libclang-cpp21, libclang1-21, libclang-common-21-dev
#     (built-in headers, Apple's compiler-rt, the signing ld), clang-21, clangd-21,
#     clang-format-21, clang-tidy-21, clang-tools-21, lld-21, llvm-21, liblldb-21, lldb-21,
#     the -dev packages, swift-6.4.3 and swift-6.4.3-embedded. Commands are versioned in
#     /usr/bin (clang-21, swiftc-6.4.3); the empty packages clang, clangd, clang-format,
#     clang-tidy, lldb and swift make the unversioned names update-alternatives between
#     these and Procursus's 16/5.9.2 (owner, 2026-11-26: highest version by default). The
#     commands default SDKROOT to Theos's iPhoneOS27.2 SDK (not packaged; ~/theos/sdks on
#     the iPad) and IPHONEOS_DEPLOYMENT_TARGET to the running iOS version. Programs linked on the iPad are signed by the toolchain's ld
#     (xios/ld-wrapper.sh).
#   - Target C and C++ use the toolchain's clang 21 and the patched iPhoneOS27.2 SDK, the
#     same headers swiftc's C++ interop sees, with iOS 16.0 as the deployment target.

SUBPROJECTS                 += swift-toolchain
SWIFT_TOOLCHAIN_VERSION     := 6.4.3
SWIFT_TOOLCHAIN_TAG         := swift-$(SWIFT_TOOLCHAIN_VERSION)-RELEASE
SWIFT_TOOLCHAIN_LLVM_MAJOR  := 21
DEB_SWIFT_TOOLCHAIN_V       ?= $(SWIFT_TOOLCHAIN_VERSION)+ios9
DEB_SWIFT_TOOLCHAIN_LLVM_V  ?= 21.1.6+ios17
SWIFT_TOOLCHAIN_STAGE       := $(BUILD_STAGE)/swift-toolchain$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/swift-$(SWIFT_TOOLCHAIN_VERSION)
# Commands put in /usr/bin as <tool>-21 (LLVM) and <tool>-6.4.3 (Swift). The unversioned
# names are update-alternatives links (build_info/{clang,lldb,swift}.postinst).
SWIFT_TOOLCHAIN_LLVM_CMDS   := clang clang++ clang-cpp clangd clang-format clang-tidy clang-apply-replacements \
                               lldb lld ld64.lld llvm-ar llvm-nm llvm-objdump llvm-objcopy llvm-strip \
                               llvm-dwarfdump llvm-symbolizer llvm-profdata llvm-cov llvm-size llvm-readobj dsymutil
SWIFT_TOOLCHAIN_SWIFT_CMDS  := swift swiftc swift-frontend swift-demangle swift-plugin-server
SWIFT_TOOLCHAIN_DEBS        := libllvm21 libclang-cpp21 libclang1-21 libclang-common-21-dev clang-21 clangd-21 clang-format-21 clang-tidy-21 clang-tools-21 lld-21 llvm-21 llvm-21-dev libclang-21-dev liblld-21-dev liblldb-21 liblldb-21-dev lldb-21 clang clangd clang-format clang-tidy lldb swift-$(SWIFT_TOOLCHAIN_VERSION) swift-$(SWIFT_TOOLCHAIN_VERSION)-embedded swift

SWIFT_TOOLCHAIN_WORK        := $(BUILD_WORK)/swift-toolchain
SWIFT_TOOLCHAIN_NATIVE      := $(SWIFT_TOOLCHAIN_WORK)/build-native
SWIFT_TOOLCHAIN_BUILD       := $(SWIFT_TOOLCHAIN_WORK)/build
SWIFT_TOOLCHAIN_PREFIX      := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/swift-$(SWIFT_TOOLCHAIN_VERSION)
SWIFT_TOOLCHAIN_TARGET      := arm64-apple-ios$(IPHONEOS_DEPLOYMENT_TARGET)
SWIFT_TOOLCHAIN_CC          := $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang
SWIFT_TOOLCHAIN_CXX         := $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++
# Not built at all (owner, 2026-11-26): test and benchmark tools, and the GPU offloading
# tools (AMD/NVIDIA only, nothing to find on an iPad). <PROJECT>_TOOL_<NAME>_BUILD is LLVM's
# per-tool switch (add_llvm_subdirectory). packages.txt still excludes them, for old trees.
SWIFT_TOOLCHAIN_SKIP_TOOLS  := $(foreach t,LLVM_C_TEST LLVM_CAS_TEST LLVM_STRESS REDUCE_CHUNK_LIST LIBCASPLUGINTEST,-DLLVM_TOOL_$(t)_BUILD=OFF) \
                               $(foreach t,C_INDEX_TEST CLANG_CAS_TEST OFFLOAD_ARCH CLANG_NVLINK_WRAPPER CLANG_SYCL_LINKER CLANG_LINKER_WRAPPER CLANG_OFFLOAD_BUNDLER CLANG_OFFLOAD_PACKAGER,-DCLANG_TOOL_$(t)_BUILD=OFF) \
                               -DSWIFT_TOOL_SWIFT_SCAN_TEST_BUILD=OFF -DLLDB_TOOL_YAML2MACHO_CORE_BUILD=OFF
SWIFT_TOOLCHAIN_WRAPPER_DEFS :='-DXIOS_PREFIX="$(MEMO_PREFIX)"' '-DXIOS_TC="$(SWIFT_TOOLCHAIN_PREFIX)"' \
                               '-DXIOS_LLVM_MAJOR="$(SWIFT_TOOLCHAIN_LLVM_MAJOR)"' '-DXIOS_SWIFT_V="$(SWIFT_TOOLCHAIN_VERSION)"'
# build_base's libzstd has the install name @rpath/libzstd.1.dylib, which ld64 cannot
# resolve while linking something that links libLLVM (plugins with -undefined
# dynamic_lookup): -dylib_file maps it for the link only.
SWIFT_TOOLCHAIN_LDFLAGS     := -L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
                               -Wl,-dylib_file,@rpath/libzstd.1.dylib:$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libzstd.1.dylib
# Executables get an 8 MiB main-thread stack. With none set iOS gives the main thread far
# less, and clang (which compiles on it) overflowed in deep codegen: its own guard reads
# RLIMIT_STACK, 8 MiB as on macOS, and never moved to a bigger stack (SIGSEGV on LLVM's
# BinaryFormat/Dwarf.cpp; docs/handoff/ipad-toolchain-issues.md T2).
SWIFT_TOOLCHAIN_EXE_LDFLAGS := $(SWIFT_TOOLCHAIN_LDFLAGS) -Wl,-stack_size,0x800000
# The iPad's linker (ld64 package): clang adds linker flags by its version (patch 0007).
SWIFT_TOOLCHAIN_TARGET_LD64 := 951.9
# lldb's Python scripting: the iPad's python3.14 (our recipe). SWIG and the scripts that lay
# out lldb's Python package run on this machine, with a host Python of the same version.
SWIFT_TOOLCHAIN_PYTHON_V    := 3.14
SWIFT_TOOLCHAIN_HOST_PYTHON := $(shell command -v python$(SWIFT_TOOLCHAIN_PYTHON_V))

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
swift-toolchain: swift-toolchain-setup zstd libedit ncurses python3.14
	# 1. Native tools, run on this machine during the build (host clang, no Swift).
	# llvm-config too: without a native one the cross build configures a second native
	# LLVM of its own (build/NATIVE, Swift included), which fails on this host.
ifeq ($(wildcard $(SWIFT_TOOLCHAIN_NATIVE)/.build_complete),)
	cd $(SWIFT_TOOLCHAIN_NATIVE) && unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS && cmake -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_C_COMPILER=clang \
		-DCMAKE_CXX_COMPILER=clang++ \
		-DLLVM_TARGETS_TO_BUILD="AArch64" \
		-DLLVM_ENABLE_PROJECTS="clang;clang-tools-extra;lldb" \
		-DLLVM_EXTERNAL_PROJECTS="cmark;swift" \
		-DLLVM_EXTERNAL_SWIFT_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/swift" \
		-DLLVM_EXTERNAL_CMARK_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/cmark" \
		-DLLVM_INCLUDE_TESTS=OFF \
		-DLLVM_INCLUDE_BENCHMARKS=OFF \
		-DLLDB_ENABLE_SWIFT_SUPPORT=OFF \
		-DLLDB_ENABLE_PYTHON=OFF \
		-DLLDB_ENABLE_LUA=OFF \
		-DLLDB_ENABLE_LIBEDIT=OFF \
		-DLLDB_ENABLE_CURSES=OFF \
		-DLLDB_ENABLE_LZMA=OFF \
		-DLLDB_INCLUDE_TESTS=OFF \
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
	ninja -C $(SWIFT_TOOLCHAIN_NATIVE) llvm-tblgen clang-tblgen swift-def-to-strings-converter swift-serialize-diagnostics swift-compatibility-symbols \
		lldb-tblgen clang-tidy-confusable-chars-gen llvm-config
	touch $(SWIFT_TOOLCHAIN_NATIVE)/.build_complete
endif
	# 2. The compiler for iOS. build_base's usr/include also holds macOS libc headers
	# copied for the 16.4 SDK, which break against the 27.2 SDK, so the only
	# dependency headers it sees are zstd's, libedit's and ncurses's, from a private directory.
	# lldb needs libedit for its interactive prompt: without it, it reads lines with fgets,
	# so Tab inserts a tab instead of completing and the cursor ends up in the wrong
	# column. The SDK has a system libedit.tbd but no histedit.h: lldb links Procursus's.
	# lldb's `gui` command needs curses and panel: Procursus's ncursesw.
ifeq ($(wildcard $(SWIFT_TOOLCHAIN_BUILD)/.build_complete),)
	mkdir -p $(SWIFT_TOOLCHAIN_WORK)/deps-include
	cp -a $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/{zstd,zdict,zstd_errors,histedit,curses,panel}.h $(SWIFT_TOOLCHAIN_WORK)/deps-include/
	cp -a $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/ncursesw $(SWIFT_TOOLCHAIN_WORK)/deps-include/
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
		-DCMAKE_EXE_LINKER_FLAGS="$(SWIFT_TOOLCHAIN_EXE_LDFLAGS)" \
		-DCMAKE_SHARED_LINKER_FLAGS="$(SWIFT_TOOLCHAIN_LDFLAGS)" \
		-DCLANG_TARGET_LINK_VERSION=$(SWIFT_TOOLCHAIN_TARGET_LD64) \
		-DCMAKE_MODULE_LINKER_FLAGS="$(SWIFT_TOOLCHAIN_LDFLAGS)" \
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
		-DLLVM_TARGETS_TO_BUILD="AArch64;ARM;X86;WebAssembly" \
		-DLLVM_ENABLE_PROJECTS="clang;clang-tools-extra;lld;lldb" \
		-DLLVM_EXTERNAL_PROJECTS="cmark;swift" \
		-DLLVM_EXTERNAL_SWIFT_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/swift" \
		-DLLVM_EXTERNAL_CMARK_SOURCE_DIR="$(SWIFT_TOOLCHAIN_WORK)/cmark" \
		-DAPPLE_EMBEDDED=ON \
		-DLLDB_USE_SYSTEM_DEBUGSERVER=ON \
		-DLLDB_BUILD_FRAMEWORK=OFF \
		-DLLDB_ENABLE_PYTHON=ON \
		-DPython3_EXECUTABLE="$(SWIFT_TOOLCHAIN_HOST_PYTHON)" \
		-DPython3_INCLUDE_DIRS="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/python$(SWIFT_TOOLCHAIN_PYTHON_V)" \
		-DPython3_LIBRARIES="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpython$(SWIFT_TOOLCHAIN_PYTHON_V).dylib" \
		-DLLDB_PYTHON_RELATIVE_PATH=lib/python$(SWIFT_TOOLCHAIN_PYTHON_V)/site-packages \
		-DLLDB_PYTHON_EXE_RELATIVE_PATH=bin/python$(SWIFT_TOOLCHAIN_PYTHON_V) \
		-DLLDB_PYTHON_EXT_SUFFIX=.cpython-$(subst .,,$(SWIFT_TOOLCHAIN_PYTHON_V))-arm64-iphoneos.so \
		-DLLDB_ENABLE_LUA=OFF \
		-DLLDB_ENABLE_LIBEDIT=ON \
		-DLibEdit_INCLUDE_DIRS="$(SWIFT_TOOLCHAIN_WORK)/deps-include" \
		-DLibEdit_LIBRARIES="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libedit.dylib" \
		-DLLDB_ENABLE_CURSES=ON \
		-DCURSES_INCLUDE_DIRS="$(SWIFT_TOOLCHAIN_WORK)/deps-include" \
		-DCURSES_LIBRARIES="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libncursesw.dylib" \
		-DPANEL_LIBRARIES="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpanelw.dylib" \
		-DLLDB_ENABLE_LZMA=OFF \
		-DLLDB_ENABLE_LIBXML2=ON \
		-DLLDB_INCLUDE_TESTS=OFF \
		-DLLDB_SKIP_STRIP=ON \
		-DLLVM_NATIVE_TOOL_DIR="$(SWIFT_TOOLCHAIN_NATIVE)/bin" \
		-DLLVM_CONFIG_PATH="$(SWIFT_TOOLCHAIN_NATIVE)/bin/llvm-config" \
		-DLLVM_TABLEGEN="$(SWIFT_TOOLCHAIN_NATIVE)/bin/llvm-tblgen" \
		-DCLANG_TABLEGEN="$(SWIFT_TOOLCHAIN_NATIVE)/bin/clang-tblgen" \
		-DLLDB_TABLEGEN="$(SWIFT_TOOLCHAIN_NATIVE)/bin/lldb-tblgen" \
		-DLLDB_TABLEGEN_EXE="$(SWIFT_TOOLCHAIN_NATIVE)/bin/lldb-tblgen" \
		-DLLVM_INCLUDE_TESTS=OFF \
		-DLLVM_INCLUDE_BENCHMARKS=OFF \
		-DLLVM_INCLUDE_EXAMPLES=OFF \
		-DLLVM_BUILD_DOCS=ON \
		-DLLVM_ENABLE_SPHINX=ON \
		-DSPHINX_OUTPUT_MAN=ON \
		-DSPHINX_OUTPUT_HTML=OFF \
		-DSPHINX_WARNINGS_AS_ERRORS=OFF \
		-DLLVM_ENABLE_RTTI=ON \
		-DLLVM_ENABLE_EH=ON \
		-DLLVM_ENABLE_FFI=OFF \
		-DLLVM_ENABLE_ZSTD=FORCE_ON \
		-Dzstd_INCLUDE_DIR="$(SWIFT_TOOLCHAIN_WORK)/deps-include" \
		-Dzstd_LIBRARY="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libzstd.dylib" \
		-DLLVM_ENABLE_LIBXML2=ON \
		-DLLVM_ENABLE_LIBEDIT=ON \
		-DLLVM_ENABLE_ZLIB=FORCE_ON \
		-DLLVM_BUILD_LLVM_DYLIB=ON \
		-DLLVM_LINK_LLVM_DYLIB=ON \
		-DCLANG_LINK_CLANG_DYLIB=ON \
		-DLLVM_VERSION_SUFFIX="" \
		-DCLANGD_BUILD_XPC=OFF \
		-DBUILD_TESTING=OFF \
		-DSWIFT_LIPO="$(shell command -v $(LIPO))" \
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
		-DSWIFT_INCLUDE_TEST_BINARIES=OFF \
		$(SWIFT_TOOLCHAIN_SKIP_TOOLS) \
		-DSWIFT_INCLUDE_DOCS=OFF \
		-DSWIFT_BUILD_DYNAMIC_STDLIB=OFF \
		-DSWIFT_BUILD_STATIC_STDLIB=OFF \
		-DSWIFT_BUILD_DYNAMIC_SDK_OVERLAY=OFF \
		-DSWIFT_BUILD_STATIC_SDK_OVERLAY=OFF \
		-DSWIFT_BUILD_REMOTE_MIRROR=OFF \
		-DSWIFT_BUILD_STDLIB_CXX_MODULE=OFF \
		-DSWIFT_BUILD_SOURCEKIT=ON \
		-DSWIFT_ENABLE_DISPATCH=ON \
		-DSWIFT_SOURCEKIT_USE_INPROC_LIBRARY=ON \
		-DHAVE_XPC_H=OFF \
		-DBUILD_SOURCEKIT_XPC_SERVICE=OFF \
		-DPACKAGE_VENDOR="Xios" \
		$(SWIFT_TOOLCHAIN_WORK)/llvm
	ninja -C $(SWIFT_TOOLCHAIN_BUILD)
	touch $(SWIFT_TOOLCHAIN_BUILD)/.build_complete
endif
	# 3. Install, then complete the tree: Apple's iOS runtime pieces and compiler-rt from
	# the host toolchain's macOS package (owner's OK), the linker wrapper, entitlements.
	# swift-syntax's host libraries (lib/swift/host, for macro plugins and SourceKit-LSP)
	# are EXCLUDE_FROM_ALL upstream and built by this target; install expects them.
	ninja -C $(SWIFT_TOOLCHAIN_BUILD) swift-syntax-lib
	rm -rf $(BUILD_STAGE)/swift-toolchain
	DESTDIR=$(BUILD_STAGE)/swift-toolchain ninja -C $(SWIFT_TOOLCHAIN_BUILD) install
	mkdir -p $(SWIFT_TOOLCHAIN_STAGE)/lib/swift $(SWIFT_TOOLCHAIN_STAGE)/lib/clang/$(SWIFT_TOOLCHAIN_LLVM_MAJOR)/lib $(SWIFT_TOOLCHAIN_STAGE)/share/xios
	for x in iphoneos apinotes embedded; do \
		mkdir -p $(SWIFT_TOOLCHAIN_STAGE)/lib/swift/$$x; \
		cp -a $(XIOS_SWIFT_TOOLCHAIN)/usr/lib/swift-ios/$$x/. $(SWIFT_TOOLCHAIN_STAGE)/lib/swift/$$x/; \
	done
	rm -rf $(SWIFT_TOOLCHAIN_STAGE)/lib/clang/$(SWIFT_TOOLCHAIN_LLVM_MAJOR)/lib/darwin
	cp -a $(XIOS_SWIFT_TOOLCHAIN)/usr/lib/clang/$(SWIFT_TOOLCHAIN_LLVM_MAJOR)/lib/darwin $(SWIFT_TOOLCHAIN_STAGE)/lib/clang/$(SWIFT_TOOLCHAIN_LLVM_MAJOR)/lib/darwin
	# Swift's resource dir must reach clang's whole resource dir, compiler-rt included
	# (lib/darwin, for ___isPlatformVersionAtLeast); the install leaves it a headers-only copy.
	rm -rf $(SWIFT_TOOLCHAIN_STAGE)/lib/swift/clang
	ln -s ../clang/$(SWIFT_TOOLCHAIN_LLVM_MAJOR) $(SWIFT_TOOLCHAIN_STAGE)/lib/swift/clang
	# CMAKE_INSTALL_NAME_DIR gives every dylib an install name in lib/, but swift-syntax's
	# (lib/swift/host, lib/swift/host/compiler) and the macro plugins install elsewhere:
	# link each one into the place its install name, which binaries record, points to.
	S=$(BUILD_STAGE)/swift-toolchain; find $$S -name '*.dylib' -type f | while read -r f; do \
		n=$$($(OTOOL) -D "$$f" | sed -n 2p); \
		case "$$n" in $(SWIFT_TOOLCHAIN_PREFIX)/lib/*) \
			[ -e "$$S$$n" ] || ln -s "$$(realpath --relative-to="$$(dirname "$$S$$n")" "$$f")" "$$S$$n";; \
		esac; \
	done
	# sourcekitd-repl links Procursus's libedit (@rpath/libedit.0.dylib) but has only the
	# toolchain's @executable_path/../lib run path: "Library not loaded" on the iPad.
	$(OTOOL) -l $(SWIFT_TOOLCHAIN_STAGE)/bin/sourcekitd-repl | grep -q 'path $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib (offset' || \
		$(I_N_T) -add_rpath $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib $(SWIFT_TOOLCHAIN_STAGE)/bin/sourcekitd-repl
	$(SWIFT_TOOLCHAIN_CC) -O2 -Wall -Wno-fuse-ld-path $(SWIFT_TOOLCHAIN_WRAPPER_DEFS) \
		$(SWIFT_TOOLCHAIN_WORK)/xios/ld-wrapper.c -o $(SWIFT_TOOLCHAIN_STAGE)/bin/ld
	# The wrapper also stands in for ld64.lld, so clang -fuse-ld=lld gets the rpath and the
	# signature too; called by that name it runs lld (patch 0013).
	rm -f $(SWIFT_TOOLCHAIN_STAGE)/bin/ld64.lld
	cp $(SWIFT_TOOLCHAIN_STAGE)/bin/ld $(SWIFT_TOOLCHAIN_STAGE)/bin/ld64.lld
	cp $(BUILD_MISC)/entitlements/general.xml $(SWIFT_TOOLCHAIN_STAGE)/share/xios/general.xml
	sed 's|^</dict>|    <key>get-task-allow</key>\n    <true/>\n</dict>|' $(BUILD_MISC)/entitlements/general.xml > $(SWIFT_TOOLCHAIN_STAGE)/share/xios/debug.xml
	# What the ld wrapper signs user programs with by default (patch 0010).
	cp $(BUILD_FIXES)/swift-toolchain/default-entitlements.xml $(SWIFT_TOOLCHAIN_STAGE)/share/xios/default.xml
	# The SDK header wrappers the clang wrapper adds, so programs built here get libiosexec
	# as Procursus packages do (patch 0014).
	rm -rf $(SWIFT_TOOLCHAIN_STAGE)/share/xios/include
	cp -a $(BUILD_FIXES)/swift-toolchain/sdk-include $(SWIFT_TOOLCHAIN_STAGE)/share/xios/include
	# The wrappers' own way to libiosexec.h, for commands with -isysroot (patch 0016), which
	# don't get the prefix's include directories.
	ln -s ../../../../../include/libiosexec.h $(SWIFT_TOOLCHAIN_STAGE)/share/xios/include/libiosexec.h
	# And to xios-compat-dev's headers, for stdio.h's popen() (libxios-compat).
	ln -s ../../../../../include/xios-compat $(SWIFT_TOOLCHAIN_STAGE)/share/xios/include/xios-compat
	# Commands in /usr/bin
	mkdir -p $(BUILD_STAGE)/swift-toolchain$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	$(SWIFT_TOOLCHAIN_CC) -O2 -Wall -Wno-fuse-ld-path $(SWIFT_TOOLCHAIN_WRAPPER_DEFS) \
		$(SWIFT_TOOLCHAIN_WORK)/xios/tool-wrapper.c -o $(SWIFT_TOOLCHAIN_STAGE)/bin/xios-tool-wrapper
	$(SWIFT_TOOLCHAIN_CC) -O2 -Wall $(SWIFT_TOOLCHAIN_WRAPPER_DEFS) \
		$(SWIFT_TOOLCHAIN_WORK)/xios/xcrun.c -o $(SWIFT_TOOLCHAIN_STAGE)/bin/xcrun
	ln -sf ../lib/swift-$(SWIFT_TOOLCHAIN_VERSION)/bin/xcrun $(BUILD_STAGE)/swift-toolchain$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xcrun
	cd $(BUILD_STAGE)/swift-toolchain$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin && \
	for t in $(SWIFT_TOOLCHAIN_LLVM_CMDS); do \
		[ -e $(SWIFT_TOOLCHAIN_STAGE)/bin/$$t ] || { echo "missing $$t"; exit 1; }; \
		ln -sf ../lib/swift-$(SWIFT_TOOLCHAIN_VERSION)/bin/xios-tool-wrapper $$t-$(SWIFT_TOOLCHAIN_LLVM_MAJOR); \
	done; \
	for t in $(SWIFT_TOOLCHAIN_SWIFT_CMDS); do \
		[ -e $(SWIFT_TOOLCHAIN_STAGE)/bin/$$t ] || { echo "missing $$t"; exit 1; }; \
		ln -sf ../lib/swift-$(SWIFT_TOOLCHAIN_VERSION)/bin/xios-tool-wrapper $$t-$(SWIFT_TOOLCHAIN_VERSION); \
	done
	# Man pages: LLVM's come from Sphinx (LLVM_BUILD_DOCS), Swift's from its pod source
	# (SWIFT_INCLUDE_DOCS would build only its HTML design notes). man looks in
	# /usr/share/man, where they are linked under the versioned command names.
	pod2man --section=1 --center="Swift Documentation" --release="Swift $(SWIFT_TOOLCHAIN_VERSION)" \
		$(SWIFT_TOOLCHAIN_WORK)/swift/docs/tools/swift.pod > $(SWIFT_TOOLCHAIN_STAGE)/share/man/man1/swift.1
	mkdir -p $(BUILD_STAGE)/swift-toolchain$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1
	cd $(SWIFT_TOOLCHAIN_STAGE)/share/man/man1 && for f in *.1; do \
		n=$${f%.1}; v=$(SWIFT_TOOLCHAIN_LLVM_MAJOR); \
		case $$n in cmark-gfm) continue;; swift) v=$(SWIFT_TOOLCHAIN_VERSION);; esac; \
		ln -sf ../../../lib/swift-$(SWIFT_TOOLCHAIN_VERSION)/share/man/man1/$$f \
			$(BUILD_STAGE)/swift-toolchain$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/$$n-$$v.1; \
	done
	# lldb finds debugserver next to itself; ours is not built yet (needs mig): Procursus's.
	ln -sf ../../llvm-16/bin/debugserver $(SWIFT_TOOLCHAIN_STAGE)/bin/debugserver
	$(call BUILD_DONE,$(SWIFT_TOOLCHAIN_WORK))
endif

swift-toolchain-package: swift-toolchain-stage
	# swift-toolchain.mk Package Structure: one package per manifest name (build_fixes/swift-toolchain/packages.txt);
	# the split fails on any staged file the manifest does not assign. clang, clangd, clang-format,
	# clang-tidy, lldb and swift are empty: their scripts set up update-alternatives.
	for d in $(SWIFT_TOOLCHAIN_DEBS); do rm -rf $(BUILD_DIST)/$$d; mkdir -p $(BUILD_DIST)/$$d; done
	bash $(BUILD_FIXES)/swift-toolchain/split-packages.sh $(BUILD_FIXES)/swift-toolchain/packages.txt \
		$(BUILD_STAGE)/swift-toolchain $(BUILD_DIST) $(MEMO_PREFIX)$(MEMO_SUB_PREFIX) lib/swift-$(SWIFT_TOOLCHAIN_VERSION)

	# swift-toolchain.mk Sign
	$(call SIGN,libllvm21,general.xml)
	$(call SIGN,libclang-cpp21,general.xml)
	$(call SIGN,libclang1-21,general.xml)
	$(call SIGN,libclang-common-21-dev,general.xml)
	$(call SIGN,clang-21,general.xml)
	$(call SIGN,clangd-21,general.xml)
	$(call SIGN,clang-format-21,general.xml)
	$(call SIGN,clang-tidy-21,general.xml)
	$(call SIGN,clang-tools-21,general.xml)
	$(call SIGN,lld-21,general.xml)
	$(call SIGN,llvm-21,general.xml)
	$(call SIGN,llvm-21-dev,general.xml)
	$(call SIGN,libclang-21-dev,general.xml)
	$(call SIGN,liblld-21-dev,general.xml)
	$(call SIGN,liblldb-21,general.xml)
	$(call SIGN,liblldb-21-dev,general.xml)
	$(call SIGN,lldb-21,general.xml)
	$(call SIGN,swift-$(SWIFT_TOOLCHAIN_VERSION),general.xml)
	$(call SIGN,swift-$(SWIFT_TOOLCHAIN_VERSION)-embedded,general.xml)

	# swift-toolchain.mk Make .debs
	$(call PACK,libllvm21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,libclang-cpp21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,libclang1-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,libclang-common-21-dev,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clangd-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang-format-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang-tidy-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang-tools-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,lld-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,llvm-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,llvm-21-dev,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,libclang-21-dev,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,liblld-21-dev,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,liblldb-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,liblldb-21-dev,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,lldb-21,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clangd,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang-format,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,clang-tidy,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,lldb,DEB_SWIFT_TOOLCHAIN_LLVM_V)
	$(call PACK,swift-$(SWIFT_TOOLCHAIN_VERSION),DEB_SWIFT_TOOLCHAIN_V)
	$(call PACK,swift-$(SWIFT_TOOLCHAIN_VERSION)-embedded,DEB_SWIFT_TOOLCHAIN_V)
	$(call PACK,swift,DEB_SWIFT_TOOLCHAIN_V)

	# swift-toolchain.mk Build cleanup
	for d in $(SWIFT_TOOLCHAIN_DEBS); do rm -rf $(BUILD_DIST)/$$d; done

.PHONY: swift-toolchain swift-toolchain-package
