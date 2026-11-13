ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS    += gtk+3.0
GTK_MAJOR_V    := 3.24
GTK_VERSION    := $(GTK_MAJOR_V).52
DEB_LIBGTK_V   ?= $(GTK_VERSION)+ios2

gtk+3.0-setup: setup
	# download.gnome.org stops at 3.24.43; 3.24.44+ exist only as GitLab tag archives (meson
	# builds straight from them, no generated files needed). The top dir is gtk-<ver>, not gtk+-<ver>.
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://gitlab.gnome.org/GNOME/gtk/-/archive/$(GTK_VERSION)/gtk-$(GTK_VERSION).tar.gz)
	$(call EXTRACT_TAR,gtk-$(GTK_VERSION).tar.gz,gtk-$(GTK_VERSION),gtk+3.0)
	# GTK's meson force-sets `wayland_enabled = false` AND `x11_enabled = false` inside its
	# `if os_darwin` block, overriding our -D backend options, so a darwin cross-build (our
	# iOS target) would end up with no GDK backend. No-op both overrides (rewrite them to
	# self-assignments) so the multi-backend x11 + wayland build takes effect — GDK then
	# picks the backend at runtime via GDK_BACKEND. The iosc shell exports
	# GDK_BACKEND=wayland, so GTK3 apps run as native Wayland clients; the X11 backend stays
	# available as a fallback. The wayland deps (wayland-client/egl/cursor, wayland-protocols,
	# xkbcommon) + a host wayland-scanner + the linux/input-event-codes + sys/sysmacros shims
	# are staged by build-gtk.sh — the very same prerequisites GTK4's wayland backend uses.
	# (The win32 backend-off lines are neutralised too; harmless, we never target win32.)
	# Drop the AT-SPI accessibility bridge (atk-bridge-2.0): it would pull the whole
	# at-spi2 + D-Bus stack, which we don't have on iOS (and there's no a11y bus to
	# connect to at runtime). GTK apps run fine without it.
	$(call DO_PATCH,gtk+3.0,gtk+3.0,-p1)
	rm -rf $(BUILD_WORK)/gtk+3.0/build
	mkdir -p $(BUILD_WORK)/gtk+3.0/build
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
	gdbus-codegen = '$(BUILD_TOOLS)/gdbus-codegen'\n" > $(BUILD_WORK)/gtk+3.0/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/gtk+3.0/.build_complete),)
gtk+3.0:
	@echo "Using previously built gtk+3.0."
else
gtk+3.0: gtk+3.0-setup libgtkintl glib2.0 pango gdk-pixbuf atk cairo libepoxy fribidi libxcomposite libxkbcommon wayland \
		libx11 libxext libxrender libxi libxrandr libxcursor libxfixes \
		libxdamage libxinerama
	cd $(BUILD_WORK)/gtk+3.0/build && meson \
		--cross-file cross.txt \
		-Dx11_backend=true \
		-Dwayland_backend=true \
		-Dbroadway_backend=false \
		-Dquartz_backend=false \
		-Dprint_backends=file \
		-Dintrospection=false \
		-Dgtk_doc=false \
		-Dman=false \
		-Ddemos=false \
		-Dexamples=false \
		-Dtests=false \
		-Dinstalled_tests=false \
		-Dcolord=no \
		-Dxinerama=yes \
		-Dcloudproviders=false \
		-Dprofiler=false \
		..
	cd $(BUILD_WORK)/gtk+3.0/build; \
		DESTDIR="$(BUILD_STAGE)/gtk+3.0" meson install
	# GTK's meson links libgtk-3, libgdk-3 and the gtk-* tools against its bundled
	# proxy-libintl (@rpath/libintl.dylib), whose exports are renamed g_libintl_*. We
	# can't ship libintl.dylib (gettext owns that path), and the system libintl.8 only
	# has libintl_* (not g_libintl_*), so a bare redirect makes dyld abort at load
	# ("Symbol not found: _g_libintl_gettext"). We relink every GTK mach-o that imports
	# the proxy onto @rpath/libgtkintl.dylib — a shim from libgtkintl.mk that
	# reexports libintl.8 and re-adds the g_libintl_* names (see gtkintl_shim.c).
	# (install_name_tool -change rewrites the path string only; the shim need not exist
	# yet.) Then drop the unshippable proxy.
	for f in $$(find $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
			$(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin -type f 2>/dev/null); do \
		$(I_N_T) -change @rpath/libintl.dylib @rpath/libgtkintl.dylib $$f 2>/dev/null || true; \
	done
	rm -f $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libintl.dylib \
		$(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libintl.a \
		$(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/libintl.h
	$(call AFTER_BUILD,copy)
endif

gtk+3.0-package: gtk+3.0-stage
	# gtk+3.0.mk Package Structure
	rm -rf $(BUILD_DIST)/libgtk-3-0 $(BUILD_DIST)/libgtk-3-dev $(BUILD_DIST)/gtk-3-bin $(BUILD_DIST)/gtk-update-icon-cache
	mkdir -p $(BUILD_DIST)/libgtk-3-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib,share} \
		$(BUILD_DIST)/libgtk-3-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/gtk-3-bin/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX) \
		$(BUILD_DIST)/gtk-update-icon-cache/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

	# gtk+3.0.mk Prep libgtk-3-0 (runtime dylibs + loadable modules + data)
	cp -a $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*-3.0.dylib $(BUILD_DIST)/libgtk-3-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	if [ -d "$(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/gtk-3.0" ]; then \
		cp -a $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/gtk-3.0 $(BUILD_DIST)/libgtk-3-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib; \
	fi
	for d in gtk-3.0 themes icons glib-2.0 locale; do \
		if [ -d "$(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/$$d" ]; then \
			cp -a $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/$$d $(BUILD_DIST)/libgtk-3-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share; \
		fi; \
	done

	# gtk+3.0.mk Prep libgtk-3-dev (headers, symlinks, .pc)
	cp -a $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include $(BUILD_DIST)/libgtk-3-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/!(*-3.0.dylib|gtk-3.0) $(BUILD_DIST)/libgtk-3-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# gtk+3.0.mk Prep gtk-3-bin (tools)
	if [ -d "$(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin" ]; then \
		cp -a $(BUILD_STAGE)/gtk+3.0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/gtk-3-bin/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX); \
	fi
	# gtk+3.0.mk Prep gtk-update-icon-cache (its own package, so no desktop needs GTK3's tools for it)
	mv $(BUILD_DIST)/gtk-3-bin/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/gtk-update-icon-cache \
		$(BUILD_DIST)/gtk-update-icon-cache/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/

	# gtk+3.0.mk Sign
	$(call SIGN,libgtk-3-0,general.xml)
	$(call SIGN,gtk-3-bin,general.xml)
	$(call SIGN,gtk-update-icon-cache,general.xml)

	# gtk+3.0.mk Make .debs
	$(call PACK,libgtk-3-0,DEB_LIBGTK_V)
	$(call PACK,libgtk-3-dev,DEB_LIBGTK_V)
	$(call PACK,gtk-3-bin,DEB_LIBGTK_V)
	$(call PACK,gtk-update-icon-cache,DEB_LIBGTK_V)

	# gtk+3.0.mk Build cleanup
	rm -rf $(BUILD_DIST)/libgtk-3-0 $(BUILD_DIST)/libgtk-3-dev $(BUILD_DIST)/gtk-3-bin $(BUILD_DIST)/gtk-update-icon-cache

.PHONY: gtk+3.0 gtk+3.0-package
