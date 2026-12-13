ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# A WASI sysroot for the iPad's clang 21 (owner, 2026-12-13): C and C++ programs for
# WebAssembly, `clang-21 --target=wasm32-wasip1 hello.c -o hello.wasm`.
#   - wasi-libc at wasi-sdk-31 (the version swift 6.4.3's update-checkout pins), compiler-rt's
#     builtins and libc++/libc++abi from the same LLVM source as swift-toolchain (21.1.6), all
#     built here with the host's clang 21, following wasi-sdk's cmake/wasi-sdk-sysroot.cmake
#     (its top-level project needs a git checkout for its version, so the three steps are run
#     directly). Target wasm32-wasip1 only; C++ without exceptions, as wasi-sdk's default.
#     Static libraries only: nothing is linked here (the host toolchain's wasm-ld needs a
#     libxml2.so.2 this machine lacks), and wasm programs link statically.
#   - Data only (wasm objects and headers, no Mach-O). The sysroot is
#     /usr/share/wasi-sysroot; the builtins go to clang's resource dir; a clang config file
#     next to clang points that target at the sysroot, so no --sysroot is needed. Its name
#     is the normalized triple, bin/wasm32-unknown-wasip1.cfg: clang looks for that one when
#     called with --target=wasm32-wasip1 (wasm32-wasip1.cfg was ignored, "stdio.h not found").
#   - Swift for WASI (a Swift SDK) is not built (owner, 2026-12-13); Embedded Swift for
#     wasm32-unknown-none-wasm ships in swift-6.4.3-embedded.

SUBPROJECTS            += wasi-sysroot
WASI_SYSROOT_VERSION   := 31
WASI_SYSROOT_TARGET    := wasm32-wasip1
WASI_SYSROOT_CFG       := wasm32-unknown-wasip1.cfg
WASI_SYSROOT_LLVM_V    := 6.4.3
DEB_WASI_LIBC_V        ?= $(WASI_SYSROOT_VERSION)+ios2
DEB_WASI_SYSROOT_LLVM_V ?= 21.1.6+ios2

WASI_SYSROOT_WORK      := $(BUILD_WORK)/wasi-sysroot
WASI_SYSROOT_CC        := $(XIOS_SWIFT_TOOLCHAIN)/usr/bin/clang
WASI_SYSROOT_CXX       := $(XIOS_SWIFT_TOOLCHAIN)/usr/bin/clang++
WASI_SYSROOT_AR        := $(XIOS_SWIFT_TOOLCHAIN)/usr/bin/llvm-ar
WASI_SYSROOT_CPU       := -mcpu=lime1
# Where the pieces go on the iPad.
WASI_SYSROOT_DIR       := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/wasi-sysroot
WASI_SYSROOT_TC        := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/swift-$(WASI_SYSROOT_LLVM_V)
WASI_SYSROOT_RESOURCE  := $(WASI_SYSROOT_TC)/lib/clang/21
# CMake setup shared by the three steps (wasi-sdk-sysroot.cmake's default_cmake_args).
WASI_SYSROOT_CMAKE     := cmake -G Ninja \
	-DCMAKE_SYSTEM_NAME=WASI \
	-DCMAKE_SYSTEM_VERSION=1 \
	-DCMAKE_SYSTEM_PROCESSOR=wasm32 \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_AR=$(WASI_SYSROOT_AR) \
	-DCMAKE_C_COMPILER=$(WASI_SYSROOT_CC) \
	-DCMAKE_CXX_COMPILER=$(WASI_SYSROOT_CXX) \
	-DCMAKE_C_COMPILER_WORKS=ON \
	-DCMAKE_CXX_COMPILER_WORKS=ON \
	-DCMAKE_C_LINKER_DEPFILE_SUPPORTED=OFF \
	-DCMAKE_CXX_LINKER_DEPFILE_SUPPORTED=OFF

wasi-sysroot-setup: setup
	$(call GITHUB_ARCHIVE,WebAssembly,wasi-libc,$(WASI_SYSROOT_VERSION),wasi-sdk-$(WASI_SYSROOT_VERSION),wasisysroot-wasi-libc)
	$(call GITHUB_ARCHIVE,swiftlang,llvm-project,$(WASI_SYSROOT_LLVM_V),swift-$(WASI_SYSROOT_LLVM_V)-RELEASE,swifttc-llvm-project)
	$(call EXTRACT_TAR,wasisysroot-wasi-libc-$(WASI_SYSROOT_VERSION).tar.gz,wasi-libc-wasi-sdk-$(WASI_SYSROOT_VERSION),wasi-sysroot/wasi-libc)
	$(call EXTRACT_TAR,swifttc-llvm-project-$(WASI_SYSROOT_LLVM_V).tar.gz,llvm-project-swift-$(WASI_SYSROOT_LLVM_V)-RELEASE,wasi-sysroot/llvm-project)

ifneq ($(wildcard $(WASI_SYSROOT_WORK)/.build_complete),)
wasi-sysroot:
	@echo "Using previously built wasi-sysroot."
else
wasi-sysroot: wasi-sysroot-setup
	unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS; \
	B=$(WASI_SYSROOT_WORK)/build S=$(BUILD_STAGE)/wasi-sysroot && \
	R=$$S$(WASI_SYSROOT_RESOURCE) SR=$$S$(WASI_SYSROOT_DIR) && \
	rm -rf $$S && mkdir -p $$B/{builtins,libc,libcxx} && \
	cd $$B/builtins && $(WASI_SYSROOT_CMAKE) \
		-DCMAKE_C_COMPILER_TARGET=$(WASI_SYSROOT_TARGET) \
		-DCMAKE_C_FLAGS="$(WASI_SYSROOT_CPU)" -DCMAKE_ASM_FLAGS="$(WASI_SYSROOT_CPU)" \
		-DCMAKE_SYSROOT=$$SR \
		-DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON \
		-DCOMPILER_RT_BAREMETAL_BUILD=ON \
		-DCOMPILER_RT_INCLUDE_TESTS=OFF \
		-DCOMPILER_RT_HAS_FPIC_FLAG=OFF \
		-DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON \
		-DCOMPILER_RT_BUILD_SANITIZERS=OFF -DCOMPILER_RT_BUILD_XRAY=OFF \
		-DCOMPILER_RT_BUILD_LIBFUZZER=OFF -DCOMPILER_RT_BUILD_PROFILE=OFF \
		-DCOMPILER_RT_BUILD_CTX_PROFILE=OFF -DCOMPILER_RT_BUILD_MEMPROF=OFF \
		-DCOMPILER_RT_BUILD_ORC=OFF -DCOMPILER_RT_BUILD_GWP_ASAN=OFF \
		-DCMAKE_INSTALL_PREFIX=$$R \
		$(WASI_SYSROOT_WORK)/llvm-project/compiler-rt && ninja && ninja install && \
	cd $$B/libc && $(WASI_SYSROOT_CMAKE) \
		-DCMAKE_SYSROOT=$$SR \
		-DTARGET_TRIPLE=$(WASI_SYSROOT_TARGET) \
		-DCMAKE_INSTALL_PREFIX=$$SR \
		-DCMAKE_C_FLAGS="$(WASI_SYSROOT_CPU)" -DCMAKE_ASM_FLAGS="$(WASI_SYSROOT_CPU)" \
		-DBUILTINS_LIB=$$R/lib/wasm32-unknown-wasip1/libclang_rt.builtins.a \
		-DUSE_WASM_COMPONENT_LD=OFF \
		-DBUILD_SHARED=OFF \
		-DBUILD_TESTS=OFF \
		$(WASI_SYSROOT_WORK)/wasi-libc && ninja && ninja install && \
	F="$(WASI_SYSROOT_CPU) --target=$(WASI_SYSROOT_TARGET) --sysroot $$SR" && \
	cd $$B/libcxx && $(WASI_SYSROOT_CMAKE) \
		-DCMAKE_SYSROOT=$$SR \
		-DCMAKE_INSTALL_INCLUDEDIR=$$SR/include/$(WASI_SYSROOT_TARGET) \
		-DCMAKE_STAGING_PREFIX=$$SR \
		-DCMAKE_POSITION_INDEPENDENT_CODE=OFF \
		-DLLVM_ENABLE_RUNTIMES="libcxx;libcxxabi" \
		-DLLVM_COMPILER_CHECKED=ON \
		-DLIBCXX_ENABLE_THREADS=ON -DLIBCXX_HAS_PTHREAD_API=ON \
		-DLIBCXX_HAS_EXTERNAL_THREAD_API=OFF -DLIBCXX_HAS_WIN32_THREAD_API=OFF \
		-DLIBCXX_ENABLE_SHARED=OFF -DLIBCXX_ENABLE_EXCEPTIONS=OFF \
		-DLIBCXX_ENABLE_FILESYSTEM=ON -DLIBCXX_ENABLE_ABI_LINKER_SCRIPT=OFF \
		-DLIBCXX_CXX_ABI=libcxxabi -DLIBCXX_HAS_MUSL_LIBC=OFF -DLIBCXX_ABI_VERSION=2 \
		-DLIBCXXABI_ENABLE_EXCEPTIONS=OFF -DLIBCXXABI_ENABLE_SHARED=OFF \
		-DLIBCXXABI_SILENT_TERMINATE=ON -DLIBCXXABI_ENABLE_THREADS=ON \
		-DLIBCXXABI_HAS_PTHREAD_API=ON -DLIBCXXABI_HAS_EXTERNAL_THREAD_API=OFF \
		-DLIBCXXABI_HAS_WIN32_THREAD_API=OFF -DLIBCXXABI_USE_LLVM_UNWINDER=OFF \
		-DUNIX=ON \
		-DCMAKE_C_FLAGS="$$F" -DCMAKE_ASM_FLAGS="$$F" -DCMAKE_CXX_FLAGS="$$F" \
		-DLIBCXX_LIBDIR_SUFFIX=/$(WASI_SYSROOT_TARGET) \
		-DLIBCXXABI_LIBDIR_SUFFIX=/$(WASI_SYSROOT_TARGET) \
		-DLIBCXX_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_BENCHMARKS=OFF \
		$(WASI_SYSROOT_WORK)/llvm-project/runtimes && ninja && ninja install
	touch $(WASI_SYSROOT_WORK)/.build_complete
endif

wasi-sysroot-package: wasi-sysroot
	# wasi-sysroot.mk Package Structure
	rm -rf $(BUILD_DIST)/{wasi-libc,libc++-21-dev-wasm32,libclang-rt-21-dev-wasm32}
	mkdir -p $(BUILD_DIST)/wasi-libc$(WASI_SYSROOT_DIR)/{include,lib} \
		$(BUILD_DIST)/libc++-21-dev-wasm32$(WASI_SYSROOT_DIR)/{include,lib}/$(WASI_SYSROOT_TARGET) \
		$(BUILD_DIST)/libclang-rt-21-dev-wasm32$(WASI_SYSROOT_RESOURCE)/lib
	S=$(BUILD_STAGE)/wasi-sysroot$(WASI_SYSROOT_DIR) T=$(WASI_SYSROOT_TARGET); \
	cp -a $$S/include/$$T/c++ $(BUILD_DIST)/libc++-21-dev-wasm32$(WASI_SYSROOT_DIR)/include/$$T/ && \
	cp -a $$S/lib/$$T/libc++*.a $(BUILD_DIST)/libc++-21-dev-wasm32$(WASI_SYSROOT_DIR)/lib/$$T/ && \
	cp -a $$S/. $(BUILD_DIST)/wasi-libc$(WASI_SYSROOT_DIR)/ && \
	rm -rf $(BUILD_DIST)/wasi-libc$(WASI_SYSROOT_DIR)/include/$$T/c++ $(BUILD_DIST)/wasi-libc$(WASI_SYSROOT_DIR)/lib/$$T/libc++*.a
	# clang's WebAssembly driver adds include/<target>/c++/v1 only after finding a
	# version under the generic include/c++ ("'vector' file not found" without it): an
	# empty include/c++/v1 marks it; the headers stay per target.
	mkdir -p $(BUILD_DIST)/libc++-21-dev-wasm32$(WASI_SYSROOT_DIR)/include/c++/v1
	# clang reads <normalized triple>.cfg next to itself when called with that target.
	mkdir -p $(BUILD_DIST)/wasi-libc$(WASI_SYSROOT_TC)/bin
	echo "--sysroot=$(WASI_SYSROOT_DIR)" > $(BUILD_DIST)/wasi-libc$(WASI_SYSROOT_TC)/bin/$(WASI_SYSROOT_CFG)
	cp -a $(BUILD_STAGE)/wasi-sysroot$(WASI_SYSROOT_RESOURCE)/lib/. $(BUILD_DIST)/libclang-rt-21-dev-wasm32$(WASI_SYSROOT_RESOURCE)/lib/

	# wasi-sysroot.mk Make .debs
	$(call PACK,wasi-libc,DEB_WASI_LIBC_V)
	$(call PACK,libc++-21-dev-wasm32,DEB_WASI_SYSROOT_LLVM_V)
	$(call PACK,libclang-rt-21-dev-wasm32,DEB_WASI_SYSROOT_LLVM_V)

	# wasi-sysroot.mk Build cleanup
	rm -rf $(BUILD_DIST)/{wasi-libc,libc++-21-dev-wasm32,libclang-rt-21-dev-wasm32}

.PHONY: wasi-sysroot wasi-sysroot-package
