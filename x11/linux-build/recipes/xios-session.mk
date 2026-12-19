ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# The pick-a-desktop session launcher. Scripts, plus xios-user-shell for terminals. The script list mirrors
# session_manifest in x11/apps/iosc-desktop/session-files.sh, so change both together.

SUBPROJECTS          += xios-session
XIOS_SESSION_VERSION := 1.0.86
DEB_XIOS_SESSION_V   ?= $(XIOS_SESSION_VERSION)-58

ifneq ($(wildcard $(BUILD_WORK)/xios-session/.build_complete),)
xios-session:
	@echo "Using previously built xios-session."
else
xios-session:
	rm -rf $(BUILD_STAGE)/xios-session
	mkdir -p $(BUILD_WORK)/xios-session
	mkdir -p $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/usr/local/bin $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session
	for f in xios-session xios-status xios-start-a11y xios-ios-apps xios-tmp-link; do \
		install -m 0755 $(XIOS_X11_DIR)/apps/iosc-desktop/$$f $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/usr/local/bin/$$f; \
	done
	install -m 0755 $(XIOS_X11_DIR)/apps/iosc-desktop/xios-open-ios-app $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/xios-open-ios-app
	install -m 0644 $(XIOS_X11_DIR)/apps/iosc-desktop/xios-session-lib.sh $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/xios-session-lib.sh
	install -m 0755 $(XIOS_X11_DIR)/apps/iosc-desktop/xios-capability-profiles.sh $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/xios-capability-profiles.sh
	install -m 0755 $(XIOS_X11_DIR)/apps/iosc-shell/run-shell.sh $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/run-shell.sh
	install -m 0755 $(XIOS_X11_DIR)/wayland/run-kde-plasma.sh $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/run-kde-plasma.sh
	install -m 0755 $(XIOS_X11_DIR)/wayland/run-niri-session.sh $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/run-niri-session.sh
	$(CC) $(CFLAGS) -Wall -Wextra $(XIOS_X11_DIR)/apps/iosc-desktop/src/xios-user-shell.c $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-o $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/xios-user-shell
	$(CC) $(CFLAGS) -Wall -Wextra $(XIOS_X11_DIR)/apps/iosc-desktop/src/xios-passwords.c $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-o $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/usr/local/bin/xios-passwords
	$(CC) $(CFLAGS) -Wall -Wextra $(XIOS_ROOT_CFLAGS) $(XIOS_X11_DIR)/apps/iosc-desktop/src/xios-background-fps.c $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-o $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)/usr/local/bin/xios-background-fps
	mkdir -p $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications
	sed 's|@PREFIX@|$(MEMO_PREFIX)|' $(XIOS_X11_DIR)/apps/iosc-desktop/xios-passwords.desktop \
		> $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/xios-passwords.desktop
	sed 's|@PREFIX@|$(MEMO_PREFIX)|' $(XIOS_X11_DIR)/apps/iosc-desktop/xios-background-fps.desktop \
		> $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/xios-background-fps.desktop
	mkdir -p $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/glib-2.0/schemas
	printf '[org.gnome.Console]\nshell=[\x27$(MEMO_PREFIX)/libexec/xios-session/xios-user-shell\x27]\n' \
		> $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/glib-2.0/schemas/zz-xios-session-console.gschema.override
	printf "[org.gnome.shell]\nfavorite-apps=[\x27org.gnome.Nautilus.desktop\x27, \x27org.gnome.Console.desktop\x27, \x27org.gnome.TextEditor.desktop\x27, \x27org.gnome.Calculator.desktop\x27]\n" \
		> $(BUILD_STAGE)/xios-session/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/glib-2.0/schemas/zz-xios-session-favorites.gschema.override
	touch $(BUILD_WORK)/xios-session/.build_complete
endif

xios-session-package: xios-session-stage
	rm -rf $(BUILD_DIST)/xios-session
	mkdir -p $(BUILD_DIST)/xios-session
	cp -a $(BUILD_STAGE)/xios-session/. $(BUILD_DIST)/xios-session/
	ldid -S $(BUILD_DIST)/xios-session/$(MEMO_PREFIX)/libexec/xios-session/xios-user-shell
	ldid -S $(BUILD_DIST)/xios-session/$(MEMO_PREFIX)/usr/local/bin/xios-passwords
	ldid -S $(BUILD_DIST)/xios-session/$(MEMO_PREFIX)/usr/local/bin/xios-background-fps
	$(call PACK,xios-session,DEB_XIOS_SESSION_V)
	rm -rf $(BUILD_DIST)/xios-session

.PHONY: xios-session xios-session-package
