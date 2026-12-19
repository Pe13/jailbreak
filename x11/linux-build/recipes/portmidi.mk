ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += portmidi
PORTMIDI_VERSION := 2.0.4
PORTMIDI_COMMIT := 928520f7b79f371854387cb480b4e3b5bf5dac95
DEB_PORTMIDI_V   ?= $(PORTMIDI_VERSION)+ios3

portmidi-setup: setup
	$(call GITHUB_ARCHIVE,PortMidi,portmidi,$(PORTMIDI_COMMIT),$(PORTMIDI_COMMIT))
	$(call EXTRACT_TAR,portmidi-$(PORTMIDI_COMMIT).tar.gz,portmidi-$(PORTMIDI_COMMIT),portmidi)
	$(call DO_PATCH,portmidi,portmidi,-p1)
	mkdir -p $(BUILD_WORK)/portmidi/build

ifneq ($(wildcard $(BUILD_WORK)/portmidi/.build_complete),)
portmidi:
	@echo "Using previously built portmidi."
else
portmidi: portmidi-setup
	# static library first, so the shared build's cmake and pkg-config files are the ones left installed
	cmake -S $(BUILD_WORK)/portmidi -B $(BUILD_WORK)/portmidi/build-static \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET) \
		-DBUILD_SHARED_LIBS=OFF
	+$(MAKE) -C $(BUILD_WORK)/portmidi/build-static
	+$(MAKE) -C $(BUILD_WORK)/portmidi/build-static install \
		DESTDIR="$(BUILD_STAGE)/portmidi"
	cd $(BUILD_WORK)/portmidi/build && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET) \
		-DBUILD_SHARED_LIBS=ON \
		..
	+$(MAKE) -C $(BUILD_WORK)/portmidi/build
	+$(MAKE) -C $(BUILD_WORK)/portmidi/build install \
		DESTDIR="$(BUILD_STAGE)/portmidi"
	$(call AFTER_BUILD,copy)
endif

portmidi-package: portmidi-stage
	# portmidi.mk Package Structure
	rm -rf $(BUILD_DIST)/libportmidi2 $(BUILD_DIST)/libportmidi-dev
	mkdir -p $(BUILD_DIST)/libportmidi2 $(BUILD_DIST)/libportmidi-dev

	# portmidi.mk Prep libportmidi-dev
	cp -a $(BUILD_STAGE)/portmidi/. $(BUILD_DIST)/libportmidi-dev

	# portmidi.mk Prep libportmidi2
	mkdir -p $(BUILD_DIST)/libportmidi2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libportmidi-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libportmidi.[0-9]*.dylib $(BUILD_DIST)/libportmidi2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libportmidi-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libportmidi-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# portmidi.mk Sign
	$(call SIGN,libportmidi2,general.xml)

	# portmidi.mk Make .debs
	$(call PACK,libportmidi2,DEB_PORTMIDI_V)
	$(call PACK,libportmidi-dev,DEB_PORTMIDI_V)

	# portmidi.mk Build cleanup
	rm -rf $(BUILD_DIST)/libportmidi2 $(BUILD_DIST)/libportmidi-dev

.PHONY: portmidi portmidi-package
