ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# gl4es for the Xios X11 desktop (ROADMAP R25, step 2): an OpenGL 2.1 libGL that turns
# desktop GL into GLES 2 on ANGLE (Metal), for X11 GL programs under the iosc desktop's
# Xwayland. ANGLE can't make X11 window surfaces, so frames go through gl4es's PBuffer
# mode (LIBGL_FB=3, the default here). From the PBuffer, a window's frame goes to
# Xwayland on the GPU: blitted into an IOSurface, handed over with Xwayland's
# XIOS-IOSURFACE extension and shown with Present (patch 0003, xios/); with an X server
# that lacks it, or LIBGL_XIOS=0, LIBGL_FB=3's glReadPixels and XPutImage.
#   - Upstream ptitSeb/gl4es (active; PojavLauncher/Amethyst's forks are 2021 upstream plus
#     Minecraft shader tweaks, and their iOS builds have no GLX). Pinned commit, no
#     release since v1.1.6 (2024).
#   - It is the default for X11 programs (owner, 2026-12-24): lib/libGL.1.dylib is ours
#     (ports/gl4es/dispatch) and passes every call to gl4es, to WineMetalGL when the
#     program asks for OpenGL above 2.1, or to Mesa when it can't use the GPU. Mesa's own
#     libGL is diverted to lib/mesa/ (preinst) and comes back when the package is removed.
#     XIOS_GL=gl4es|metalgl|mesa, or the commands of those names, choose by hand.
#   - A program can reach ANGLE only when it is signed with iosc-gpu-client-ent.xml
#     (guide 8.72); with general.xml it gets Mesa.
#   - EGL is the iosc shim (lib/angle/libEGL.dylib, which caches the one Metal display a
#     process may have), GLES 2 is ANGLE's libGLESv2; both from the `angle` package.
#   - Upstream's DEFAULT_FB option defines a macro the code never reads (it reads
#     LIBGL_FB), so the default is passed as -DLIBGL_FB=3.

SUBPROJECTS     += gl4es
GL4ES_COMMIT    := 8b1a3da5d2331d0f88b70be25963182d46eed857
GL4ES_VERSION   := 1.1.6+git20261111.$(shell echo $(GL4ES_COMMIT) | cut -c1-7)
DEB_GL4ES_V     ?= $(GL4ES_VERSION)+ios8
GL4ES_PREFIX    := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

gl4es-setup: setup
	$(call GITHUB_ARCHIVE,ptitSeb,gl4es,$(GL4ES_COMMIT),$(GL4ES_COMMIT))
	$(call EXTRACT_TAR,gl4es-$(GL4ES_COMMIT).tar.gz,gl4es-$(GL4ES_COMMIT),gl4es)
	$(call DO_PATCH,gl4es,gl4es,-p1)
	# The XIOS-IOSURFACE presenter (patch 0003) and the Metal fence sources it
	# shares with Xwayland and iosc.
	mkdir -p $(BUILD_WORK)/gl4es/src/glx/xios
	cp -v $(XIOS_X11_DIR)/ports/gl4es/xios/* $(BUILD_WORK)/gl4es/src/glx/xios/
	cp -v $(XIOS_X11_DIR)/wayland/xios_metal_sync.{m,h} $(BUILD_WORK)/gl4es/src/glx/xios/
	cp -v $(XIOS_X11_DIR)/apps/shared/{XiosMetalEventBroker.m,XiosMetalEventBroker.h,XiosProtocol.h,XiosIOSurfaceProto.h} \
		$(BUILD_WORK)/gl4es/src/glx/xios/

ifneq ($(wildcard $(BUILD_WORK)/gl4es/.build_complete),)
gl4es:
	@echo "Using previously built gl4es."
else
gl4es: gl4es-setup libx11 libxcb mesa metalgl
	rm -rf $(BUILD_WORK)/gl4es/build
	cd $(BUILD_WORK)/gl4es && cmake -B build -G Ninja \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_C_FLAGS="$(CFLAGS) -DLIBGL_FB=3" \
		-DCMAKE_OBJC_COMPILER="$(CC)" \
		-DCMAKE_OBJC_FLAGS="$(CFLAGS)" \
		-DXIOS_X11=ON \
		-DNO_GBM=ON \
		-DDEFAULT_ES=2 \
		-DDEFAULT_EGL=$(MEMO_PREFIX)/lib/angle/libEGL.dylib \
		-DDEFAULT_GLES=$(MEMO_PREFIX)/lib/angle/libGLESv2.dylib
	+ninja -C $(BUILD_WORK)/gl4es/build
	# Patch 0001 built the GLX sources.
	llvm-nm -gU $(BUILD_WORK)/gl4es/lib/libGL.1.dylib | grep -q ' _glXSwapBuffers$$'
	rm -rf $(BUILD_STAGE)/gl4es
	mkdir -p $(BUILD_STAGE)/gl4es$(GL4ES_PREFIX)/{bin,lib/{gl4es,mesa}}
	cp -a $(BUILD_WORK)/gl4es/lib/libGL.1.dylib $(BUILD_STAGE)/gl4es$(GL4ES_PREFIX)/lib/gl4es/
	# The default libGL. Its entry points are the ones the three libraries export.
	for l in $(BUILD_WORK)/gl4es/lib $(BUILD_BASE)$(GL4ES_PREFIX)/lib $(BUILD_BASE)$(MEMO_PREFIX)/lib/metalgl; do \
		llvm-nm -gUj $$l/libGL.1.dylib || exit 1; \
	done > $(BUILD_WORK)/gl4es/build/exports
	python3 $(XIOS_X11_DIR)/ports/gl4es/dispatch/gen-stubs.py $(BUILD_BASE)$(GL4ES_PREFIX)/include/GL/glext.h \
		$(BUILD_WORK)/gl4es/build/stubs.S $(BUILD_WORK)/gl4es/build/exports
	$(CC) $(CFLAGS) -fvisibility=hidden -DPREFIX='"$(MEMO_PREFIX)"' -dynamiclib -install_name @rpath/libGL.1.dylib \
		-compatibility_version 1 -current_version 1 \
		$(XIOS_X11_DIR)/ports/gl4es/dispatch/dispatch.c $(BUILD_WORK)/gl4es/build/stubs.S $(LDFLAGS) -lX11 \
		-o $(BUILD_STAGE)/gl4es$(GL4ES_PREFIX)/lib/libGL.1.dylib
	for l in gl4es mesa; do \
		printf '%s\n' '#!/bin/sh' "# Run an X11 OpenGL program with $$l, whatever the default libGL would choose." \
			"[ \$$# -gt 0 ] || { echo \"usage: $$l <program> [args...]\" >&2; exit 2; }" \
			"XIOS_GL=$$l exec \"\$$@\"" > $(BUILD_STAGE)/gl4es$(GL4ES_PREFIX)/bin/$$l; \
		chmod 755 $(BUILD_STAGE)/gl4es$(GL4ES_PREFIX)/bin/$$l; \
	done
	$(call AFTER_BUILD)
endif

gl4es-package: gl4es
	# gl4es.mk Package Structure
	rm -rf $(BUILD_DIST)/gl4es
	cp -a $(BUILD_STAGE)/gl4es $(BUILD_DIST)/gl4es

	# gl4es.mk Sign
	$(call SIGN,gl4es,general.xml)

	# gl4es.mk Make .debs
	$(call PACK,gl4es,DEB_GL4ES_V)

	# gl4es.mk Build cleanup
	rm -rf $(BUILD_DIST)/gl4es

.PHONY: gl4es gl4es-package
