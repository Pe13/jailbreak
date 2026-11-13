ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# The lightweight iosc desktop shell: status bar, dock, overview and wallpaper clients.
# Native version of apps/iosc-shell/build-panel.sh and package-shell.sh.

SUBPROJECTS        += iosc-shell
IOSC_SHELL_VERSION := 0.9.14
DEB_IOSC_SHELL_V   ?= $(IOSC_SHELL_VERSION)-8
IOSC_SHELL_SRC     := $(XIOS_X11_DIR)/apps/iosc-shell
IOSC_SHELL_WORK    := $(BUILD_WORK)/iosc-shell
IOSC_SHELL_BIN     := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/local/bin
# Link lines need the deployment target too, or ld64 stamps the SDK version as the minimum OS.
IOSC_SHELL_CFLAGS  := $(CFLAGS) -I$(IOSC_SHELL_WORK)/gen -I$(IOSC_SHELL_SRC) $(XIOS_ROOT_CFLAGS) -Wall -Wextra -std=gnu11
# The Procursus libc headers rename exec*() to ie_exec*(), and sd_launch() uses execl.
IOSC_SHELL_LIBS    := -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -framework CoreFoundation -L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -liosexec
IOSC_SHELL_PROTOS  := wlr-layer-shell-unstable-v1 wlr-foreign-toplevel-management-unstable-v1 wlr-screencopy-unstable-v1 xdg-shell

ifneq ($(wildcard $(BUILD_WORK)/iosc-shell/.build_complete),)
iosc-shell:
	@echo "Using previously built iosc-shell."
else
iosc-shell: wayland cairo pango gdk-pixbuf glib2.0 libgtkintl
	rm -rf $(BUILD_STAGE)/iosc-shell $(IOSC_SHELL_WORK)
	mkdir -p $(IOSC_SHELL_WORK)/gen $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN) \
		$(BUILD_STAGE)/iosc-shell/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/iosc-shell/icons \
		$(BUILD_STAGE)/iosc-shell/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/local/share/iosc-shell
	for p in $(IOSC_SHELL_PROTOS); do \
		$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner client-header $(IOSC_SHELL_SRC)/protocols/$$p.xml $(IOSC_SHELL_WORK)/gen/$$p-client-protocol.h; \
		$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner private-code $(IOSC_SHELL_SRC)/protocols/$$p.xml $(IOSC_SHELL_WORK)/gen/$$p-protocol.c; \
		$(CC) $(IOSC_SHELL_CFLAGS) $$($(BUILD_TOOLS)/cross-pkg-config --cflags wayland-client) -c $(IOSC_SHELL_WORK)/gen/$$p-protocol.c -o $(IOSC_SHELL_WORK)/gen/$$p.o; \
	done
	UI_CFLAGS="$$($(BUILD_TOOLS)/cross-pkg-config --cflags wayland-client cairo pangocairo gdk-pixbuf-2.0)"; \
	UI_LIBS="$$($(BUILD_TOOLS)/cross-pkg-config --libs wayland-client cairo pangocairo gdk-pixbuf-2.0)"; \
	G=$(IOSC_SHELL_WORK)/gen; \
	PROTO="$$G/wlr-layer-shell-unstable-v1.o $$G/wlr-foreign-toplevel-management-unstable-v1.o $$G/wlr-screencopy-unstable-v1.o $$G/xdg-shell.o"; \
	$(CC) $(IOSC_SHELL_CFLAGS) $$UI_CFLAGS -c $(IOSC_SHELL_SRC)/iosc-shell.c -o $$G/iosc-shell.o && \
	$(CC) $(CFLAGS) $$G/iosc-shell.o $$PROTO $$UI_LIBS $(IOSC_SHELL_LIBS) -o $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/ioscbar && \
	$(CC) $(IOSC_SHELL_CFLAGS) $$UI_CFLAGS -c $(IOSC_SHELL_SRC)/ioscoverview.c -o $$G/ioscoverview.o && \
	$(CC) $(CFLAGS) $$G/ioscoverview.o $$PROTO $$UI_LIBS $(IOSC_SHELL_LIBS) -o $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/ioscoverview && \
	$(CC) $(IOSC_SHELL_CFLAGS) $$UI_CFLAGS -c $(IOSC_SHELL_SRC)/ioscbg.c -o $$G/ioscbg.o && \
	$(CC) $(CFLAGS) $$G/ioscbg.o $$G/wlr-layer-shell-unstable-v1.o $$G/xdg-shell.o $$UI_LIBS $(IOSC_SHELL_LIBS) -framework CoreGraphics -framework ImageIO -o $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/ioscbg
	cp $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/ioscbar $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/ioscdock
	# The device has libintl.8.dylib, not the unversioned name the link records.
	for b in ioscbar ioscdock ioscoverview ioscbg; do \
		$(I_N_T) -change @rpath/libintl.dylib @rpath/libintl.8.dylib $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/$$b 2>/dev/null || true; \
	done
	install -m 0755 $(IOSC_SHELL_SRC)/run-shell.sh $(BUILD_STAGE)/iosc-shell/$(IOSC_SHELL_BIN)/run-shell.sh
	install -m 0644 $(IOSC_SHELL_SRC)/panel-ent.xml $(BUILD_STAGE)/iosc-shell/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/local/share/iosc-shell/panel-ent.xml
	touch $(BUILD_WORK)/iosc-shell/.build_complete
endif

iosc-shell-package: iosc-shell-stage
	rm -rf $(BUILD_DIST)/iosc-shell
	mkdir -p $(BUILD_DIST)/iosc-shell
	cp -a $(BUILD_STAGE)/iosc-shell/. $(BUILD_DIST)/iosc-shell/
	for b in ioscbar ioscdock ioscoverview ioscbg; do \
		ldid -S$(IOSC_SHELL_SRC)/panel-ent.xml $(BUILD_DIST)/iosc-shell/$(IOSC_SHELL_BIN)/$$b; \
	done
	$(call PACK,iosc-shell,DEB_IOSC_SHELL_V)
	rm -rf $(BUILD_DIST)/iosc-shell

.PHONY: iosc-shell iosc-shell-package
