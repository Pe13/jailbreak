ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# The iosc Wayland compositor and its helpers. The compile steps stay in wayland/build-iosc.sh, which
# also builds test clients that are not shipped. The ship list mirrors wayland/package-iosc.sh.

SUBPROJECTS  += iosc
IOSC_VERSION := 0.9.54
DEB_IOSC_V   ?= $(IOSC_VERSION)-24
IOSC_OUT     := $(BUILD_WORK)/iosc/out
IOSC_LOCAL   := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/local

ifneq ($(wildcard $(BUILD_WORK)/iosc/.build_complete),)
iosc:
	@echo "Using previously built iosc."
else
iosc: xios-egl-shim wayland wayland-protocols libxkbcommon libxcb epoll-shim
	rm -rf $(BUILD_STAGE)/iosc $(IOSC_OUT)
	mkdir -p $(IOSC_OUT)
	IOSC_XBUILD_INNER=1 IOSC_X11=$(XIOS_X11_DIR) IOSC_WORK=$(BUILD_WORK)/iosc/gen-work IOSC_OUT=$(IOSC_OUT) IOSC_SYSROOT=$(BUILD_BASE) \
		PATH="$(BUILD_WORK)/wayland/native-root/bin:$$PATH" bash $(XIOS_X11_DIR)/wayland/build-iosc.sh
	mkdir -p $(BUILD_STAGE)/iosc/$(IOSC_LOCAL)/{bin,lib,libexec,share/iosc} \
		$(BUILD_STAGE)/iosc/$(MEMO_PREFIX)/Library/LaunchDaemons $(BUILD_STAGE)/iosc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications
	for b in iosc iosc-client iosc-input-test ios-inputd xios-clipboard-bridge; do \
		install -m 0755 $(IOSC_OUT)/$$b $(BUILD_STAGE)/iosc/$(IOSC_LOCAL)/bin/$$b; \
	done
	install -m 0755 $(IOSC_OUT)/xios-metal-event-broker $(BUILD_STAGE)/iosc/$(IOSC_LOCAL)/libexec/xios-metal-event-broker
	install -m 0755 $(IOSC_OUT)/libiosc_egl.dylib $(BUILD_STAGE)/iosc/$(IOSC_LOCAL)/lib/libiosc_egl.dylib
	install -m 0755 $(XIOS_X11_DIR)/wayland/run-iosc.sh $(XIOS_X11_DIR)/wayland/run-kgx.sh $(BUILD_STAGE)/iosc/$(IOSC_LOCAL)/bin/
	install -m 0644 $(XIOS_X11_DIR)/wayland/iosc-gl-ent.xml $(BUILD_STAGE)/iosc/$(IOSC_LOCAL)/share/iosc/iosc-gl-ent.xml
	install -m 0644 $(XIOS_X11_DIR)/wayland/com.max.xios.metal-event-broker.plist $(BUILD_STAGE)/iosc/$(MEMO_PREFIX)/Library/LaunchDaemons/
	printf '[Desktop Entry]\nType=Application\nName=Xios iOS keyboard bridge\nExec=$(IOSC_LOCAL)/bin/ios-inputd --proxy -s $(MEMO_PREFIX)/tmp/iosc-input.sock\nNoDisplay=true\nX-KDE-Wayland-VirtualKeyboard=true\n' \
		> $(BUILD_STAGE)/iosc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/ios-inputd.desktop
	touch $(BUILD_WORK)/iosc/.build_complete
endif

iosc-package: iosc-stage
	rm -rf $(BUILD_DIST)/iosc
	mkdir -p $(BUILD_DIST)/iosc
	cp -a $(BUILD_STAGE)/iosc/. $(BUILD_DIST)/iosc/
	# Only the compositor drives the GPU. A plain ldid here, not the adhoc $$(LDID), matches how it shipped.
	ldid -S$(XIOS_X11_DIR)/wayland/iosc-gl-ent.xml $(BUILD_DIST)/iosc/$(IOSC_LOCAL)/bin/iosc
	# The clipboard bridge reads the iOS pasteboard, so it gets the pasteboard entitlements.
	ldid -S$(XIOS_X11_DIR)/wayland/xios-clipboard-bridge-ent.xml $(BUILD_DIST)/iosc/$(IOSC_LOCAL)/bin/xios-clipboard-bridge
	for f in bin/iosc-client bin/iosc-input-test bin/ios-inputd libexec/xios-metal-event-broker lib/libiosc_egl.dylib; do \
		ldid -S $(BUILD_DIST)/iosc/$(IOSC_LOCAL)/$$f; \
	done
	$(call PACK,iosc,DEB_IOSC_V)
	rm -rf $(BUILD_DIST)/iosc

.PHONY: iosc iosc-package
