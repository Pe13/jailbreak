ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Desktop OpenGL on Metal for X11 programs: libGL.1.dylib (GLX 1.4 and every gl* function) on
# WineMetalGL's core (winemetalgl.mk), and libxios-metal, which shows Metal frames in X11 and
# Wayland windows.
#   - Beside Mesa in lib/metalgl/, with Mesa's library name, for `metalgl <program>`. gl4es.mk's default
#     libGL also uses it, for programs that ask for OpenGL above 2.1.
#   - The libraries look for each other beside themselves (@loader_path), so gl4es.mk's libGL can
#     load them without DYLD_LIBRARY_PATH.
#   - The program must be signed with the GPU entitlements (iosc-gpu-client-ent.xml).
#   - libxios-metal (x11/wayland/xios_metal_layer.m) is for any program with a Metal renderer that
#     wants a CAMetalLayer; its header says how.
#   - The gl* functions are generated from the core's own list, so they follow its version.
#   - x11/wayland/xios-metal-smoke.m tests libxios-metal alone; it is not installed.

SUBPROJECTS      += metalgl
METALGL_VERSION  := 1.0
DEB_METALGL_V    ?= $(METALGL_VERSION)+ios2
METALGL_WORK      = $(BUILD_WORK)/metalgl
METALGL_DEST      = $(BUILD_STAGE)/metalgl$(MEMO_PREFIX)
METALGL_CC        = $(CC) $(CFLAGS) -I$(METALGL_WORK) -I$(XIOS_X11_DIR)/wayland -I$(XIOS_X11_DIR)/apps/shared -I$(BUILD_BASE)$(MEMO_PREFIX)/include

ifneq ($(wildcard $(BUILD_WORK)/metalgl/.build_complete),)
metalgl:
	@echo "Using previously built metalgl."
else
metalgl: setup winemetalgl wayland libx11 libxcb mesa
	mkdir -p $(METALGL_WORK) $(METALGL_DEST)/{include,lib/metalgl} $(METALGL_DEST)$(MEMO_SUB_PREFIX)/bin
	$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner client-header \
		$(XIOS_X11_DIR)/wayland/iosc-iosurface.xml $(METALGL_WORK)/iosc-iosurface-client-protocol.h
	$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner private-code \
		$(XIOS_X11_DIR)/wayland/iosc-iosurface.xml $(METALGL_WORK)/iosc-iosurface-protocol.c
	$(METALGL_CC) -fno-objc-arc -c $(XIOS_X11_DIR)/apps/shared/XiosMetalEventBroker.m -o $(METALGL_WORK)/broker.o
	$(METALGL_CC) -fobjc-arc -dynamiclib -install_name $(MEMO_PREFIX)/lib/metalgl/libxios-metal.dylib \
		$(XIOS_X11_DIR)/wayland/xios_metal_layer.m $(METALGL_WORK)/iosc-iosurface-protocol.c $(METALGL_WORK)/broker.o \
		$(LDFLAGS) -Wl,-rpath,@loader_path -lwayland-client -lxcb -lxcb-present \
		-framework Foundation -framework Metal -framework QuartzCore -framework IOSurface -framework CoreFoundation \
		-o $(METALGL_DEST)/lib/metalgl/libxios-metal.dylib
	python3 $(XIOS_X11_DIR)/ports/winemetalgl/glx/gen-stubs.py \
		$(BUILD_WORK)/winemetalgl/xios-build/generated/gl_commands.gen.json $(METALGL_WORK)/stubs.S
	$(METALGL_CC) -fvisibility=hidden -dynamiclib -install_name $(MEMO_PREFIX)/lib/metalgl/libGL.1.dylib \
		-compatibility_version 1 -current_version 1 \
		$(XIOS_X11_DIR)/ports/winemetalgl/glx/glx.c $(METALGL_WORK)/stubs.S \
		$(METALGL_DEST)/lib/metalgl/libxios-metal.dylib $(BUILD_BASE)$(MEMO_PREFIX)/lib/metalgl/libwinemetalgl.dylib \
		$(LDFLAGS) -Wl,-rpath,@loader_path -lX11 -lX11-xcb -lxcb -lxcb-present \
		-o $(METALGL_DEST)/lib/metalgl/libGL.1.dylib
	cp -a $(XIOS_X11_DIR)/wayland/xios_metal_layer.h $(METALGL_DEST)/include/
	printf '%s\n' '#!/bin/sh' \
		'# Run an X11 OpenGL program with desktop OpenGL on Metal instead of Mesa.' \
		'# The program must be signed with the GPU entitlements (iosc-gpu-client-ent.xml).' \
		'[ $$# -gt 0 ] || { echo "usage: metalgl <program> [args...]" >&2; exit 2; }' \
		'DYLD_LIBRARY_PATH=$(MEMO_PREFIX)/lib/metalgl$${DYLD_LIBRARY_PATH:+:$$DYLD_LIBRARY_PATH}' \
		'export DYLD_LIBRARY_PATH' \
		'exec "$$@"' > $(METALGL_DEST)$(MEMO_SUB_PREFIX)/bin/metalgl
	chmod 755 $(METALGL_DEST)$(MEMO_SUB_PREFIX)/bin/metalgl
	$(call AFTER_BUILD,copy)
endif

metalgl-package: metalgl-stage
	# metalgl.mk Package Structure
	mkdir -p $(BUILD_DIST)/metalgl
	cp -a $(BUILD_STAGE)/metalgl/. $(BUILD_DIST)/metalgl/

	# metalgl.mk Sign (no entitlements: the program that uses the GPU carries them)
	$(LDID) -S $(BUILD_DIST)/metalgl$(MEMO_PREFIX)/lib/metalgl/libGL.1.dylib
	$(LDID) -S $(BUILD_DIST)/metalgl$(MEMO_PREFIX)/lib/metalgl/libxios-metal.dylib

	# metalgl.mk Make .debs
	$(call PACK,metalgl,DEB_METALGL_V)

.PHONY: metalgl metalgl-package
