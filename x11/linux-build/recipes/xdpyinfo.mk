ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# xdpyinfo: lists what an X server offers (extensions, screens, visuals, depths). The first tool to
# run against Xwayland when an X11 client misbehaves. Procursus has no xdpyinfo (x11-apps does not
# include it).
# The tarball is pinned by sha256 (taken from x.org 2026-12-07) instead of PGP_VERIFY, because
# the signing key is not in the build host's keyring.

SUBPROJECTS        += xdpyinfo
XDPYINFO_VERSION    := 1.4.0
DEB_XDPYINFO_V      ?= $(XDPYINFO_VERSION)+ios1
XDPYINFO_SHA256     := dc1de6e6e091ed46c4837b0ae9811e8182f7be0d2af638cab3e530ff081a48b6
XDPYINFO_TARBALL    := xdpyinfo-$(XDPYINFO_VERSION).tar.xz

xdpyinfo-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.x.org/releases/individual/app/$(XDPYINFO_TARBALL))
	if ! echo "$(XDPYINFO_SHA256)  $(BUILD_SOURCE)/$(XDPYINFO_TARBALL)" | sha256sum -c --status -; then \
		echo "ERROR: $(XDPYINFO_TARBALL) checksum mismatch, removing it for a refetch" >&2; \
		rm -f "$(BUILD_SOURCE)/$(XDPYINFO_TARBALL)"; \
		exit 1; \
	fi
	$(call EXTRACT_TAR,$(XDPYINFO_TARBALL),xdpyinfo-$(XDPYINFO_VERSION),xdpyinfo)

ifneq ($(wildcard $(BUILD_WORK)/xdpyinfo/.build_complete),)
xdpyinfo:
	@echo "Using previously built xdpyinfo."
else
xdpyinfo: xdpyinfo-setup libx11 libxext libxtst libxxf86vm libxi libxrender libxcomposite libxinerama libxrandr libxcb xorgproto
	cd $(BUILD_WORK)/xdpyinfo && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS)
	+$(MAKE) -C $(BUILD_WORK)/xdpyinfo
	+$(MAKE) -C $(BUILD_WORK)/xdpyinfo install \
		DESTDIR=$(BUILD_STAGE)/xdpyinfo
	$(call AFTER_BUILD,copy)
endif

xdpyinfo-package: xdpyinfo-stage
	# xdpyinfo.mk Package Structure
	rm -rf $(BUILD_DIST)/xdpyinfo

	# xdpyinfo.mk Prep xdpyinfo
	cp -a $(BUILD_STAGE)/xdpyinfo $(BUILD_DIST)

	# xdpyinfo.mk Sign
	$(call SIGN,xdpyinfo,general.xml)

	# xdpyinfo.mk Make .debs
	$(call PACK,xdpyinfo,DEB_XDPYINFO_V)

	# xdpyinfo.mk Build cleanup
	rm -rf $(BUILD_DIST)/xdpyinfo

.PHONY: xdpyinfo xdpyinfo-package
