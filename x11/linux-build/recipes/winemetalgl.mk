ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# WineMetalGL's core: desktop OpenGL (and OpenGL ES) on Metal, without ANGLE or Mesa.
#
# The name is upstream's; nothing here uses Wine. Only the core library is built, for iOS 16
# (patch 0001: what works there, and why contexts stop at OpenGL 4.1). It exports a small C
# interface (winemetalgl/driver.h) and hands out GL functions by name; it has no GLX or EGL.
#
# clang 21 and the 27.2 SDK (ios-clang), because the source names newer Metal types; the
# deployment target is 16.0. The shaders it uses itself are MSL source, compiled on the device.
# A program that uses it must be signed with the GPU entitlements (iosc-gpu-client-ent.xml).
# LGPL-3.0-or-later: a program under GPL-2.0-only can't be shipped linked to it.

SUBPROJECTS         += winemetalgl
WINEMETALGL_COMMIT  := cc5676b8ebc1062f92c34fc1b6b98c91f5d209ec
WINEMETALGL_VERSION := 4.9.1+git20261222.$(shell echo $(WINEMETALGL_COMMIT) | cut -c1-7)
DEB_WINEMETALGL_V   ?= $(WINEMETALGL_VERSION)+ios1
WINEMETALGL_DEST    := $(BUILD_STAGE)/winemetalgl$(MEMO_PREFIX)

winemetalgl-setup: setup
	$(call GITHUB_ARCHIVE,metalsharp,WineMetalGL,$(WINEMETALGL_COMMIT),$(WINEMETALGL_COMMIT))
	$(call EXTRACT_TAR,WineMetalGL-$(WINEMETALGL_COMMIT).tar.gz,WineMetalGL-$(WINEMETALGL_COMMIT),winemetalgl)
	$(call DO_PATCH,winemetalgl,winemetalgl,-p1)

ifneq ($(wildcard $(BUILD_WORK)/winemetalgl/.build_complete),)
winemetalgl:
	@echo "Using previously built winemetalgl."
else
winemetalgl: winemetalgl-setup
	@test -x $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang || { echo "Missing ios-clang: run bin/setup-linux-host.sh swift"; exit 1; }
	rm -rf $(BUILD_WORK)/winemetalgl/xios-build $(BUILD_STAGE)/winemetalgl
	env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS cmake -S $(BUILD_WORK)/winemetalgl -B $(BUILD_WORK)/winemetalgl/xios-build -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_SYSTEM_NAME=iOS \
		-DCMAKE_OSX_SYSROOT=$(XIOS_SWIFT_SDK) \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
		-DCMAKE_{C,OBJC}_COMPILER=$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang \
		-DCMAKE_{CXX,OBJCXX}_COMPILER=$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ \
		-DCMAKE_AR="$(shell command -v $(AR))" \
		-DCMAKE_RANLIB="$(shell command -v $(RANLIB))" \
		-DCMAKE_INSTALL_NAME_TOOL="$(I_N_T)" \
		-DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \
		-DWMGL_LTO=OFF
	+ninja -C $(BUILD_WORK)/winemetalgl/xios-build winemetalgl_core
	mkdir -p $(WINEMETALGL_DEST)/{include/winemetalgl,lib/metalgl}
	cp -a $(BUILD_WORK)/winemetalgl/include/winemetalgl/driver.h $(WINEMETALGL_DEST)/include/winemetalgl/
	cp -a $(BUILD_WORK)/winemetalgl/xios-build/libwinemetalgl.dylib $(WINEMETALGL_DEST)/lib/metalgl/
	$(I_N_T) -id $(MEMO_PREFIX)/lib/metalgl/libwinemetalgl.dylib $(WINEMETALGL_DEST)/lib/metalgl/libwinemetalgl.dylib
	$(STRIP) -x $(WINEMETALGL_DEST)/lib/metalgl/libwinemetalgl.dylib
	$(call AFTER_BUILD,copy)
endif

winemetalgl-package: winemetalgl-stage
	# winemetalgl.mk Package Structure
	rm -rf $(BUILD_DIST)/winemetalgl
	cp -a $(BUILD_STAGE)/winemetalgl $(BUILD_DIST)/winemetalgl

	# winemetalgl.mk Sign (no entitlements: the program that uses the GPU carries them)
	$(LDID) -S $(BUILD_DIST)/winemetalgl$(MEMO_PREFIX)/lib/metalgl/libwinemetalgl.dylib

	# winemetalgl.mk Make .debs
	$(call PACK,winemetalgl,DEB_WINEMETALGL_V)

	# winemetalgl.mk Build cleanup
	rm -rf $(BUILD_DIST)/winemetalgl

.PHONY: winemetalgl winemetalgl-package
