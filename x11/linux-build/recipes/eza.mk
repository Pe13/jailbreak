ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# eza, the maintained successor of exa (owner's request, 2026-12-11: the CachyOS fish config
# in the fish package aliases ls, la, ll, lt and l. to it). Built with cargo, as fish is.
# The git column (--git) needs libgit2 1.9 (git2 0.21); the sysroot has Procursus's 1.5, so
# libgit2 is built from the libgit2-sys crate's bundled source and linked statically
# (vendored-libgit2). git2 has no default features here: local repositories only, which is
# all eza does, so no OpenSSL or libssh2. zlib is the SDK's.
#
# RUSTUP_TOOLCHAIN=stable: eza's rust-toolchain.toml pins 1.90, and rustup would download that
# toolchain (without the iOS target) into ~/.rustup. Its MSRV is 1.90, so stable builds it.
#
# Source: GitHub's tag archive (sha256 pinned). Setup runs `cargo vendor` against the shipped
# Cargo.lock, with CARGO_HOME inside the work tree, then the port patches: 0001 teaches the
# vendored uzers crate about iOS. Cargo refuses an edited crate whose .cargo-checksum.json
# lists files, so setup empties that list for exactly the patched crates.

SUBPROJECTS  += eza
EZA_VERSION  := 0.23.5
EZA_SHA256   := bbf179f2611c904014431740b559e8055276c12fcf978a7e31c271663548337f
DEB_EZA_V    ?= $(EZA_VERSION)+ios1
EZA_BIN      := $(BUILD_WORK)/eza/.bin
EZA_PATCHED_CRATES := uzers
EZA_RUSTFLAGS := -Clink-arg=-B$(EZA_BIN)/ -Clink-arg=-isysroot -Clink-arg=$(TARGET_SYSROOT) -Clink-arg=-miphoneos-version-min=16.0 -Clink-arg=$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libiosexec.1.tbd

# CARGO_TARGET_DIR stays in the work tree (on /home): never on the /tmp tmpfs.
EZA_ENV := \
	PATH="$(BUILD_TOOLS):$$PATH" \
	CARGO_HOME="$(BUILD_WORK)/eza/.cargo-home" \
	CARGO_TARGET_DIR="$(BUILD_WORK)/eza/target" \
	CARGO_TARGET_AARCH64_APPLE_IOS_LINKER="$(GNU_HOST_TRIPLE)-clang" \
	CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="$(EZA_RUSTFLAGS)" \
	CC_aarch64_apple_ios="$(CC)" \
	CFLAGS_aarch64_apple_ios="$(CFLAGS)" \
	AR_aarch64_apple_ios="$(GNU_HOST_TRIPLE)-ar" \
	IPHONEOS_DEPLOYMENT_TARGET=16.0 \
	RUSTUP_TOOLCHAIN=stable

eza-setup: setup
	$(call GITHUB_ARCHIVE,eza-community,eza,$(EZA_VERSION),v$(EZA_VERSION))
	$(call CHECKSUM_VERIFY,sha256,eza-$(EZA_VERSION).tar.gz,$(EZA_SHA256))
	$(call EXTRACT_TAR,eza-$(EZA_VERSION).tar.gz,eza-$(EZA_VERSION),eza)
	mkdir -p $(BUILD_WORK)/eza/.cargo
	if [ ! -d $(BUILD_WORK)/eza/vendor ]; then \
		cd $(BUILD_WORK)/eza && CARGO_HOME="$(BUILD_WORK)/eza/.cargo-home" \
			cargo vendor --locked vendor > $(BUILD_WORK)/eza/.cargo/config.toml; \
	fi
	$(call DO_PATCH,eza,eza,-p1)
	for crate in $(EZA_PATCHED_CRATES); do \
		sed -i 's/"files":{[^}]*}/"files":{}/' $(BUILD_WORK)/eza/vendor/$$crate/.cargo-checksum.json || exit 1; \
	done
	# clang must find cctools' ld64 when cargo links for iOS.
	mkdir -p $(EZA_BIN)
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(EZA_BIN)/ld

ifneq ($(wildcard $(BUILD_WORK)/eza/.build_complete),)
eza:
	@echo "Using previously built eza."
else
eza: eza-setup libiosexec
	cd $(BUILD_WORK)/eza && $(EZA_ENV) cargo build --release --offline --locked \
		--target aarch64-apple-ios --features vendored-libgit2
	rm -rf $(BUILD_STAGE)/eza
	install -Dm 0755 $(BUILD_WORK)/eza/target/aarch64-apple-ios/release/eza \
		$(BUILD_STAGE)/eza$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/eza
	install -Dm 0644 $(BUILD_WORK)/eza/completions/fish/eza.fish \
		$(BUILD_STAGE)/eza$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_completions.d/eza.fish
	install -Dm 0644 $(BUILD_WORK)/eza/completions/bash/eza \
		$(BUILD_STAGE)/eza$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/bash-completion/completions/eza
	install -Dm 0644 $(BUILD_WORK)/eza/completions/zsh/_eza \
		$(BUILD_STAGE)/eza$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/site-functions/_eza
	# Adds the $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib rpath and strips.
	$(call AFTER_BUILD)
endif

eza-package: eza-stage
	rm -rf $(BUILD_DIST)/eza
	mkdir -p $(BUILD_DIST)/eza
	cp -a $(BUILD_STAGE)/eza/. $(BUILD_DIST)/eza/
	$(call SIGN,eza,general.xml)
	$(call PACK,eza,DEB_EZA_V)
	rm -rf $(BUILD_DIST)/eza

.PHONY: eza eza-package
