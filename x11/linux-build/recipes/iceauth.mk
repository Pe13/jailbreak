ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# iceauth: ICE authority file utility. xfce4-session runs it (ICEAUTH=.../bin/iceauth) to
# register its ICE/XSMP auth cookies. Procursus has libice but no iceauth.
# The tarball is pinned by sha256 (taken from x.org 2026-12-06) instead of PGP_VERIFY, because
# the signing key is not in the build host's keyring.

SUBPROJECTS        += iceauth
ICEAUTH_VERSION    := 1.0.11
DEB_ICEAUTH_V      ?= $(ICEAUTH_VERSION)+ios1
ICEAUTH_SHA256     := 9d633cf0d4d1d98e3ef02d18660372958b60a67016e8a72cd04093a8d8f8d4e9
ICEAUTH_TARBALL    := iceauth-$(ICEAUTH_VERSION).tar.xz

iceauth-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.x.org/releases/individual/app/$(ICEAUTH_TARBALL))
	if ! echo "$(ICEAUTH_SHA256)  $(BUILD_SOURCE)/$(ICEAUTH_TARBALL)" | sha256sum -c --status -; then \
		echo "ERROR: $(ICEAUTH_TARBALL) checksum mismatch, removing it for a refetch" >&2; \
		rm -f "$(BUILD_SOURCE)/$(ICEAUTH_TARBALL)"; \
		exit 1; \
	fi
	$(call EXTRACT_TAR,$(ICEAUTH_TARBALL),iceauth-$(ICEAUTH_VERSION),iceauth)

ifneq ($(wildcard $(BUILD_WORK)/iceauth/.build_complete),)
iceauth:
	@echo "Using previously built iceauth."
else
iceauth: iceauth-setup libice xorgproto
	cd $(BUILD_WORK)/iceauth && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS)
	+$(MAKE) -C $(BUILD_WORK)/iceauth
	+$(MAKE) -C $(BUILD_WORK)/iceauth install \
		DESTDIR=$(BUILD_STAGE)/iceauth
	$(call AFTER_BUILD,copy)
endif

iceauth-package: iceauth-stage
	# iceauth.mk Package Structure
	rm -rf $(BUILD_DIST)/iceauth

	# iceauth.mk Prep iceauth
	cp -a $(BUILD_STAGE)/iceauth $(BUILD_DIST)

	# iceauth.mk Sign
	$(call SIGN,iceauth,general.xml)

	# iceauth.mk Make .debs
	$(call PACK,iceauth,DEB_ICEAUTH_V)

	# iceauth.mk Build cleanup
	rm -rf $(BUILD_DIST)/iceauth

.PHONY: iceauth iceauth-package
