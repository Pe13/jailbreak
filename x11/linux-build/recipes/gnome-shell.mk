ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Two iOS accommodations (ports/gnome-shell/patches; the same tarball also serves the
# on-device native gir build). EDS and the calendar server are built (owner question 26,
# 2026-12-06; until +ios4 a no-EDS patch flavor removed them):
#   1. St/Shell/Shew/Gvc girs are cross-gated, generated on-device afterwards
#      (gir-build-mutter-ondevice.sh pattern; St/Shell build inside this tree).
#   2. D-Bus services' Exec=gjs path is $(prefix)/bin/gjs, not the host gjs meson finds.
# NetworkManager is on (+ios6): Quick Settings' network menu talks libnm (NM-1.0 typelib,
# gir1.2-nm-1.0) to xios-nm-bridge. Patch 0002 makes libnma (NMA4, not ported) optional
# and leaves the network agent out while the Shell typelib lacks NetworkAgent.
# gjs/mozjs/gobject-introspection are NOT make prereqs -- they were built on their own
# track and reconstructed into build_base from the out/ debs; listing them here would
# trigger a multi-hour rebuild.

SUBPROJECTS          += gnome-shell
GNOME-SHELL_MAJOR_V  := 46
GNOME-SHELL_VERSION  := $(GNOME-SHELL_MAJOR_V).0
DEB_GNOME-SHELL_V    ?= $(GNOME-SHELL_VERSION)+ios6

gnome-shell-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://download.gnome.org/sources/gnome-shell/$(GNOME-SHELL_MAJOR_V)/gnome-shell-$(GNOME-SHELL_VERSION).tar.xz)
	$(call EXTRACT_TAR,gnome-shell-$(GNOME-SHELL_VERSION).tar.xz,gnome-shell-$(GNOME-SHELL_VERSION),gnome-shell)
	$(call DO_PATCH,gnome-shell,gnome-shell,-p1)
	rm -rf $(BUILD_WORK)/gnome-shell/build && mkdir -p $(BUILD_WORK)/gnome-shell/build
	echo -e "[host_machine]\n \
	system = 'darwin'\n \
	cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'\n \
	cpu = '$(MEMO_ARCH)'\n \
	endian = 'little'\n \
	[properties]\n \
	root = '$(BUILD_BASE)'\n \
	needs_exe_wrapper = true\n \
	[built-in options]\n \
	prefix ='$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'\n \
	[binaries]\n \
	c = '$(CC)'\n \
	cpp = '$(CXX)'\n \
	pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'\n \
	gdbus-codegen = '$(BUILD_TOOLS)/gdbus-codegen'\n \
	exe_wrapper = '/bin/true'\n" > $(BUILD_WORK)/gnome-shell/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/gnome-shell/.build_complete),)
gnome-shell:
	@echo "Using previously built gnome-shell."
else
gnome-shell: gnome-shell-setup mutter gtk4 gtk+3.0 gdk-pixbuf gnome-desktop gjs \
		gsettings-desktop-schemas startup-notification at-spi2-core gcr polkit ibus \
		pulseaudio libxml2 evolution-data-server networkmanager libsecret
	cd $(BUILD_WORK)/gnome-shell/build && meson \
		--cross-file cross.txt \
		-Dnetworkmanager=true \
		-Dcamera_monitor=false \
		-Dsystemd=false \
		-Dextensions_tool=false \
		-Dextensions_app=false \
		-Dtests=false \
		-Dman=false \
		-Dgtk_doc=false \
		..
	+ninja -C $(BUILD_WORK)/gnome-shell/build
	+DESTDIR="$(BUILD_STAGE)/gnome-shell" ninja -C $(BUILD_WORK)/gnome-shell/build install
	# Like mutter/GTK4: if the build bundled the proxy-libintl, relink onto the libgtkintl
	# shim (the shared relink pass also covers the packed deb; this keeps the stage clean).
	for f in $$(find $(BUILD_STAGE)/gnome-shell/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
			$(BUILD_STAGE)/gnome-shell/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin -type f 2>/dev/null); do \
		$(I_N_T) -change @rpath/libintl.dylib @rpath/libgtkintl.dylib $$f 2>/dev/null || true; \
	done
	rm -f $(BUILD_STAGE)/gnome-shell/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libintl.dylib
	$(call AFTER_BUILD,copy)
endif

gnome-shell-package: gnome-shell-stage
	rm -rf $(BUILD_DIST)/gnome-shell
	mkdir -p $(BUILD_DIST)/gnome-shell$(MEMO_PREFIX)

	# Copy the CONTENTS of the staged prefix, not $(MEMO_PREFIX) itself -- that would drop
	# the leading `var/` from /var/jb, installing to /jb instead.
	cp -a $(BUILD_STAGE)/gnome-shell$(MEMO_PREFIX)/. $(BUILD_DIST)/gnome-shell$(MEMO_PREFIX)/
	rm -rf $(BUILD_DIST)/gnome-shell$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man \
		$(BUILD_DIST)/gnome-shell$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/doc

	# SIGN gives every Mach-O executable (bin/, libexec/) iosc-gl-ent.xml; dylibs are signed
	# plain. A second ldid pass over bin/ and libexec/ with the same file was removed (2026-12-05).
	$(call SIGN,gnome-shell,iosc-gl-ent.xml,,,nogeneral)
	$(call PACK,gnome-shell,DEB_GNOME-SHELL_V)
	rm -rf $(BUILD_DIST)/gnome-shell

.PHONY: gnome-shell gnome-shell-package
