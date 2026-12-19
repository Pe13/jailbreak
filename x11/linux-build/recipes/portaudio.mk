ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# PortAudio from upstream master (the Be-ing fork used by Mixxx is 243 commits behind and
# has no PulseAudio host API). Patches (x11/ports/portaudio): the RemoteIO based iOS host
# API (from the owner's vcpkg-derived work; "iOS Audio", which activates a mixable audio
# session per stream so it plays from a desktop program, patch 0003, and ends a stream when
# the callback returns paComplete or paAbort, patch 0004), the PulseAudio host without
# 750 KiB stack arrays (Darwin threads have 512 KiB, patch 0005), and CMake changes so
# the iOS host and the PulseAudio host both build on Apple. The C++ bindings (libportaudiocpp) are autotools
# only and are not built.
SUBPROJECTS          += portaudio
PORTAUDIO_VERSION    := 19.8.0
PORTAUDIO_COMMIT     := 8b6333ff8744b22afaa694bc4b8b22f6f0dba6dd
DEB_PORTAUDIO_V      ?= $(PORTAUDIO_VERSION)~git20261113+ios5

portaudio-setup: setup
	$(call GITHUB_ARCHIVE,PortAudio,portaudio,$(PORTAUDIO_COMMIT),$(PORTAUDIO_COMMIT))
	$(call EXTRACT_TAR,portaudio-$(PORTAUDIO_COMMIT).tar.gz,portaudio-$(PORTAUDIO_COMMIT),portaudio)
	$(call DO_PATCH,portaudio,portaudio,-p1)

ifneq ($(wildcard $(BUILD_WORK)/portaudio/.build_complete),)
portaudio:
	@echo "Using previously built portaudio."
else
portaudio: portaudio-setup pulseaudio
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/portaudio -B $(BUILD_WORK)/portaudio/build-static \
		$(DEFAULT_CMAKE_FLAGS) \
		-DIOS=ON \
		-DPA_USE_COREAUDIO_IOS=ON \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/portaudio/build-static
	+$(MAKE) -C $(BUILD_WORK)/portaudio/build-static install \
		DESTDIR="$(BUILD_STAGE)/portaudio"
	cmake -S $(BUILD_WORK)/portaudio -B $(BUILD_WORK)/portaudio/build \
		$(DEFAULT_CMAKE_FLAGS) \
		-DIOS=ON \
		-DPA_USE_COREAUDIO_IOS=ON \
		-DBUILD_SHARED_LIBS=ON
	+$(MAKE) -C $(BUILD_WORK)/portaudio/build
	+$(MAKE) -C $(BUILD_WORK)/portaudio/build install \
		DESTDIR="$(BUILD_STAGE)/portaudio"
	$(call AFTER_BUILD,copy)
endif

portaudio-package: portaudio-stage
	# portaudio.mk Package Structure
	rm -rf $(BUILD_DIST)/libportaudio2 $(BUILD_DIST)/libportaudio19-dev
	mkdir -p $(BUILD_DIST)/libportaudio2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# portaudio.mk Prep libportaudio19-dev
	cp -a $(BUILD_STAGE)/portaudio/. $(BUILD_DIST)/libportaudio19-dev

	# portaudio.mk Prep libportaudio2
	mv $(BUILD_DIST)/libportaudio19-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libportaudio.[0-9]*.dylib $(BUILD_DIST)/libportaudio2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libportaudio19-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la

	# portaudio.mk Sign
	$(call SIGN,libportaudio2,general.xml)

	# portaudio.mk Make .debs
	$(call PACK,libportaudio2,DEB_PORTAUDIO_V)
	$(call PACK,libportaudio19-dev,DEB_PORTAUDIO_V)

	# portaudio.mk Build cleanup
	rm -rf $(BUILD_DIST)/libportaudio2 $(BUILD_DIST)/libportaudio19-dev

.PHONY: portaudio portaudio-package
