ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# ANGLE: OpenGL ES 2/3 and EGL on Metal, built from source (google/angle).
#
# ANGLE's own build needs GN, depot_tools and Xcode. This one is CMake (ports/angle/cmake) on
# ANGLE's file lists, for iOS with the Metal backend only. Nothing needs Apple's Metal
# compiler: the shaders ANGLE uses itself are MSL source in the library, compiled on the device.
#
# clang 21 and the 27.2 SDK (ios-clang), not the default toolchain: with the 16.5 SDK's older
# libc++ the same source made draw calls about 11% slower (2026-12-23, iPad). It exports only C
# functions, so programs built with either SDK use it. build_base's headers stay off its path.
#
# This installs lib/angle/{libGLESv2,libEGL.angle}.dylib, the headers and, for our builds only,
# egl.pc and glesv2.pc. The `angle` deb also holds the iosc shim, libEGL.dylib (what programs
# link and load), and is made by xios-egl-shim.mk: recipes that use EGL depend on xios-egl-shim.

SUBPROJECTS    += angle
# Chrome 159's branch (chromium/8154): stable releases get security fixes picked onto it. Which
# commit a stable Chrome uses: chromiumdash.appspot.com/fetch_releases?channel=Stable&platform=Mac
ANGLE_COMMIT   := a7c669049dfa4981aa817c3132148d7e765645e2
# `git rev-list --count` of that commit, the last part of ANGLE's version (2.1.29422)
ANGLE_POSITION := 29422
# The upstream part of the deb's version (xios-egl-shim.mk)
ANGLE_VERSION  := 2.1.0+git20261207.$(shell echo $(ANGLE_COMMIT) | cut -c1-7)
ANGLE_PORT     := $(XIOS_X11_DIR)/ports/angle/cmake
ANGLE_DEST     := $(BUILD_STAGE)/angle$(MEMO_PREFIX)

angle-setup: setup
	$(call GITHUB_ARCHIVE,google,angle,$(ANGLE_COMMIT),$(ANGLE_COMMIT))
	$(call EXTRACT_TAR,angle-$(ANGLE_COMMIT).tar.gz,angle-$(ANGLE_COMMIT),angle)
	$(call DO_PATCH,angle,angle,-p1)
	rm -rf $(BUILD_WORK)/angle/xios
	cp -a $(ANGLE_PORT) $(BUILD_WORK)/angle/xios

ifneq ($(wildcard $(BUILD_WORK)/angle/.build_complete),)
angle:
	@echo "Using previously built angle."
else
angle: angle-setup
	@test -x $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang || { echo "Missing ios-clang: run bin/setup-linux-host.sh swift"; exit 1; }
	rm -rf $(BUILD_WORK)/angle/build $(BUILD_STAGE)/angle
	env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS cmake -S $(BUILD_WORK)/angle/xios -B $(BUILD_WORK)/angle/build -G Ninja \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_SYSTEM_NAME=Darwin \
		-DCMAKE_SYSTEM_PROCESSOR=aarch64 \
		-DCMAKE_C_COMPILER=$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang \
		-DCMAKE_CXX_COMPILER=$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ \
		-DCMAKE_OBJCXX_COMPILER=$(XIOS_SWIFT_TOOLCHAIN)/bin/ios-clang++ \
		-DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" \
		-DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
		-DCMAKE_OBJCXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
		-DCMAKE_OSX_SYSROOT=$(XIOS_SWIFT_SDK) \
		-DCMAKE_OSX_ARCHITECTURES=$(MEMO_ARCH) \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
		-DCMAKE_FIND_ROOT_PATH=$(XIOS_SWIFT_SDK) \
		-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
		-DCMAKE_AR="$(shell command -v $(AR))" \
		-DCMAKE_RANLIB="$(shell command -v $(RANLIB))" \
		-DCMAKE_INSTALL_NAME_TOOL="$(I_N_T)" \
		-DCMAKE_INSTALL_NAME_DIR=$(MEMO_PREFIX)/lib/angle \
		-DCMAKE_BUILD_WITH_INSTALL_NAME_DIR=ON \
		-DCMAKE_INSTALL_PREFIX=$(MEMO_PREFIX) \
		-DANGLE_COMMIT=$(ANGLE_COMMIT) \
		-DANGLE_COMMIT_POSITION=$(ANGLE_POSITION)
	+ninja -C $(BUILD_WORK)/angle/build
	DESTDIR=$(BUILD_STAGE)/angle ninja -C $(BUILD_WORK)/angle/build install
	mkdir -p $(ANGLE_DEST)/include
	cp -a $(BUILD_WORK)/angle/include/{EGL,GLES,GLES2,GLES3,KHR,platform,angle_gl.h,export.h} $(ANGLE_DEST)/include/
	# Khronos makes this an int on Apple systems (a CGDirectDisplayID); GTK, Qt and SDL pass pointers.
	sed -i '/defined(__APPLE__)/,/EGLNativeDisplayType/s/typedef int   EGLNativeDisplayType;/typedef void *EGLNativeDisplayType;/' $(ANGLE_DEST)/include/EGL/eglplatform.h
	! grep -A1 'defined(__APPLE__)' $(ANGLE_DEST)/include/EGL/eglplatform.h | grep -q 'typedef int'
	ln -s libGLESv2.dylib $(ANGLE_DEST)/lib/angle/libGLESv2.2.dylib
	ln -s libGLESv2.dylib $(ANGLE_DEST)/lib/angle/libGLESv2.so
	ln -s libGLESv2.dylib $(ANGLE_DEST)/lib/angle/libGLESv2.so.2
	for lib in $(ANGLE_DEST)/lib/angle/*.dylib; do [ -L $$lib ] || $(STRIP) -x $$lib; done
	$(call AFTER_BUILD)
	# After AFTER_BUILD: it turns install names into @rpath ones when the stage has a usr directory, and
	# a program that finds libGLESv2 through its rpath can get Mesa's.
	mkdir -p $(ANGLE_DEST)$(MEMO_SUB_PREFIX)/lib/pkgconfig
	for m in "egl EGL 1.5" "glesv2 GLESv2 3.2"; do set -- $$m; \
		printf '%s\n' 'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)' 'includedir=$(MEMO_PREFIX)/include' \
			'libdir=$(MEMO_PREFIX)/lib/angle' '' "Name: $$1" 'Description: ANGLE (Metal) for iOS' "Version: $$3" \
			"Libs: -L$(MEMO_PREFIX)/lib/angle -L$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -l$$2" 'Cflags: -I$${includedir}' \
			> $(ANGLE_DEST)$(MEMO_SUB_PREFIX)/lib/pkgconfig/$$1.pc; \
	done
	ln -s ../../lib/angle/libEGL.dylib $(ANGLE_DEST)$(MEMO_SUB_PREFIX)/lib/libEGL.dylib
	cp -af $(BUILD_STAGE)/angle/* $(BUILD_BASE)
endif

.PHONY: angle
