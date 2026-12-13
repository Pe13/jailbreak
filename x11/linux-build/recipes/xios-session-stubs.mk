ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# iOS-backed freedesktop D-Bus services for the GNOME session. The compile steps stay in
# wayland/build-session-stubs.sh and build-sysintd.sh; the rest of the payload is packages/xios-session-stubs.

SUBPROJECTS               += xios-session-stubs
XIOS_SESSION_STUBS_VERSION := 0.2.14
DEB_XIOS_SESSION_STUBS_V   ?= $(XIOS_SESSION_STUBS_VERSION)+ios15
XIOS_SESSION_STUBS_OUT     := $(BUILD_WORK)/xios-session-stubs/out
XIOS_SESSION_STUBS_LIBEXEC := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec

ifneq ($(wildcard $(BUILD_WORK)/xios-session-stubs/.build_complete),)
xios-session-stubs:
	@echo "Using previously built xios-session-stubs."
else
xios-session-stubs: glib2.0 libgtkintl
	rm -rf $(BUILD_STAGE)/xios-session-stubs $(XIOS_SESSION_STUBS_OUT)
	mkdir -p $(XIOS_SESSION_STUBS_OUT) $(BUILD_STAGE)/xios-session-stubs/$(MEMO_PREFIX)
	XIOS_STUBS_PROCURSUS=$(BUILD_ROOT) XIOS_STUBS_SRC=$(XIOS_X11_DIR)/wayland XIOS_STUBS_OUT=$(XIOS_SESSION_STUBS_OUT) \
		bash $(XIOS_X11_DIR)/wayland/build-session-stubs.sh
	XIOS_SYSINTD_OUT=$(XIOS_SESSION_STUBS_OUT) bash $(XIOS_X11_DIR)/wayland/build-sysintd.sh
	cp -a $(XIOS_X11_DIR)/packages/xios-session-stubs/var/jb/. $(BUILD_STAGE)/xios-session-stubs/$(MEMO_PREFIX)/
	for b in xios-login1-stub xios-polkit-stub xios-accounts-stub xios-setsid xios-gnome-session-client xios-bluez-stub xios-nm-bridge xios-sysintd; do \
		install -m 0755 $(XIOS_SESSION_STUBS_OUT)/$$b $(BUILD_STAGE)/xios-session-stubs/$(XIOS_SESSION_STUBS_LIBEXEC)/$$b; \
	done
	chmod 0755 $(BUILD_STAGE)/xios-session-stubs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/* $(BUILD_STAGE)/xios-session-stubs/$(XIOS_SESSION_STUBS_LIBEXEC)/*
	touch $(BUILD_WORK)/xios-session-stubs/.build_complete
endif

xios-session-stubs-package: xios-session-stubs-stage
	rm -rf $(BUILD_DIST)/xios-session-stubs
	mkdir -p $(BUILD_DIST)/xios-session-stubs
	cp -a $(BUILD_STAGE)/xios-session-stubs/. $(BUILD_DIST)/xios-session-stubs/
	# Plain daemons get an ad-hoc signature. The bluez stub needs com.apple.bluetooth.system.
	for b in xios-login1-stub xios-polkit-stub xios-accounts-stub xios-setsid xios-gnome-session-client xios-sysintd; do \
		ldid -S $(BUILD_DIST)/xios-session-stubs/$(XIOS_SESSION_STUBS_LIBEXEC)/$$b; \
	done
	ldid -S$(XIOS_X11_DIR)/wayland/xios-bluez-ent.xml $(BUILD_DIST)/xios-session-stubs/$(XIOS_SESSION_STUBS_LIBEXEC)/xios-bluez-stub
	# The NetworkManager bridge needs com.apple.wifi.manager-access (MobileWiFi), nothing else.
	ldid -S$(XIOS_X11_DIR)/wayland/xios-nm-bridge-ent.xml $(BUILD_DIST)/xios-session-stubs/$(XIOS_SESSION_STUBS_LIBEXEC)/xios-nm-bridge
	$(call PACK,xios-session-stubs,DEB_XIOS_SESSION_STUBS_V)
	rm -rf $(BUILD_DIST)/xios-session-stubs

.PHONY: xios-session-stubs xios-session-stubs-package
