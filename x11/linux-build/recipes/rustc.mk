ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Rust 1.100 built to run on the iPad (ROADMAP R24), with its own LLVM (23.1.5, the
# owner's choice of 2026-11-26 over sharing swift-toolchain's LLVM 21). Replaces
# Procursus's rust.mk (1.56.1, WIP, macOS hosts only) under a new name, so its old
# build_patch/rust and controls stay out of the way.
#   - Cross-built here: bootstrap runs on Linux with build = x86_64-unknown-linux-gnu and
#     host = target = aarch64-apple-ios. It builds a Linux LLVM (tablegen, and the
#     llvm-config rustc_llvm reads), then LLVM for iOS, then the compilers. The stage0
#     compiler is the 1.99.0 beta bootstrap downloads from static.rust-lang.org (a build
#     tool here, never shipped).
#   - Target C and C++ use swift-toolchain's ios-clang (clang 21, patched iPhoneOS27.2 SDK,
#     iOS 16.0), the same SDK the iPad's clang defaults to. build_base's include dir is kept
#     out (guide 8.75): OpenSSL's headers come from a private dir.
#   - On the iPad, rustc links with clang-21, whose ld signs the output and adds the
#     prefix's rpath (swift-toolchain), so programs, build scripts and proc macros come out
#     signed. Patch 0001 gives rustc the Theos SDK path, since the iPad has no xcrun.
#   - cargo links the iPad's libcurl, OpenSSL and zlib (found in build_base/usr/lib;
#     AFTER_BUILD adds the prefix rpath to every Mach-O); libgit2 and libssh2 are
#     the vendored copies cargo builds statically. The vendored objc2-* crates link UIKit,
#     CloudKit and other frameworks into cargo: harmless on iOS, only startup cost.

SUBPROJECTS          += rustc
RUSTC_VERSION        := 1.100.0
# Packages and commands carry major.minor (rustc-1.100, cargo-1.100), so a point release
# upgrades in place and 1.101 installs beside it.
RUSTC_SERIES         := 1.100
RUSTC_SHA256         := 90dab90b8084eb57c35ae2b1d0b70c8e5138ace6023b22c60a5a400f586f63b2
DEB_RUSTC_V          ?= $(RUSTC_VERSION)+ios2

RUSTC_WORK           := $(BUILD_WORK)/rustc
RUSTC_PREFIX         := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
RUSTC_TREE           := $(RUSTC_PREFIX)/lib/rust-$(RUSTC_SERIES)

rustc-setup: setup
	@test -x $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang || { echo "Missing $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang: run x11/tools/install-swift-toolchain.sh"; exit 1; }
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://static.rust-lang.org/dist/rustc-$(RUSTC_VERSION)-src.tar.xz)
	$(call CHECKSUM_VERIFY,sha256,rustc-$(RUSTC_VERSION)-src.tar.xz,$(RUSTC_SHA256))
	$(call EXTRACT_TAR,rustc-$(RUSTC_VERSION)-src.tar.xz,rustc-$(RUSTC_VERSION)-src,rustc)
	$(call DO_PATCH,rustc,rustc,-p1)
	sed -e 's|@XIOS_BUILD_DIR@|$(RUSTC_WORK)/build|g' \
		-e 's|@XIOS_SWIFT_TOOLCHAIN@|$(XIOS_SWIFT_TOOLCHAIN)|g' \
		-e 's|@XIOS_RUST_PREFIX@|$(RUSTC_TREE)|g' \
		$(RUSTC_WORK)/xios/bootstrap.toml > $(RUSTC_WORK)/bootstrap.toml
	# OpenSSL's headers alone (guide 8.75: build_base/usr/include also holds macOS libc
	# headers that break against the 27.2 SDK).
	mkdir -p $(RUSTC_WORK)/deps-include
	cp -a $(BUILD_BASE)$(RUSTC_PREFIX)/include/openssl $(RUSTC_WORK)/deps-include/

ifneq ($(wildcard $(RUSTC_WORK)/.build_complete),)
rustc:
	@echo "Using previously built rustc."
else
rustc: rustc-setup openssl curl zlib
	cd $(RUSTC_WORK) && unset CC CXX CPP AR LD RANLIB STRIP NM LIPO OTOOL LIBTOOL I_N_T \
			CFLAGS CXXFLAGS CPPFLAGS ASFLAGS LDFLAGS PKG_CONFIG_PATH PKG_CONFIG_LIBDIR ACLOCAL_PATH && \
		export SDKROOT="$(XIOS_SWIFT_SDK)" IPHONEOS_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET) \
			AARCH64_APPLE_IOS_OPENSSL_INCLUDE_DIR="$(RUSTC_WORK)/deps-include" \
			AARCH64_APPLE_IOS_OPENSSL_LIB_DIR="$(BUILD_BASE)$(RUSTC_PREFIX)/lib" \
			DESTDIR="$(BUILD_STAGE)/rustc" && \
		python3 x.py install
	rm -rf $(BUILD_STAGE)/rustc$(RUSTC_TREE)/share/doc
	rm -f $(BUILD_STAGE)/rustc$(RUSTC_TREE)/lib/rustlib/{install.log,uninstall.sh,rust-installer-version,components,manifest-*}
	$(call AFTER_BUILD)
endif

# Versioned packages (owner, 2026-11-26), split by recipes/rustc/packages.txt; rust-all is
# empty and pulls in rustc and cargo. The plain command names are update-alternatives links
# set up by the versioned packages' postinst (group rustc).
RUSTC_DEBS := rustc-$(RUSTC_SERIES) libstd-rust-dev-$(RUSTC_SERIES) cargo-$(RUSTC_SERIES) rust-clippy-$(RUSTC_SERIES) \
              rustfmt-$(RUSTC_SERIES) rust-analyzer-$(RUSTC_SERIES) rust-src-$(RUSTC_SERIES) rust-all
# <package>:<command>: /usr/bin/<command>-$(RUSTC_SERIES) -> ../lib/rust-$(RUSTC_SERIES)/bin/<command>
RUSTC_CMDS := rustc:rustc rustc:rustdoc cargo:cargo rust-clippy:cargo-clippy rust-clippy:clippy-driver \
              rustfmt:rustfmt rustfmt:cargo-fmt rust-analyzer:rust-analyzer

rustc-package: rustc
	# rustc.mk Package Structure: one package per manifest name; the split fails on any staged
	# file the manifest does not assign.
	for d in $(RUSTC_DEBS); do rm -rf $(BUILD_DIST)/$$d; mkdir -p $(BUILD_DIST)/$$d; done
	bash $(BUILD_FIXES)/swift-toolchain/split-packages.sh $(BUILD_FIXES)/rustc/packages.txt \
		$(BUILD_STAGE)/rustc $(BUILD_DIST) $(RUSTC_PREFIX) lib/rust-$(RUSTC_SERIES)
	for pc in $(RUSTC_CMDS); do \
		p=$${pc%%:*}-$(RUSTC_SERIES); c=$${pc#*:}; \
		[ -e $(BUILD_DIST)/$$p$(RUSTC_TREE)/bin/$$c ] || { echo "missing $$c in $$p"; exit 1; }; \
		mkdir -p $(BUILD_DIST)/$$p$(RUSTC_PREFIX)/bin; \
		ln -sf ../lib/rust-$(RUSTC_SERIES)/bin/$$c $(BUILD_DIST)/$$p$(RUSTC_PREFIX)/bin/$$c-$(RUSTC_SERIES); \
	done

	# rustc.mk Sign
	$(call SIGN,rustc-$(RUSTC_SERIES),general.xml)
	$(call SIGN,libstd-rust-dev-$(RUSTC_SERIES),general.xml)
	$(call SIGN,cargo-$(RUSTC_SERIES),general.xml)
	$(call SIGN,rust-clippy-$(RUSTC_SERIES),general.xml)
	$(call SIGN,rustfmt-$(RUSTC_SERIES),general.xml)
	$(call SIGN,rust-analyzer-$(RUSTC_SERIES),general.xml)

	# rustc.mk Make .debs
	$(call PACK,rustc-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,libstd-rust-dev-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,cargo-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,rust-clippy-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,rustfmt-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,rust-analyzer-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,rust-src-$(RUSTC_SERIES),DEB_RUSTC_V)
	$(call PACK,rust-all,DEB_RUSTC_V)

	# rustc.mk Build cleanup
	for d in $(RUSTC_DEBS); do rm -rf $(BUILD_DIST)/$$d; done

.PHONY: rustc rustc-package
