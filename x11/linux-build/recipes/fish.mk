ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# fish 4, the friendly interactive shell, now written in Rust (owner's request, 2026-12-11;
# Procursus's own recipe was fish 3.7.1, C++). Built with cargo alone, as upstream documents
# ("Building fish with Cargo"): fish's functions, completions and translations are embedded
# in the binary, and the install paths come from PREFIX/SYSCONFDIR at build time, so fish
# reads $(MEMO_PREFIX)/etc/fish/config.fish. Not built: the HTML manual (fish's `help` then
# opens the online one). The man pages (`abbr --help`, `man abbr`) are embedded too; they need
# sphinx-build on the build host, so FISH_BUILD_DOCS=1 makes a missing one an error instead of
# a silent build without them.
#
# Source: the release tarball (sha256 = the digest GitHub publishes for the asset). It has
# no vendored crates, so setup runs `cargo vendor` against the shipped Cargo.lock (cargo
# checks every crate's checksum against it), with CARGO_HOME inside the work tree.

SUBPROJECTS    += fish
FISH_VERSION   := 4.9.3
FISH_SHA256    := 20998a25f73217ddcc19f499055fd587e9912d1ad6e7109120fbcf2871f0b98c
DEB_FISH_V     ?= $(FISH_VERSION)+ios3
FISH_BIN       := $(BUILD_WORK)/fish/.bin
# libiosexec by its path, with no -L into build_base: that would come before pcre2-sys's own
# search path, and ld took build_base's libpcre2-32.a (Procursus's, with a JIT calling the
# macOS-only pthread_jit_write_protect_np) instead of the bundled, JIT-less one.
FISH_RUSTFLAGS := -Clink-arg=-B$(FISH_BIN)/ -Clink-arg=-isysroot -Clink-arg=$(TARGET_SYSROOT) -Clink-arg=-miphoneos-version-min=16.0 -Clink-arg=$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libiosexec.1.tbd

# CARGO_TARGET_DIR stays in the work tree (on /home): never on the /tmp tmpfs.
FISH_ENV := \
	PATH="$(BUILD_TOOLS):$$PATH" \
	CARGO_HOME="$(BUILD_WORK)/fish/.cargo-home" \
	CARGO_TARGET_DIR="$(BUILD_WORK)/fish/target" \
	CARGO_TARGET_AARCH64_APPLE_IOS_LINKER="$(GNU_HOST_TRIPLE)-clang" \
	CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="$(FISH_RUSTFLAGS)" \
	CC_aarch64_apple_ios="$(CC)" \
	CFLAGS_aarch64_apple_ios="$(CFLAGS)" \
	AR_aarch64_apple_ios="$(GNU_HOST_TRIPLE)-ar" \
	IPHONEOS_DEPLOYMENT_TARGET=16.0 \
	PCRE2_SYS_STATIC=1 \
	PREFIX="$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)" \
	SYSCONFDIR="$(MEMO_PREFIX)/etc" \
	FISH_BUILD_DOCS=1

fish-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/fish-shell/fish-shell/releases/download/$(FISH_VERSION)/fish-$(FISH_VERSION).tar.xz)
	$(call CHECKSUM_VERIFY,sha256,fish-$(FISH_VERSION).tar.xz,$(FISH_SHA256))
	$(call EXTRACT_TAR,fish-$(FISH_VERSION).tar.xz,fish-$(FISH_VERSION),fish)
	$(call DO_PATCH,fish,fish,-p1)
	mkdir -p $(BUILD_WORK)/fish/.cargo
	cd $(BUILD_WORK)/fish && CARGO_HOME="$(BUILD_WORK)/fish/.cargo-home" \
		cargo vendor --locked vendor > $(BUILD_WORK)/fish/.cargo/config.toml
	# clang must find cctools' ld64 when cargo links for iOS.
	mkdir -p $(FISH_BIN)
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(FISH_BIN)/ld

ifneq ($(wildcard $(BUILD_WORK)/fish/.build_complete),)
fish:
	@echo "Using previously built fish."
else
fish: fish-setup libiosexec
	cd $(BUILD_WORK)/fish && $(FISH_ENV) cargo build --release --offline --locked \
		--target aarch64-apple-ios --bin fish
	rm -rf $(BUILD_STAGE)/fish
	mkdir -p $(BUILD_STAGE)/fish$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp -a $(BUILD_WORK)/fish/target/aarch64-apple-ios/release/fish \
		$(BUILD_STAGE)/fish$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/fish
	# fish is multi-call: started as fish_indent or fish_key_reader it becomes that tool
	# (src/bin/fish.rs). Upstream's CMake install links them to fish too.
	ln -s fish $(BUILD_STAGE)/fish$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/fish_indent
	ln -s fish $(BUILD_STAGE)/fish$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/fish_key_reader
	# The system config file upstream's CMake install puts in sysconfdir (comments only).
	install -Dm 0644 $(BUILD_WORK)/fish/etc/config.fish \
		$(BUILD_STAGE)/fish$(MEMO_PREFIX)/etc/fish/config.fish
	# Adds the $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib rpath and strips.
	$(call AFTER_BUILD)
endif

fish-package: fish-stage
	rm -rf $(BUILD_DIST)/fish
	mkdir -p $(BUILD_DIST)/fish
	cp -a $(BUILD_STAGE)/fish/. $(BUILD_DIST)/fish/
	$(call SIGN,fish,general.xml)
	$(call PACK,fish,DEB_FISH_V)
	rm -rf $(BUILD_DIST)/fish

.PHONY: fish fish-package
