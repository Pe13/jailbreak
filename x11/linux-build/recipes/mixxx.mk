ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Mixxx as a desktop application in the Xios Wayland session (IOS_DESKTOP, branch ios-desktop).
# The source is the owner's fork, branch ios-desktop, developed in MIXXX_REPO and cloned from
# there until the owner pushes it (roadmap R20, decision D7). Source changes are commits on
# that branch, not port patches.
SUBPROJECTS    += mixxx
MIXXX_VERSION  := 2.6.0
DEB_MIXXX_V    ?= $(MIXXX_VERSION)~alpha+ios15
MIXXX_REPO     ?= $(HOME)/repos/mixxx
MIXXX_BRANCH   ?= ios-desktop

mixxx-setup: setup
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)
	if [ ! -d $(BUILD_WORK)/mixxx/.git ]; then \
		rm -rf $(BUILD_WORK)/mixxx; \
		git clone -c advice.detachedHead=false --branch $(MIXXX_BRANCH) $(MIXXX_REPO) $(BUILD_WORK)/mixxx; \
	else \
		git -C $(BUILD_WORK)/mixxx fetch -q $(MIXXX_REPO) $(MIXXX_BRANCH) && \
		git -C $(BUILD_WORK)/mixxx reset -q --hard FETCH_HEAD; \
	fi

ifneq ($(wildcard $(BUILD_WORK)/mixxx/.build_complete),)
mixxx:
	@echo "Using previously built mixxx."
else
mixxx: mixxx-setup qtbase qtdeclarative qtsvg qtshadertools qt5compat qtimageformats chromaprint ffmpeg flac fftw googletest hidapi libdjinterop libebur128 lame libid3tag libkeyfinder libmad libmodplug libogg libopus libprotobuf libsndfile libtheora libvorbis lilv microsoft-gsl mpg123 opusfile portaudio portmidi rubberband soundtouch sqlite3 taglib wavpack
	mkdir -p $(BUILD_WORK)/mixxx/build
	if [ ! -f $(BUILD_WORK)/mixxx/build/build.ninja ]; then \
		cd $(BUILD_WORK)/mixxx/build && cmake .. \
			-G Ninja \
			$(QT6_MODULE_CMAKE_FLAGS) \
			-DCMAKE_BUILD_TYPE=Release \
			-DBUILD_SHARED_LIBS=OFF \
			-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
			-DCMAKE_INSTALL_RPATH=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
			-DIOS_DESKTOP=ON \
			-DQT6=ON \
			-DQML=OFF \
			-DRIGHT_PROTOC="$(BUILD_WORK)/libprotobuf/build-host/protoc" \
			-DOPUS=ON \
			-DMAD=ON \
			-DMODPLUG=ON \
			-DFFMPEG=ON \
			-DQTKEYCHAIN=OFF \
			-DBATTERY=OFF \
			-DBUILD_BENCH=OFF \
			-DBUILD_TESTING=OFF; \
	fi
	+ninja -C $(BUILD_WORK)/mixxx/build mixxx
	+DESTDIR="$(BUILD_STAGE)/mixxx" ninja -C $(BUILD_WORK)/mixxx/build install
	$(call AFTER_BUILD,copy)
endif

mixxx-package: mixxx-stage
	# mixxx.mk Package Structure
	rm -rf $(BUILD_DIST)/mixxx
	mkdir -p $(BUILD_DIST)/mixxx
	cp -a $(BUILD_STAGE)/mixxx/. $(BUILD_DIST)/mixxx

	# mixxx.mk Wrapper. Mixxx finds its resources (../share/mixxx) relative to the executable,
	# so the real binary stays in bin/ as mixxx.real and bin/mixxx becomes a launcher that sets
	# what a Qt GL client needs in this session: ANGLE's EGL shim first on the library path (the
	# Mesa libEGL cannot make a Wayland display), Qt's Wayland platform with EGL buffers (named
	# "wayland": KDE code tests for that exact name), the OpenGL RHI (qt6-base before
	# 6.10.3-2+ios7 defaulted to Metal) and enough descriptors for iOS's default of 256.
	mv $(BUILD_DIST)/mixxx/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/mixxx $(BUILD_DIST)/mixxx/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/mixxx.real
	printf '%s\n' \
		'#!/bin/sh' \
		'export QT_QPA_PLATFORM="$${QT_QPA_PLATFORM:-wayland}"' \
		'export QT_WAYLAND_CLIENT_BUFFER_INTEGRATION="$${QT_WAYLAND_CLIENT_BUFFER_INTEGRATION:-wayland-egl}"' \
		'export QSG_RHI_BACKEND="$${QSG_RHI_BACKEND:-opengl}"' \
		'export QT_PLUGIN_PATH="$${QT_PLUGIN_PATH:-$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/qt6/plugins}"' \
		'export DYLD_LIBRARY_PATH="$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib:$(MEMO_PREFIX)/lib/angle$${DYLD_LIBRARY_PATH:+:$$DYLD_LIBRARY_PATH}"' \
		'export PULSE_SERVER="$${PULSE_SERVER:-unix:$(MEMO_PREFIX)/tmp/pulse/native}"' \
		'ulimit -n 10240 2>/dev/null || true' \
		'exec $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/mixxx.real "$$@"' \
		> $(BUILD_DIST)/mixxx/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/mixxx
	chmod 0755 $(BUILD_DIST)/mixxx/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/mixxx
	# The stock launcher runs "pasuspender -- mixxx", which would suspend the xios sink while Mixxx runs.
	sed -i 's|^Exec=.*|Exec=mixxx %F|' $(BUILD_DIST)/mixxx/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/org.mixxx.Mixxx.desktop

	# mixxx.mk Sign (GPU client entitlements for ANGLE, plus the HID ones so IOHIDDeviceOpen works for controllers)
	$(call SIGN,mixxx,mixxx-ent.xml,,,nogeneral)

	# mixxx.mk Make .debs
	$(call PACK,mixxx,DEB_MIXXX_V)

	# mixxx.mk Build cleanup
	rm -rf $(BUILD_DIST)/mixxx

.PHONY: mixxx mixxx-package
