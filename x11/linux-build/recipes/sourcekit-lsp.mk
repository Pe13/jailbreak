ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# sourcekit-lsp 6.4.3 for the iPad: the Swift (and C/C++, through clangd) language server
# for editors, with swift-6.4.3's in-process SourceKit.
#   - Cross-built with CMake on SwiftPM's build tree (swiftpm.mk): SwiftPM's libraries and
#     its dependencies (swift-syntax, swift-tools-protocols, swift-crypto, llbuild, TSC, ...)
#     are swiftpm-6.4.3's shared libraries, found through the CMake configs that tree
#     exports. Built here: swift-lmdb and indexstore-db (the index), then sourcekit-lsp.
#   - Its libraries join SwiftPM's private lib/swift-6.4.3/lib/swiftpm. SourceKit loads the
#     two SourceKit plugins from the toolchain's lib/, so those go there.
#   - The CMake build leaves out the documentation service (swift-docc).
#   - SwiftPM's swift-syntax build puts each module in its own directory, and a module that
#     imports one privately still needs it found by its importers ("missing required modules:
#     'SwiftParser', ..."): CMAKE_Swift_FLAGS gets -I for each of them.
#   - Runs as sourcekit-lsp-6.4.3 through the toolchain's command wrapper (SDKROOT), and as
#     sourcekit-lsp through update-alternatives.

SUBPROJECTS            += sourcekit-lsp
SOURCEKIT_LSP_VERSION  := 6.4.3
SOURCEKIT_LSP_TAG      := swift-$(SOURCEKIT_LSP_VERSION)-RELEASE
DEB_SOURCEKIT_LSP_V    ?= $(SOURCEKIT_LSP_VERSION)+ios2

SOURCEKIT_LSP_WORK     := $(BUILD_WORK)/sourcekit-lsp

sourcekit-lsp-setup: setup
	$(call GITHUB_ARCHIVE,swiftlang,sourcekit-lsp,$(SOURCEKIT_LSP_VERSION),$(SOURCEKIT_LSP_TAG),sklsp-sourcekit-lsp)
	$(call GITHUB_ARCHIVE,swiftlang,indexstore-db,$(SOURCEKIT_LSP_VERSION),$(SOURCEKIT_LSP_TAG),sklsp-indexstore-db)
	$(call GITHUB_ARCHIVE,swiftlang,swift-lmdb,$(SOURCEKIT_LSP_VERSION),$(SOURCEKIT_LSP_TAG),sklsp-swift-lmdb)
	$(call EXTRACT_TAR,sklsp-sourcekit-lsp-$(SOURCEKIT_LSP_VERSION).tar.gz,sourcekit-lsp-$(SOURCEKIT_LSP_TAG),sourcekit-lsp)
	$(call EXTRACT_TAR,sklsp-indexstore-db-$(SOURCEKIT_LSP_VERSION).tar.gz,indexstore-db-$(SOURCEKIT_LSP_TAG),sourcekit-lsp/indexstore-db)
	$(call EXTRACT_TAR,sklsp-swift-lmdb-$(SOURCEKIT_LSP_VERSION).tar.gz,swift-lmdb-$(SOURCEKIT_LSP_TAG),sourcekit-lsp/swift-lmdb)
	$(call DO_PATCH,sourcekit-lsp,sourcekit-lsp,-p1)

ifneq ($(wildcard $(SOURCEKIT_LSP_WORK)/.build_complete),)
sourcekit-lsp:
	@echo "Using previously built sourcekit-lsp."
else
sourcekit-lsp: sourcekit-lsp-setup swiftpm
	unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS; \
	S=$(SWIFTPM_WORK)/build B=$(SOURCEKIT_LSP_WORK)/build && \
	mkdir -p $$B/{lmdb,indexstore-db,sourcekit-lsp} && \
	cd $$B/lmdb && $(SWIFTPM_CMAKE) $(SOURCEKIT_LSP_WORK)/swift-lmdb && ninja && \
	cd $$B/indexstore-db && $(SWIFTPM_CMAKE) -DLMDB_DIR=$$B/lmdb/cmake/modules \
		$(SOURCEKIT_LSP_WORK)/indexstore-db && ninja && \
	SYNTAX_I=$$(for d in $$S/swiftpm/_deps/swiftsyntax-build/Sources/*/; do printf -- '-I%s ' "$$d"; done) && \
	cd $$B/sourcekit-lsp && $(SWIFTPM_CMAKE) \
		-DCMAKE_Swift_FLAGS="$$SYNTAX_I" \
		-DLMDB_DIR=$$B/lmdb/cmake/modules \
		-DIndexStoreDB_DIR=$$B/indexstore-db/cmake/modules \
		-DSwiftPM_DIR=$$S/swiftpm/cmake/modules \
		-DSwiftSyntax_DIR=$$S/swiftpm/_deps/swiftsyntax-build/cmake/modules \
		-DLLBuild_DIR=$$S/llbuild/cmake/modules \
		-DTSC_DIR=$$S/tsc/cmake/modules \
		-DArgumentParser_DIR=$$S/argp/cmake/modules \
		-DSwiftDriver_DIR=$$S/driver/cmake/modules \
		-DSwiftSystem_DIR=$$S/system/cmake/modules \
		-DSwiftCollections_DIR=$$S/collections/cmake/modules \
		-DSwiftASN1_DIR=$$S/asn1/cmake/modules \
		-DSwiftCrypto_DIR=$$S/crypto/cmake/modules \
		-DSwiftCertificates_DIR=$$S/certificates/cmake/modules \
		-DSwiftToolsProtocols_DIR=$$S/protocols/cmake/modules \
		-DSwiftBuild_DIR=$$S/swift-build/cmake/modules \
		$(SOURCEKIT_LSP_WORK) && ninja
	# Stage: the command next to swiftc; its libraries in SwiftPM's private lib/swiftpm
	# (run path rewritten as in swiftpm.mk); the SourceKit plugins in the toolchain's lib/,
	# where sourcekit-lsp looks for them.
	rm -rf $(BUILD_STAGE)/sourcekit-lsp
	B=$(SOURCEKIT_LSP_WORK)/build P=$(BUILD_STAGE)/sourcekit-lsp$(SWIFTPM_PREFIX) && \
	mkdir -p $$P/bin $$P/lib/swiftpm $(BUILD_STAGE)/sourcekit-lsp$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin && \
	cp -a $$B/sourcekit-lsp/bin/sourcekit-lsp $$P/bin/ && \
	find $$B -path '*/CMakeFiles' -prune -o -name '*.dylib' -print | \
		xargs -I{} cp -a {} $$P/lib/swiftpm/ && \
	for f in $$P/bin/* $$P/lib/swiftpm/*.dylib; do \
		if $(OTOOL) -l $$f | grep -q 'path $(SWIFTPM_PREFIX)/lib (offset'; then \
			$(I_N_T) -rpath $(SWIFTPM_PREFIX)/lib $(SWIFTPM_PREFIX)/lib/swiftpm $$f || exit 1; \
		fi; \
	done && \
	mv $$P/lib/swiftpm/lib{SwiftSourceKitPlugin,SwiftSourceKitClientPlugin}.dylib $$P/lib/ && \
	ln -sf ../lib/swift-$(SOURCEKIT_LSP_VERSION)/bin/xios-tool-wrapper \
		$(BUILD_STAGE)/sourcekit-lsp$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/sourcekit-lsp-$(SOURCEKIT_LSP_VERSION)
	touch $(SOURCEKIT_LSP_WORK)/.build_complete
	$(call AFTER_BUILD)
endif

sourcekit-lsp-package: sourcekit-lsp
	# sourcekit-lsp.mk Package Structure
	rm -rf $(BUILD_DIST)/sourcekit-lsp-$(SOURCEKIT_LSP_VERSION)
	cp -a $(BUILD_STAGE)/sourcekit-lsp $(BUILD_DIST)/sourcekit-lsp-$(SOURCEKIT_LSP_VERSION)

	# sourcekit-lsp.mk Sign
	$(call SIGN,sourcekit-lsp-$(SOURCEKIT_LSP_VERSION),general.xml)

	# sourcekit-lsp.mk Make .debs
	$(call PACK,sourcekit-lsp-$(SOURCEKIT_LSP_VERSION),DEB_SOURCEKIT_LSP_V)

	# sourcekit-lsp.mk Build cleanup
	rm -rf $(BUILD_DIST)/sourcekit-lsp-$(SOURCEKIT_LSP_VERSION)

.PHONY: sourcekit-lsp sourcekit-lsp-package
