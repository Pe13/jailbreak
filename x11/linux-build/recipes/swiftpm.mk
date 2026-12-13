ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# SwiftPM 6.4.3 for the iPad (ROADMAP R24, D8): `swift build`, `swift run`, `swift test`,
# `swift package` with swiftc-6.4.3.
#   - Cross-built with CMake as swift-driver: the host cross toolchain's ios-swiftc and
#     ios-clang (patched iPhoneOS27.2 SDK, iOS 16.0), at the versions swift 6.4.3's
#     update-checkout config pins, in the order of SwiftPM's Utilities/bootstrap.
#   - Shared libraries throughout (owner, 2026-12-13; upstream's CMake build does the same):
#     SwiftPM's libraries and every dependency, llbuild, swift-tools-support-core,
#     swift-argument-parser and swift-driver included, built again here rather than taken
#     from swift-driver's static tree, so that no library is copied into several dylibs.
#     swift-driver's iOS patches (llbuild, TSC) apply to this tree as they are.
#   - SwiftPM needs swift-build (the build engine behind Xcode) since 6.3, even for its
#     native build system.
#   - swift-syntax (for SwiftPM's macro support) is built inside SwiftPM's build from the
#     6.4.3 source; left alone, SwiftPM's CMake would git-clone swift-syntax's main branch.
#   - Upstream's bootstrap ends by rebuilding SwiftPM with itself, which can't run here: the
#     CMake build is what ships.

SUBPROJECTS          += swiftpm
SWIFTPM_VERSION      := 6.4.3
SWIFTPM_TAG          := swift-$(SWIFTPM_VERSION)-RELEASE
SWIFTPM_SYSTEM_V     := 1.5.0
SWIFTPM_COLLECTIONS_V := 1.1.6
SWIFTPM_ASN1_V       := 1.3.2
SWIFTPM_CRYPTO_V     := 3.12.5
SWIFTPM_CERTS_V      := 1.10.1
DEB_SWIFTPM_V        ?= $(SWIFTPM_VERSION)+ios3

SWIFTPM_WORK         := $(BUILD_WORK)/swiftpm
# swift-driver's CMake setup, with shared libraries.
SWIFTPM_CMAKE        = $(subst -DBUILD_SHARED_LIBS=OFF,-DBUILD_SHARED_LIBS=ON,$(SWIFT_DRIVER_CMAKE))
SWIFTPM_PREFIX       := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/swift-$(SWIFTPM_VERSION)

swiftpm-setup: setup
	@test -x $(XIOS_SWIFTC) || { echo "Missing $(XIOS_SWIFTC): run x11/tools/install-swift-toolchain.sh"; exit 1; }
	$(call GITHUB_ARCHIVE,swiftlang,swift-package-manager,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swiftpm-swift-package-manager)
	$(call GITHUB_ARCHIVE,swiftlang,swift-build,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swiftpm-swift-build)
	$(call GITHUB_ARCHIVE,swiftlang,swift-tools-protocols,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swiftpm-swift-tools-protocols)
	$(call GITHUB_ARCHIVE,apple,swift-system,$(SWIFTPM_SYSTEM_V),$(SWIFTPM_SYSTEM_V),swiftpm-swift-system)
	$(call GITHUB_ARCHIVE,apple,swift-collections,$(SWIFTPM_COLLECTIONS_V),$(SWIFTPM_COLLECTIONS_V),swiftpm-swift-collections)
	$(call GITHUB_ARCHIVE,apple,swift-asn1,$(SWIFTPM_ASN1_V),$(SWIFTPM_ASN1_V),swiftpm-swift-asn1)
	$(call GITHUB_ARCHIVE,apple,swift-crypto,$(SWIFTPM_CRYPTO_V),$(SWIFTPM_CRYPTO_V),swiftpm-swift-crypto)
	$(call GITHUB_ARCHIVE,apple,swift-certificates,$(SWIFTPM_CERTS_V),$(SWIFTPM_CERTS_V),swiftpm-swift-certificates)
	$(call GITHUB_ARCHIVE,swiftlang,swift-syntax,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swifttc-swift-syntax)
	$(call GITHUB_ARCHIVE,swiftlang,swift-driver,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swiftdrv-swift-driver)
	$(call GITHUB_ARCHIVE,swiftlang,swift-llbuild,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swiftdrv-swift-llbuild)
	$(call GITHUB_ARCHIVE,swiftlang,swift-tools-support-core,$(SWIFTPM_VERSION),$(SWIFTPM_TAG),swiftdrv-swift-tools-support-core)
	$(call GITHUB_ARCHIVE,apple,swift-argument-parser,$(SWIFT_DRIVER_ARGP_V),$(SWIFT_DRIVER_ARGP_V),swiftdrv-swift-argument-parser)
	$(call EXTRACT_TAR,swiftpm-swift-package-manager-$(SWIFTPM_VERSION).tar.gz,swift-package-manager-$(SWIFTPM_TAG),swiftpm)
	$(call EXTRACT_TAR,swiftpm-swift-build-$(SWIFTPM_VERSION).tar.gz,swift-build-$(SWIFTPM_TAG),swiftpm/swift-build)
	$(call EXTRACT_TAR,swiftpm-swift-tools-protocols-$(SWIFTPM_VERSION).tar.gz,swift-tools-protocols-$(SWIFTPM_TAG),swiftpm/swift-tools-protocols)
	$(call EXTRACT_TAR,swiftpm-swift-system-$(SWIFTPM_SYSTEM_V).tar.gz,swift-system-$(SWIFTPM_SYSTEM_V),swiftpm/swift-system)
	$(call EXTRACT_TAR,swiftpm-swift-collections-$(SWIFTPM_COLLECTIONS_V).tar.gz,swift-collections-$(SWIFTPM_COLLECTIONS_V),swiftpm/swift-collections)
	$(call EXTRACT_TAR,swiftpm-swift-asn1-$(SWIFTPM_ASN1_V).tar.gz,swift-asn1-$(SWIFTPM_ASN1_V),swiftpm/swift-asn1)
	$(call EXTRACT_TAR,swiftpm-swift-crypto-$(SWIFTPM_CRYPTO_V).tar.gz,swift-crypto-$(SWIFTPM_CRYPTO_V),swiftpm/swift-crypto)
	$(call EXTRACT_TAR,swiftpm-swift-certificates-$(SWIFTPM_CERTS_V).tar.gz,swift-certificates-$(SWIFTPM_CERTS_V),swiftpm/swift-certificates)
	$(call EXTRACT_TAR,swifttc-swift-syntax-$(SWIFTPM_VERSION).tar.gz,swift-syntax-$(SWIFTPM_TAG),swiftpm/swift-syntax)
	$(call EXTRACT_TAR,swiftdrv-swift-driver-$(SWIFTPM_VERSION).tar.gz,swift-driver-$(SWIFTPM_TAG),swiftpm/swift-driver)
	$(call EXTRACT_TAR,swiftdrv-swift-llbuild-$(SWIFTPM_VERSION).tar.gz,swift-llbuild-$(SWIFTPM_TAG),swiftpm/llbuild)
	$(call EXTRACT_TAR,swiftdrv-swift-tools-support-core-$(SWIFTPM_VERSION).tar.gz,swift-tools-support-core-$(SWIFTPM_TAG),swiftpm/swift-tools-support-core)
	$(call EXTRACT_TAR,swiftdrv-swift-argument-parser-$(SWIFT_DRIVER_ARGP_V).tar.gz,swift-argument-parser-$(SWIFT_DRIVER_ARGP_V),swiftpm/swift-argument-parser)
	$(call DO_PATCH,swift-driver,swiftpm,-p1)
	$(call DO_PATCH,swiftpm,swiftpm,-p1)

ifneq ($(wildcard $(SWIFTPM_WORK)/.build_complete),)
swiftpm:
	@echo "Using previously built swiftpm."
else
swiftpm: swiftpm-setup
	# Each project finds the previous ones through the CMake config it exports in its
	# build tree (Utilities/bootstrap's order and options).
	unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS; \
	B=$(SWIFTPM_WORK)/build D=$(SWIFTPM_WORK)/build && \
	mkdir -p $$B/{llbuild,tsc,argp,driver,system,collections,protocols,asn1,crypto,certificates,swift-build,swiftpm} && \
	cd $$B/llbuild && $(SWIFTPM_CMAKE) -DLLBUILD_SUPPORT_BINDINGS=Swift \
		-DSQLite3_INCLUDE_DIR="$(XIOS_SWIFT_SDK)/usr/include" \
		-DSQLite3_LIBRARY="$(XIOS_SWIFT_SDK)/usr/lib/libsqlite3.tbd" \
		$(SWIFTPM_WORK)/llbuild && ninja products/all && \
	cd $$B/tsc && $(SWIFTPM_CMAKE) $(SWIFTPM_WORK)/swift-tools-support-core && ninja && \
	cd $$B/argp && $(SWIFTPM_CMAKE) -DBUILD_EXAMPLES=NO $(SWIFTPM_WORK)/swift-argument-parser && ninja && \
	cd $$B/system && $(SWIFTPM_CMAKE) $(SWIFTPM_WORK)/swift-system && ninja && \
	cd $$B/driver && $(SWIFTPM_CMAKE) \
		-DLLBuild_DIR=$$B/llbuild/cmake/modules \
		-DTSC_DIR=$$B/tsc/cmake/modules \
		-DArgumentParser_DIR=$$B/argp/cmake/modules \
		-DSwiftSystem_DIR=$$B/system/cmake/modules \
		$(SWIFTPM_WORK)/swift-driver && ninja && \
	cd $$B/collections && $(SWIFTPM_CMAKE) $(SWIFTPM_WORK)/swift-collections && ninja && \
	cd $$B/protocols && $(SWIFTPM_CMAKE) $(SWIFTPM_WORK)/swift-tools-protocols && ninja && \
	cd $$B/asn1 && $(SWIFTPM_CMAKE) $(SWIFTPM_WORK)/swift-asn1 && ninja && \
	cd $$B/crypto && $(SWIFTPM_CMAKE) -DSwiftASN1_DIR=$$B/asn1/cmake/modules $(SWIFTPM_WORK)/swift-crypto && ninja && \
	cd $$B/certificates && $(SWIFTPM_CMAKE) -DSwiftASN1_DIR=$$B/asn1/cmake/modules \
		-DSwiftCrypto_DIR=$$B/crypto/cmake/modules $(SWIFTPM_WORK)/swift-certificates && ninja && \
	cd $$B/swift-build && $(SWIFTPM_CMAKE) \
		-DSwiftSystem_DIR=$$B/system/cmake/modules \
		-DSwiftASN1_DIR=$$B/asn1/cmake/modules \
		-DSwiftCrypto_DIR=$$B/crypto/cmake/modules \
		-DLLBuild_DIR=$$D/llbuild/cmake/modules \
		-DTSC_DIR=$$D/tsc/cmake/modules \
		-DArgumentParser_DIR=$$D/argp/cmake/modules \
		-DSwiftDriver_DIR=$$D/driver/cmake/modules \
		-DSwiftToolsProtocols_DIR=$$B/protocols/cmake/modules \
		-DSQLite3_INCLUDE_DIR="$(XIOS_SWIFT_SDK)/usr/include" \
		-DSQLite3_LIBRARY="$(XIOS_SWIFT_SDK)/usr/lib/libsqlite3.tbd" \
		$(SWIFTPM_WORK)/swift-build && ninja && \
	cd $$B/swiftpm && $(SWIFTPM_CMAKE) \
		-DSWIFTPM_PATH_TO_SWIFT_SYNTAX_SOURCE=$(SWIFTPM_WORK)/swift-syntax \
		-DFETCHCONTENT_FULLY_DISCONNECTED=ON \
		-DSwiftSystem_DIR=$$B/system/cmake/modules \
		-DSwiftCollections_DIR=$$B/collections/cmake/modules \
		-DSwiftASN1_DIR=$$B/asn1/cmake/modules \
		-DSwiftCrypto_DIR=$$B/crypto/cmake/modules \
		-DSwiftCertificates_DIR=$$B/certificates/cmake/modules \
		-DSwiftToolsProtocols_DIR=$$B/protocols/cmake/modules \
		-DSwiftBuild_DIR=$$B/swift-build/cmake/modules \
		-DLLBuild_DIR=$$D/llbuild/cmake/modules \
		-DTSC_DIR=$$D/tsc/cmake/modules \
		-DArgumentParser_DIR=$$D/argp/cmake/modules \
		-DSwiftDriver_DIR=$$D/driver/cmake/modules \
		-DSQLite3_INCLUDE_DIR="$(XIOS_SWIFT_SDK)/usr/include" \
		-DSQLite3_LIBRARY="$(XIOS_SWIFT_SDK)/usr/lib/libsqlite3.tbd" \
		$(SWIFTPM_WORK) && ninja
	# Stage. The commands go next to swiftc (bin/), where `swift build` looks for swift-build
	# and SwiftPM finds the toolchain; lib/swift/pm (PackageDescription, PackagePlugin,
	# CompilerPluginSupport) from the Runtimes install rules. The 87 libraries go in a private
	# lib/swiftpm: the toolchain's lib/ already holds its own swift-syntax under the same
	# names (libSwiftSyntax.dylib, ...), built with library evolution, so the run path
	# lib/swift-6.4.3/lib becomes lib/swift-6.4.3/lib/swiftpm. SwiftPM's full install isn't
	# used: it also wants swift-syntax libraries SwiftPM doesn't build, and lib/swift/host.
	rm -rf $(BUILD_STAGE)/swiftpm
	B=$(SWIFTPM_WORK)/build P=$(BUILD_STAGE)/swiftpm$(SWIFTPM_PREFIX) && \
	mkdir -p $$P/bin $$P/lib/swiftpm && \
	DESTDIR=$(BUILD_STAGE)/swiftpm cmake -P $$B/swiftpm/Sources/Runtimes/cmake_install.cmake && \
	cp -a $$B/swiftpm/bin/swift-{build,package,run,test,sdk,package-collection,package-registry,experimental-sdk} $$P/bin/ && \
	find $$B -path '*/CMakeFiles' -prune -o -path '*/lib/*.dylib' -print | grep -v '/pm/' | \
		xargs -I{} cp -a {} $$P/lib/swiftpm/ && \
	for f in $$P/bin/* $$P/lib/swiftpm/*.dylib; do \
		if $(OTOOL) -l $$f | grep -q 'path $(SWIFTPM_PREFIX)/lib (offset'; then \
			$(I_N_T) -rpath $(SWIFTPM_PREFIX)/lib $(SWIFTPM_PREFIX)/lib/swiftpm $$f || exit 1; \
		fi; \
	done
	touch $(SWIFTPM_WORK)/.build_complete
	$(call AFTER_BUILD)
endif

swiftpm-package: swiftpm
	# swiftpm.mk Package Structure
	rm -rf $(BUILD_DIST)/swiftpm-$(SWIFTPM_VERSION)
	cp -a $(BUILD_STAGE)/swiftpm $(BUILD_DIST)/swiftpm-$(SWIFTPM_VERSION)

	# swiftpm.mk Sign
	$(call SIGN,swiftpm-$(SWIFTPM_VERSION),general.xml)

	# swiftpm.mk Make .debs
	$(call PACK,swiftpm-$(SWIFTPM_VERSION),DEB_SWIFTPM_V)

	# swiftpm.mk Build cleanup
	rm -rf $(BUILD_DIST)/swiftpm-$(SWIFTPM_VERSION)

.PHONY: swiftpm swiftpm-package
