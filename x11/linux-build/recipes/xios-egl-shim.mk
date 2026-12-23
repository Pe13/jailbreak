ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# The iosc libEGL shim (x11/wayland/iosc_egl_shim.c), and the `angle` deb: ANGLE (angle.mk) with
# the shim as its libEGL.dylib. The shim is what gives Wayland programs EGL windows; it forwards
# everything else to ANGLE's own libEGL.angle.dylib beside it.
# The sync tool copies the shim's sources into build_fixes/xios-egl-shim/. It links ANGLE's
# libGLESv2 by full path because build_base/usr/lib has another libGLESv2 that -L would find first.

SUBPROJECTS          += xios-egl-shim
# es3-16: the revision of the prebuilt ANGLE deb this continues (up to +xios6), so apt upgrades from it.
DEB_XIOS_EGL_SHIM_V  ?= $(ANGLE_VERSION)+es3-16+xios2
XIOS_EGL_SHIM_SRC    := $(BUILD_FIXES)/xios-egl-shim
XIOS_EGL_SHIM_DIST    = $(BUILD_DIST)/angle/$(MEMO_PREFIX)

ifneq ($(wildcard $(BUILD_WORK)/xios-egl-shim/.build_complete),)
xios-egl-shim:
	@echo "Using previously built xios-egl-shim."
else
xios-egl-shim: angle wayland mesa
	mkdir -p $(BUILD_WORK)/xios-egl-shim $(BUILD_STAGE)/xios-egl-shim/$(MEMO_PREFIX)/lib/angle
	$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner client-header \
		$(XIOS_EGL_SHIM_SRC)/iosc-iosurface.xml $(BUILD_WORK)/xios-egl-shim/iosc-iosurface-client-protocol.h
	$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner private-code \
		$(XIOS_EGL_SHIM_SRC)/iosc-iosurface.xml $(BUILD_WORK)/xios-egl-shim/iosc-iosurface-protocol.c
	$(CC) $(CFLAGS) $(XIOS_ROOT_CFLAGS) -fblocks -I$(BUILD_WORK)/xios-egl-shim -I$(XIOS_EGL_SHIM_SRC) \
		-I$(BUILD_BASE)$(MEMO_PREFIX)/include \
		-dynamiclib -install_name $(MEMO_PREFIX)/lib/angle/libEGL.dylib \
		$(XIOS_EGL_SHIM_SRC)/iosc_egl_shim.c \
		$(XIOS_EGL_SHIM_SRC)/xios_metal_sync.m \
		$(XIOS_EGL_SHIM_SRC)/XiosMetalEventBroker.m \
		$(BUILD_WORK)/xios-egl-shim/iosc-iosurface-protocol.c \
		-L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -lwayland-client \
		$(BUILD_BASE)$(MEMO_PREFIX)/lib/angle/libGLESv2.dylib \
		-framework IOSurface -framework CoreFoundation -framework Foundation -framework Metal \
		-Wl,-rpath,$(MEMO_PREFIX)/lib/angle \
		-o $(BUILD_STAGE)/xios-egl-shim/$(MEMO_PREFIX)/lib/angle/libEGL.dylib
	$(call AFTER_BUILD,copy)
endif

xios-egl-shim-package: xios-egl-shim-stage
	# xios-egl-shim.mk Package Structure
	rm -rf $(BUILD_DIST)/angle
	mkdir -p $(XIOS_EGL_SHIM_DIST)/lib

	# xios-egl-shim.mk Prep angle
	cp -a $(BUILD_STAGE)/angle/$(MEMO_PREFIX)/include $(XIOS_EGL_SHIM_DIST)/
	cp -a $(BUILD_STAGE)/angle/$(MEMO_PREFIX)/lib/angle $(XIOS_EGL_SHIM_DIST)/lib/
	cp -a $(BUILD_STAGE)/xios-egl-shim/$(MEMO_PREFIX)/lib/angle/libEGL.dylib $(XIOS_EGL_SHIM_DIST)/lib/angle/
	for name in libEGL.2.dylib libEGL.so libEGL.so.1; do ln -sf libEGL.dylib $(XIOS_EGL_SHIM_DIST)/lib/angle/$$name; done

	# xios-egl-shim.mk Sign (no entitlements: the program that uses the GPU carries them)
	for lib in libEGL libEGL.angle libGLESv2; do $(LDID) -S $(XIOS_EGL_SHIM_DIST)/lib/angle/$$lib.dylib || exit 1; done

	# xios-egl-shim.mk Make .debs
	$(call PACK,angle,DEB_XIOS_EGL_SHIM_V)

	# xios-egl-shim.mk Build cleanup
	rm -rf $(BUILD_DIST)/angle

.PHONY: xios-egl-shim xios-egl-shim-package
