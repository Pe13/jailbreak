ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Camera and microphone bridge daemon for Xios desktop sessions.

SUBPROJECTS  += xios-media-server
XIOS_MEDIA_SERVER_VERSION := 0.1.1
DEB_XIOS_MEDIA_SERVER_V   ?= $(XIOS_MEDIA_SERVER_VERSION)-1
XIOS_MEDIA_SERVER_SRC     := $(XIOS_X11_DIR)/linux-build/media

ifneq ($(wildcard $(BUILD_WORK)/xios-media-server/.build_complete),)
xios-media-server:
	@echo "Using previously built xios-media-server."
else
xios-media-server:
	rm -rf $(BUILD_STAGE)/xios-media-server
	mkdir -p $(BUILD_WORK)/xios-media-server $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/xios $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)/etc/profile.d
	$(CC) $(CFLAGS) -Wall -Wextra -I$(XIOS_MEDIA_SERVER_SRC) $(XIOS_MEDIA_SERVER_SRC)/xios-mediad.m -o $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xios-mediad $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-framework AVFoundation -framework AudioToolbox -framework CoreMedia -framework CoreVideo -framework CoreFoundation -framework Foundation -lpthread
	$(CC) $(CFLAGS) -Wall -Wextra -I$(XIOS_MEDIA_SERVER_SRC) $(XIOS_MEDIA_SERVER_SRC)/xios-camera-dump.c -o $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xios-camera-dump $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	$(CC) $(CFLAGS) -Wall -Wextra -I$(XIOS_MEDIA_SERVER_SRC) $(XIOS_MEDIA_SERVER_SRC)/xios-mic-dump.c -o $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xios-mic-dump $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	install -m0644 $(XIOS_MEDIA_SERVER_SRC)/xios_media_protocol.h $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/xios/xios_media_protocol.h
	install -m0755 $(XIOS_MEDIA_SERVER_SRC)/xios-media-session.sh $(BUILD_STAGE)/xios-media-server/$(MEMO_PREFIX)/etc/profile.d/xios-media.sh
	touch $(BUILD_WORK)/xios-media-server/.build_complete
endif

xios-media-server-package: xios-media-server-stage
	rm -rf $(BUILD_DIST)/xios-media-server
	mkdir -p $(BUILD_DIST)/xios-media-server
	cp -a $(BUILD_STAGE)/xios-media-server/. $(BUILD_DIST)/xios-media-server/
	for bin in $(BUILD_DIST)/xios-media-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/*; do \
		ldid -S$(XIOS_MEDIA_SERVER_SRC)/media.xml $$bin; \
	done
	$(call PACK,xios-media-server,DEB_XIOS_MEDIA_SERVER_V)
	rm -rf $(BUILD_DIST)/xios-media-server

.PHONY: xios-media-server xios-media-server-package
