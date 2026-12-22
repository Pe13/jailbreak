ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# PipeWire for the niri + Noctalia session (ROADMAP R29, x11/docs/handoff/niri-noctalia.md,
# owner answer 3b): the PipeWire daemon, pipewire-pulse (the PulseAudio protocol server) and
# the client library. KDE and GNOME stay on PulseAudio; nothing here replaces it.
#
# Audio reaches the iPad through module-xios (x11/linux-build/audio/module-xios.c, loaded by
# share/pipewire/pipewire.conf.d/50-xios.conf), a PipeWire
# sink and source that talk to xios-audiod and xios-mediad the way module-xios-sink/-source do
# for PulseAudio.
#
# Darwin port (x11/ports/pipewire/patches, synced to build_patch/pipewire): PipeWire's FreeBSD branches extended to
# __APPLE__ (epoll-shim for epoll/timerfd/signalfd, LOCAL_PEERCRED), eventfd as an unlinked FIFO
# inside spa/plugins/support/system.c (owner answer 4: epoll-shim's eventfd is a kqueue and
# cannot cross processes), memfd_create from xios-compat (answer 5/6) with mlock() for the
# old MAP_LOCKED. ALSA, udev, V4L2, BlueZ, libcamera, JACK, systemd, Vulkan, avahi, ROC,
# FFADO, X11, GStreamer, snap, docs, man and tests are off.
#
# Source: the GitLab tag archive, sha256 as fetched 2026-12-08.

SUBPROJECTS        += pipewire
PIPEWIRE_VERSION   := 1.6.12
PIPEWIRE_SHA256    := 73dd5d5c7e67993d33de0930df5189bd5cb8883d8e3c81ab7866b1370f029eb3
DEB_PIPEWIRE_V     ?= $(PIPEWIRE_VERSION)+ios10
PIPEWIRE_API       := 0.3

pipewire-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://gitlab.freedesktop.org/pipewire/pipewire/-/archive/$(PIPEWIRE_VERSION)/pipewire-$(PIPEWIRE_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,pipewire-$(PIPEWIRE_VERSION).tar.gz,$(PIPEWIRE_SHA256))
	$(call EXTRACT_TAR,pipewire-$(PIPEWIRE_VERSION).tar.gz,pipewire-$(PIPEWIRE_VERSION),pipewire)
	$(call DO_PATCH,pipewire,pipewire,-p1)
	# module-xios (the iPad speaker and microphone) and the protocol headers it speaks
	# (xios-audiod, xios-mediad, and XiosProtocol.h for the xios-sysintd volume bridge);
	# patch 0002 adds it to src/modules/meson.build.
	cp -f $(XIOS_X11_DIR)/linux-build/audio/module-xios.c \
		$(XIOS_X11_DIR)/linux-build/audio/xios_audio_protocol.h \
		$(XIOS_X11_DIR)/linux-build/media/xios_media_protocol.h \
		$(XIOS_X11_DIR)/apps/shared/XiosProtocol.h \
		$(BUILD_WORK)/pipewire/src/modules/
	rm -rf $(BUILD_WORK)/pipewire/build
	mkdir -p $(BUILD_WORK)/pipewire/build
	printf '%s\n' \
		"[host_machine]" \
		"system = 'darwin'" \
		"cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'" \
		"cpu = '$(MEMO_ARCH)'" \
		"endian = 'little'" \
		"[properties]" \
		"root = '$(BUILD_BASE)'" \
		"needs_exe_wrapper = true" \
		"[built-in options]" \
		"prefix = '$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'" \
		"sysconfdir = '$(MEMO_PREFIX)/etc'" \
		"localstatedir = '$(MEMO_PREFIX)/var'" \
		"[binaries]" \
		"c = '$(CC)'" \
		"cpp = '$(CXX)'" \
		"pkg-config = '$(BUILD_TOOLS)/cross-pkg-config'" > $(BUILD_WORK)/pipewire/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/pipewire/.build_complete),)
pipewire:
	@echo "Using previously built pipewire."
else
pipewire: pipewire-setup epoll-shim xios-compat dbus libsndfile libopus readline glib2.0 libiosexec
	cd $(BUILD_WORK)/pipewire/build && \
	CFLAGS="$(CFLAGS) -D_DARWIN_C_SOURCE -include xios-compat/xios-timers.h -include xios-compat/xios-socket.h -include xios-compat/xios-pipe2.h" \
	meson \
		--cross-file cross.txt \
		--buildtype=release \
		-Ddocs=disabled \
		-Dman=disabled \
		-Dexamples=disabled \
		-Dtests=disabled \
		-Dinstalled_tests=disabled \
		-Dgstreamer=disabled \
		-Dgstreamer-device-provider=disabled \
		-Dlibsystemd=disabled \
		-Dlogind=disabled \
		-Dsystemd-system-service=disabled \
		-Dsystemd-user-service=disabled \
		-Dselinux=disabled \
		-Dpipewire-alsa=disabled \
		-Dpipewire-jack=disabled \
		-Dpipewire-v4l2=disabled \
		-Djack-devel=false \
		-Dspa-plugins=enabled \
		-Dalsa=disabled \
		-Daudiomixer=enabled \
		-Daudioconvert=enabled \
		-Dbluez5=disabled \
		-Dcontrol=enabled \
		-Daudiotestsrc=enabled \
		-Dffmpeg=disabled \
		-Djack=disabled \
		-Dsupport=enabled \
		-Devl=disabled \
		-Dtest=disabled \
		-Dv4l2=disabled \
		-Ddbus=enabled \
		-Dlibcamera=disabled \
		-Dvideoconvert=disabled \
		-Dvideotestsrc=disabled \
		-Dvolume=enabled \
		-Dvulkan=disabled \
		-Dpw-cat=enabled \
		-Dpw-cat-ffmpeg=disabled \
		-Dudev=disabled \
		-Dsdl2=disabled \
		-Dsndfile=enabled \
		-Dlibmysofa=disabled \
		-Dlibpulse=disabled \
		-Droc=disabled \
		-Davahi=disabled \
		-Decho-cancel-webrtc=disabled \
		-Dlibusb=disabled \
		-Dsession-managers=[] \
		-Draop=disabled \
		-Dlv2=disabled \
		-Dx11=disabled \
		-Dx11-xfixes=disabled \
		-Dlibcanberra=disabled \
		-Dlegacy-rtkit=false \
		-Davb=disabled \
		-Dflatpak=disabled \
		-Dreadline=enabled \
		-Dgsettings=disabled \
		-Dcompress-offload=disabled \
		-Dpam-defaults-install=false \
		-Drlimits-install=false \
		-Dopus=enabled \
		-Dlibffado=disabled \
		-Dgsettings-pulse-schema=disabled \
		-Dsnap=disabled \
		-Debur128=disabled \
		-Dfftw=disabled \
		-Donnxruntime=disabled \
		..
	+ninja -C $(BUILD_WORK)/pipewire/build
	+DESTDIR="$(BUILD_STAGE)/pipewire" ninja -C $(BUILD_WORK)/pipewire/build install
	mkdir -p $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/pipewire/pipewire.conf.d
	cp -f $(XIOS_X11_DIR)/linux-build/audio/pipewire-config/50-xios.conf \
		$(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/pipewire/pipewire.conf.d/
	$(call AFTER_BUILD,copy)
endif

pipewire-package: pipewire-stage
	rm -rf $(BUILD_DIST)/{pipewire,pipewire-bin,pipewire-pulse,libpipewire-$(PIPEWIRE_API)-0,libpipewire-$(PIPEWIRE_API)-dev,libspa-0.2-dev,libspa-0.2-modules}
	mkdir -p $(BUILD_DIST)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,lib,share} \
		$(BUILD_DIST)/pipewire-pulse/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib/pkgconfig,include} \
		$(BUILD_DIST)/libspa-0.2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib/pkgconfig,include} \
		$(BUILD_DIST)/libspa-0.2-modules/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# pipewire: daemon, tools, modules and configuration.
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/. $(BUILD_DIST)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/
	rm -f $(BUILD_DIST)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/pipewire-pulse
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pipewire-$(PIPEWIRE_API) \
		$(BUILD_DIST)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/pipewire \
		$(BUILD_DIST)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/

	# pipewire-pulse: the PulseAudio protocol server (a pipewire binary under another name,
	# as upstream installs it: it picks pipewire-pulse.conf by its own name).
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/pipewire-pulse \
		$(BUILD_DIST)/pipewire-pulse/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/

	# libpipewire-0.3-0 and libspa-0.2-modules.
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpipewire-$(PIPEWIRE_API).*dylib \
		$(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpipewire-$(PIPEWIRE_API).dylib
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/spa-0.2 \
		$(BUILD_DIST)/libspa-0.2-modules/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/

	# -dev packages.
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpipewire-$(PIPEWIRE_API).dylib \
		$(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/libpipewire-$(PIPEWIRE_API).pc \
		$(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/pipewire-$(PIPEWIRE_API) \
		$(BUILD_DIST)/libpipewire-$(PIPEWIRE_API)-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/libspa-0.2.pc \
		$(BUILD_DIST)/libspa-0.2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/
	cp -a $(BUILD_STAGE)/pipewire/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/spa-0.2 \
		$(BUILD_DIST)/libspa-0.2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/

	$(call SIGN,pipewire,general.xml)
	$(call SIGN,pipewire-pulse,general.xml)
	$(call SIGN,libpipewire-$(PIPEWIRE_API)-0,general.xml)
	$(call SIGN,libspa-0.2-modules,general.xml)

	$(call PACK,pipewire,DEB_PIPEWIRE_V)
	$(call PACK,pipewire-pulse,DEB_PIPEWIRE_V)
	$(call PACK,libpipewire-$(PIPEWIRE_API)-0,DEB_PIPEWIRE_V)
	$(call PACK,libpipewire-$(PIPEWIRE_API)-dev,DEB_PIPEWIRE_V)
	$(call PACK,libspa-0.2-dev,DEB_PIPEWIRE_V)
	$(call PACK,libspa-0.2-modules,DEB_PIPEWIRE_V)

	rm -rf $(BUILD_DIST)/{pipewire,pipewire-bin,pipewire-pulse,libpipewire-$(PIPEWIRE_API)-0,libpipewire-$(PIPEWIRE_API)-dev,libspa-0.2-dev,libspa-0.2-modules}

.PHONY: pipewire pipewire-package
