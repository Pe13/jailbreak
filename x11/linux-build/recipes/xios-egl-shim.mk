ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Rebuild the iosc libEGL shim (x11/wayland/iosc_egl_shim.c) and repack the prebuilt ANGLE deb with it.
#
# ANGLE itself needs Apple's Metal shader compiler and stays the prebuilt deb that
# procursus-common-edits.py setup_angle() fetches. Its libEGL.dylib is not ANGLE, though: it is this
# plain C shim, which forwards to the real driver at libEGL.angle.dylib, so it builds fine on Linux.
# The sync tool copies the shim's sources into build_fixes/xios-egl-shim/. It links ANGLE's
# libGLESv2 by full path because build_base/usr/lib has another libGLESv2 that -L would find first.

SUBPROJECTS          += xios-egl-shim
XIOS_EGL_SHIM_BASE_V := 2.1.0+git20260630.a32d31d+es3-16
DEB_XIOS_EGL_SHIM_V  ?= $(XIOS_EGL_SHIM_BASE_V)+xios6
XIOS_EGL_SHIM_SRC    := $(BUILD_FIXES)/xios-egl-shim
XIOS_EGL_SHIM_DEB    := $(BUILD_SOURCE)/angle_$(XIOS_EGL_SHIM_BASE_V)_iphoneos-arm64.deb

ifneq ($(wildcard $(BUILD_WORK)/xios-egl-shim/.build_complete),)
xios-egl-shim:
	@echo "Using previously built xios-egl-shim."
else
xios-egl-shim: wayland mesa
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
	rm -rf $(BUILD_DIST)/angle-repack
	dpkg-deb -R $(XIOS_EGL_SHIM_DEB) $(BUILD_DIST)/angle-repack
	cp -f $(BUILD_STAGE)/xios-egl-shim/$(MEMO_PREFIX)/lib/angle/libEGL.dylib \
		$(BUILD_DIST)/angle-repack/$(MEMO_PREFIX)/lib/angle/libEGL.dylib
	sed -i 's/^Version: .*/Version: $(DEB_XIOS_EGL_SHIM_V)/' $(BUILD_DIST)/angle-repack/DEBIAN/control
	# The shim links libwayland-client, which the prebuilt control does not declare.
	sed -i 's/^Depends: \(.*\)$$/Depends: \1, libwayland0/' $(BUILD_DIST)/angle-repack/DEBIAN/control
	# The libs carry no entitlements; the GPU-using process is what gets the GPU profile.
	for lib in libEGL.dylib libEGL.angle.dylib libGLESv2.dylib; do \
		$(LDID) -S $(BUILD_DIST)/angle-repack/$(MEMO_PREFIX)/lib/angle/$$lib; \
	done
	mkdir -p $(BUILD_DIST)/../xios-egl-shim
	dpkg-deb --root-owner-group -Zzstd -b $(BUILD_DIST)/angle-repack \
		$(BUILD_DIST)/../xios-egl-shim/angle_$(DEB_XIOS_EGL_SHIM_V)_iphoneos-arm64.deb
	rm -rf $(BUILD_DIST)/angle-repack

.PHONY: xios-egl-shim xios-egl-shim-package
