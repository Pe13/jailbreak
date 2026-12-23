ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Xwayland (X11-on-Wayland) for rootless iOS, GPU-accelerated via ANGLE-Metal.
#
# 24.1 removed the pluggable `struct xwl_egl_backend` vtable (and EGLStream):
# xwayland-glamor.c is hard-wired to gbm/dma-buf. We therefore build with no
# gbm, which selects `build_iosurface` (ports/xwayland/patches/0003), and
# compile recipes/build_info/xwayland-glamor-iosurface.c in place of
# xwayland-glamor.c + xwayland-glamor-gbm.c. That file re-implements the glamor
# entry points on ANGLE-Metal + IOSurface; buffers reach the compositor over
# the iosc_iosurface protocol. Bumping to a newer 24.1.x is a drop-in unless
# upstream touches the hw/xwayland glamor/window-buffer hooks again; a bump to
# 25/26 needs the file re-audited against that tree's glamor.c/gbm.c.
#
# No client DRI on iOS: GLX programs on Mesa stay on llvmpipe. GPU X clients
# (gl4es on ANGLE) render into IOSurfaces and hand them over with the
# XIOS-IOSURFACE extension (xwayland-xios-iosurface.c, patch 0006), the
# iOS stand-in for DRI3; they are shown with the standard Present.

SUBPROJECTS      += xwayland
XWAYLAND_VERSION := 24.1.14
DEB_XWAYLAND_V   ?= $(XWAYLAND_VERSION)+ios12

# libdrm is a links-only build shim: xwayland-window.h
# includes <xf86drm.h> unconditionally (xwl_window / xwl_dmabuf_feedback carry
# drmDevice* fields) and drm-lease/dmabuf.c link its stubs, but the DRM code
# path stays inert on iOS.

xwayland-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://xorg.freedesktop.org/archive/individual/xserver/xwayland-$(XWAYLAND_VERSION).tar.xz)
	$(call EXTRACT_TAR,xwayland-$(XWAYLAND_VERSION).tar.xz,xwayland-$(XWAYLAND_VERSION),xwayland)
	# iOS/ANGLE source edits: rootless popen shell, the IOSurface backend
	# selection in meson, and the presentation-fence hook.
	$(call DO_PATCH,xwayland,xwayland,-p1)
	# Local backend implementation and private iosc protocol XML are build
	# inputs, not upstream source patches.
	cp -v $(BUILD_INFO)/xwayland-glamor-iosurface.c $(BUILD_WORK)/xwayland/hw/xwayland/
	# XIOS-IOSURFACE (patch 0006): GPU X clients' IOSurfaces shown with Present.
	cp -v $(BUILD_INFO)/xwayland-xios-iosurface.c $(BUILD_WORK)/xwayland/hw/xwayland/
	cp -v $(XIOS_X11_DIR)/apps/shared/XiosIOSurfaceProto.h $(BUILD_WORK)/xwayland/hw/xwayland/
	cp -v $(XIOS_X11_DIR)/wayland/iosc-iosurface.xml $(BUILD_WORK)/xwayland/hw/xwayland/
	cp -v $(XIOS_X11_DIR)/wayland/xios_metal_sync.{m,h} $(BUILD_WORK)/xwayland/hw/xwayland/
	cp -v $(XIOS_X11_DIR)/apps/shared/XiosMetalEventBroker.{m,h} $(BUILD_WORK)/xwayland/hw/xwayland/
	cp -v $(XIOS_X11_DIR)/apps/shared/XiosProtocol.h $(BUILD_WORK)/xwayland/hw/xwayland/
	mkdir -p $(BUILD_WORK)/xwayland/build
	echo -e "[host_machine]\n \
	system = 'darwin'\n \
	cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'\n \
	cpu = '$(MEMO_ARCH)'\n \
	endian = 'little'\n \
	[properties]\n \
	needs_exe_wrapper = true\n \
	[built-in options]\n \
	prefix ='$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'\n \
	[binaries]\n \
	c = '$(CC)'\n \
	cpp = '$(CXX)'\n \
	objc = '$(CC)'\n \
	pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'\n" > $(BUILD_WORK)/xwayland/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/xwayland/.build_complete),)
xwayland:
	@echo "Using previously built xwayland."
else
xwayland: xwayland-setup xios-egl-shim libpixman xorgproto xtrans libxkbfile libxfont2 libfontenc \
          font-util libxkbcommon libxcvt libxshmfence libdrm libepoxy wayland wayland-protocols
	# hw/xwayland asks for dependency('wayland-scanner', native: true). A
	# native file points pkg-config at the version-matched scanner the
	# `wayland` build left in WAYLAND_NATIVE_ROOT (as wayland-protocols.mk
	# does), so the protocol code matches the target libwayland, not the
	# host's newer scanner.
	#
	# glamor needs libdrm.pc + epoxy.pc unconditionally (libdrm is the
	# links-only shim). dri3/xshmfence off (no client GPU on iOS). ObjC is
	# enabled for the IOSurface/CoreFoundation calls in the backend. The
	# three -D...=false flags below each avoid a hard meson error() on iOS:
	#   xdmcp     -> dependency('xdmcp') is required; we don't build libXdmcp, and
	#                Xwayland never needs XDMCP (its connection comes from Wayland).
	#                Disabling it also auto-disables xdm-auth-1.
	#   secure-rpc-> os/meson.build errors "neither libtirpc or libc RPC"; Darwin
	#                has no Sun RPC. Xwayland doesn't need secure RPC auth.
	#   sha1=CommonCrypto -> deterministic zero-dep iOS SHA1 (CC_SHA1_Init in
	#                libSystem); 'auto' would also land here but pin it. Avoids the
	#                libmd dep the old xorg-server recipe used.
	# xcsecurity stays default-off, so the X-ACE error() gate never triggers.
	#   glx=false -> drops the required 'dri' pkg-config dep (include/meson.build
	#                gates it on build_glx). iOS has no client-side DRI drivers, so
	#                GLX apps stay software regardless. GLX-on-EGL (needs a mesa
	#                dri.pc) is a X1 follow-up; not needed for xterm/hitori/fluxbox.
	# ANGLE's lib directory first (guide 8.45): -lGLESv2 otherwise finds Mesa's
	# usr/lib/libGLESv2 (@rpath/libGLESv2.2.dylib), which isn't installed with ANGLE.
	cd $(BUILD_WORK)/xwayland/build && \
		printf "[binaries]\npkgconfig = 'pkg-config'\n[built-in options]\npkg_config_path = ['$(WAYLAND_NATIVE_ROOT)/lib/pkgconfig']\n" > native.txt && \
		PATH="$(WAYLAND_NATIVE_ROOT)/bin:$$PATH" \
		OBJC="$(CC)" LDFLAGS="-L$(BUILD_BASE)$(MEMO_PREFIX)/lib/angle $(LDFLAGS)" meson \
		--cross-file cross.txt \
		--native-file native.txt \
		-Dglamor=true \
		-Ddri3=false \
		-Dxvfb=false \
		-Dxwayland_ei=false \
		-Dglx=false \
		-Ddtrace=false \
		-Dlibunwind=false \
		-Dxdmcp=false \
		-Dsecure-rpc=false \
		-Dsha1=CommonCrypto \
		-Dxkb_dir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/X11/xkb \
		-Dxkb_output_dir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/var/lib/xkb \
		--prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX) \
		--libexecdir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec \
		..
	+PATH="$(WAYLAND_NATIVE_ROOT)/bin:$$PATH" ninja -C $(BUILD_WORK)/xwayland/build
	+DESTDIR="$(BUILD_STAGE)/xwayland" ninja -C $(BUILD_WORK)/xwayland/build install
	$(call AFTER_BUILD,copy)
endif

xwayland-package: xwayland-stage
	# One deb: the Xwayland server binary (+ Xwayland.desktop / man). No
	# -dev split (nothing links against it).
	rm -rf $(BUILD_DIST)/xwayland
	mkdir -p $(BUILD_DIST)/xwayland/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

	cp -a $(BUILD_STAGE)/xwayland/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Xwayland \
		$(BUILD_DIST)/xwayland/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	if [ -d "$(BUILD_STAGE)/xwayland/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share" ]; then \
		cp -a $(BUILD_STAGE)/xwayland/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share \
			$(BUILD_DIST)/xwayland/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX); \
	fi

	# `nogeneral` is LOAD-BEARING: it skips the default general.xml merge,
	# which sets com.apple.private.security.no-container=true and would kill
	# Metal (MTLCreateSystemDefaultDevice -> nil). xwayland-ent.xml already
	# carries skip-library-validation + can-allow-non-platform + IOKit +
	# file exceptions on its own. See [[fakesigned-metal-gpu-entitlement]].
	$(call SIGN,xwayland,xwayland-ent.xml,,,nogeneral)
	$(call PACK,xwayland,DEB_XWAYLAND_V)

	rm -rf $(BUILD_DIST)/xwayland

.PHONY: xwayland xwayland-package
