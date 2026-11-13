ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# CoreAudio bridge daemon for Xios desktop audio. The module-xios-* half is in pulseaudio.mk.

SUBPROJECTS  += xios-audio-server
XIOS_AUDIO_SERVER_VERSION := 0.1.2
DEB_XIOS_AUDIO_SERVER_V   ?= $(XIOS_AUDIO_SERVER_VERSION)-1
XIOS_AUDIO_SERVER_SRC     := $(XIOS_X11_DIR)/linux-build/audio

ifneq ($(wildcard $(BUILD_WORK)/xios-audio-server/.build_complete),)
xios-audio-server:
	@echo "Using previously built xios-audio-server."
else
xios-audio-server:
	rm -rf $(BUILD_STAGE)/xios-audio-server
	mkdir -p $(BUILD_WORK)/xios-audio-server $(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/xios $(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)/etc/profile.d
	$(CC) $(CFLAGS) -Wall -Wextra -I$(XIOS_AUDIO_SERVER_SRC) $(XIOS_AUDIO_SERVER_SRC)/xios-audiod.c $(XIOS_AUDIO_SERVER_SRC)/xios_audio_session.m -o $(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xios-audiod \
		$(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -framework AudioToolbox -framework CoreFoundation -framework AVFoundation -framework Foundation -lpthread
	$(CC) $(CFLAGS) -Wall -Wextra -I$(XIOS_AUDIO_SERVER_SRC) $(XIOS_AUDIO_SERVER_SRC)/xios_audio_client.c $(XIOS_AUDIO_SERVER_SRC)/xios-audio-play.c -o $(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xios-audio-play $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	install -m0644 $(XIOS_AUDIO_SERVER_SRC)/xios_audio_protocol.h $(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/xios/xios_audio_protocol.h
	install -m0755 $(XIOS_AUDIO_SERVER_SRC)/xios-audio-session.sh $(BUILD_STAGE)/xios-audio-server/$(MEMO_PREFIX)/etc/profile.d/xios-audio.sh
	touch $(BUILD_WORK)/xios-audio-server/.build_complete
endif

xios-audio-server-package: xios-audio-server-stage
	rm -rf $(BUILD_DIST)/xios-audio-server
	mkdir -p $(BUILD_DIST)/xios-audio-server
	cp -a $(BUILD_STAGE)/xios-audio-server/. $(BUILD_DIST)/xios-audio-server/
	for bin in $(BUILD_DIST)/xios-audio-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/*; do \
		ldid -S$(XIOS_AUDIO_SERVER_SRC)/audio.xml $$bin; \
	done
	$(call PACK,xios-audio-server,DEB_XIOS_AUDIO_SERVER_V)
	rm -rf $(BUILD_DIST)/xios-audio-server

.PHONY: xios-audio-server xios-audio-server-package
