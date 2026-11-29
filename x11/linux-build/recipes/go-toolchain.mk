ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Go 1.27 built to run on the iPad (ROADMAP R24; the newest Go, owner's decision). Replaces
# Procursus's golang.mk (1.22, not built here) under a new name, so its build_patch/golang
# and controls stay out of the way.
#   - Cross-built here with make.bash: GOOS=ios GOARCH=arm64, bootstrapped by this machine's
#     go (a build tool, never shipped). ios/arm64 always links externally, so every program
#     and the toolchain itself link through a C compiler: here swift-toolchain's ios-clang
#     (clang 21, patched iPhoneOS27.2 SDK, iOS 16.0) under the name clang-21, which is the
#     default C compiler baked into the toolchain for the iPad.
#   - On the iPad, clang-21's ld signs the output with ldid and entitlements and adds the
#     prefix's rpath (swift-toolchain). Patch 0002 keeps that signature through cmd/link's
#     and cmd/go's own edits of the binary. Patch 0001 sends exec through libiosexec.
#   - go.env says GOTOOLCHAIN=local: the toolchains go would download have no iOS build.

SUBPROJECTS          += go-toolchain
GO_TOOLCHAIN_VERSION := 1.27.4
# Packages and commands carry major.minor (golang-1.27-go, go-1.27), so a point release
# upgrades in place and 1.28 installs beside it.
GO_TOOLCHAIN_SERIES  := 1.27
GO_TOOLCHAIN_SHA256  := 73cfb8571aec0c01177687db87163d46aa20e9779672772891aa17654d9a6099
DEB_GO_TOOLCHAIN_V   ?= $(GO_TOOLCHAIN_VERSION)+ios3

GO_TOOLCHAIN_WORK    := $(BUILD_WORK)/go-toolchain
GO_TOOLCHAIN_PREFIX  := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
GO_TOOLCHAIN_ROOT    := $(GO_TOOLCHAIN_PREFIX)/lib/go-$(GO_TOOLCHAIN_SERIES)
GO_TOOLCHAIN_STAGE   := $(BUILD_STAGE)/go-toolchain$(GO_TOOLCHAIN_ROOT)

go-toolchain-setup: setup
	@test -x $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang || { echo "Missing $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang: run x11/tools/install-swift-toolchain.sh"; exit 1; }
	@command -v go >/dev/null || { echo "Missing a host go to bootstrap with"; exit 1; }
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://go.dev/dl/go$(GO_TOOLCHAIN_VERSION).src.tar.gz)
	$(call CHECKSUM_VERIFY,sha256,go$(GO_TOOLCHAIN_VERSION).src.tar.gz,$(GO_TOOLCHAIN_SHA256))
	$(call EXTRACT_TAR,go$(GO_TOOLCHAIN_VERSION).src.tar.gz,go,go-toolchain)
	$(call DO_PATCH,go-toolchain,go-toolchain,-p1)
	# The target C compilers under the names the toolchain will use on the iPad.
	mkdir -p $(GO_TOOLCHAIN_WORK)/xios-bin
	printf '#!/bin/sh\nexec %s "$$@"\n' $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang > $(GO_TOOLCHAIN_WORK)/xios-bin/clang-21
	printf '#!/bin/sh\nexec %s "$$@"\n' $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ > $(GO_TOOLCHAIN_WORK)/xios-bin/clang++-21
	chmod 755 $(GO_TOOLCHAIN_WORK)/xios-bin/clang-21 $(GO_TOOLCHAIN_WORK)/xios-bin/clang++-21

ifneq ($(wildcard $(GO_TOOLCHAIN_WORK)/.build_complete),)
go-toolchain:
	@echo "Using previously built go-toolchain."
else
go-toolchain: go-toolchain-setup
	cd $(GO_TOOLCHAIN_WORK)/src && unset CC CXX CPP AR LD RANLIB STRIP NM LIPO OTOOL LIBTOOL I_N_T \
			CFLAGS CXXFLAGS CPPFLAGS ASFLAGS LDFLAGS PKG_CONFIG_PATH PKG_CONFIG_LIBDIR ACLOCAL_PATH \
			GOROOT GOPATH GOFLAGS GOOS GOARCH GOENV GOEXPERIMENT && \
		export PATH="$(GO_TOOLCHAIN_WORK)/xios-bin:$$PATH" GOROOT_BOOTSTRAP="$$(go env GOROOT)" \
			GOOS=ios GOARCH=arm64 CGO_ENABLED=1 CC=clang CC_FOR_TARGET=clang-21 CXX_FOR_TARGET=clang++-21 \
			CGO_LDFLAGS="-L$(BUILD_BASE)$(GO_TOOLCHAIN_PREFIX)/lib" && \
		./make.bash
	rm -rf $(BUILD_STAGE)/go-toolchain
	mkdir -p $(GO_TOOLCHAIN_STAGE)/bin $(GO_TOOLCHAIN_STAGE)/pkg/tool
	cp -a $(GO_TOOLCHAIN_WORK)/bin/ios_arm64/{go,gofmt} $(GO_TOOLCHAIN_STAGE)/bin/
	cp -a $(GO_TOOLCHAIN_WORK)/pkg/tool/ios_arm64 $(GO_TOOLCHAIN_STAGE)/pkg/tool/
	cp -a $(GO_TOOLCHAIN_WORK)/pkg/include $(GO_TOOLCHAIN_STAGE)/pkg/
	cp -a $(GO_TOOLCHAIN_WORK)/{VERSION,go.env,LICENSE,PATENTS} $(GO_TOOLCHAIN_STAGE)/
	sed -i 's/^GOTOOLCHAIN=.*/GOTOOLCHAIN=local/' $(GO_TOOLCHAIN_STAGE)/go.env
	grep -qx GOTOOLCHAIN=local $(GO_TOOLCHAIN_STAGE)/go.env
	# The binaries alone so far: AFTER_BUILD adds the prefix rpath (libiosexec is
	# @rpath/libiosexec.1.dylib) and strips every Mach-O in the stage, and src/ holds Mach-O
	# test files that must stay as they are.
	$(call AFTER_BUILD)
	cp -a $(GO_TOOLCHAIN_WORK)/{src,lib,misc,api,doc} $(GO_TOOLCHAIN_STAGE)/
endif

# Versioned packages (as for Rust and Swift), split by recipes/go-toolchain/packages.txt;
# golang-all is empty and pulls in golang-1.27-go. The plain go and gofmt are
# update-alternatives links set up by golang-1.27-go's postinst (group go).
GO_TOOLCHAIN_DEBS := golang-$(GO_TOOLCHAIN_SERIES)-go golang-$(GO_TOOLCHAIN_SERIES)-src golang-all

go-toolchain-package: go-toolchain
	# go-toolchain.mk Package Structure: one package per manifest name; the split fails on
	# any staged file the manifest does not assign.
	for d in $(GO_TOOLCHAIN_DEBS); do rm -rf $(BUILD_DIST)/$$d; mkdir -p $(BUILD_DIST)/$$d; done
	bash $(BUILD_FIXES)/swift-toolchain/split-packages.sh $(BUILD_FIXES)/go-toolchain/packages.txt \
		$(BUILD_STAGE)/go-toolchain $(BUILD_DIST) $(GO_TOOLCHAIN_PREFIX) lib/go-$(GO_TOOLCHAIN_SERIES)
	mkdir -p $(BUILD_DIST)/golang-$(GO_TOOLCHAIN_SERIES)-go$(GO_TOOLCHAIN_PREFIX)/bin
	for c in go gofmt; do \
		ln -sf ../lib/go-$(GO_TOOLCHAIN_SERIES)/bin/$$c $(BUILD_DIST)/golang-$(GO_TOOLCHAIN_SERIES)-go$(GO_TOOLCHAIN_PREFIX)/bin/$$c-$(GO_TOOLCHAIN_SERIES); \
	done

	# go-toolchain.mk Sign
	$(call SIGN,golang-$(GO_TOOLCHAIN_SERIES)-go,general.xml)

	# go-toolchain.mk Make .debs
	$(call PACK,golang-$(GO_TOOLCHAIN_SERIES)-go,DEB_GO_TOOLCHAIN_V)
	$(call PACK,golang-$(GO_TOOLCHAIN_SERIES)-src,DEB_GO_TOOLCHAIN_V)
	$(call PACK,golang-all,DEB_GO_TOOLCHAIN_V)

	# go-toolchain.mk Build cleanup
	for d in $(GO_TOOLCHAIN_DEBS); do rm -rf $(BUILD_DIST)/$$d; done

.PHONY: go-toolchain go-toolchain-package
