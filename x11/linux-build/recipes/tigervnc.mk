ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS         += tigervnc
TIGERVNC_VERSION    := 1.11.0
XORG_VERSION        := 120
# +rootlessN marker: published debs are already at +rootless2; bump on every rebuild.
DEB_TIGERVNC_V      ?= $(TIGERVNC_VERSION)+rootless3

ifeq (,$(findstring darwin,$(MEMO_TARGET)))
TIGERVNC_CONFIGURE_FLAGS := --disable-mitshm
else
TIGERVNC_CONFIGURE_FLAGS := --enable-mitshm
endif

tigervnc-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/TigerVNC/tigervnc/archive/refs/tags/v1.11.0.tar.gz)
	$(call EXTRACT_TAR,v$(TIGERVNC_VERSION).tar.gz,tigervnc-$(TIGERVNC_VERSION),tigervnc)
	$(call DO_PATCH,tigervnc,tigervnc,-p1)

ifneq ($(wildcard $(BUILD_WORK)/tigervnc/.build_complete),)
tigervnc:
	@echo "Using previously built tigervnc."
else
ifneq (,$(findstring darwin,$(MEMO_TARGET)))
tigervnc: tigervnc-setup libmd libx11 libxau libxmu xorgproto libpixman gnutls libjpeg-turbo libxdamage libxfixes libxtst libxrandr libxfont2 mesa libgeneral libxdmcp libxdamage font-util libxkbfile
else
tigervnc: tigervnc-setup libmd libx11 libxau libxmu xorgproto libpixman gnutls libjpeg-turbo libxdamage libxfixes libxtst libxrandr libxfont2 mesa libgeneral libxdmcp libxdamage font-util libxkbfile openpam libxshmfence
endif
	cd $(BUILD_WORK)/tigervnc && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_VIEWER=FALSE \
		-DUSE_JAVA=FALSE \
		-DGETTEXT_MSGFMT_EXECUTABLE=$(shell command -v msgfmt)
	+$(MAKE) -i -C $(BUILD_WORK)/tigervnc
	+$(MAKE) -i -C $(BUILD_WORK)/tigervnc install \
		DESTDIR=$(BUILD_STAGE)/tigervnc
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.x.org/archive//individual/xserver/xorg-server-$(XORG-SERVER_VERSION).tar.gz{$(comma).sig})
	$(call PGP_VERIFY,xorg-server-$(XORG-SERVER_VERSION).tar.gz)
	$(call EXTRACT_TAR,xorg-server-$(XORG-SERVER_VERSION).tar.gz,xorg-server-$(XORG-SERVER_VERSION),xorg-server-vnc)
	cp -R $(BUILD_WORK)/xorg-server-vnc/. $(BUILD_WORK)/tigervnc/unix/xserver
	sed -i 's/__APPLE__/__PEAR__/' $(BUILD_WORK)/tigervnc/unix/xserver/miext/rootless/rootlessWindow.c
	cd $(BUILD_WORK)/tigervnc/unix/xserver && patch -p1 < $(BUILD_WORK)/tigervnc/unix/xserver$(XORG_VERSION).patch
	# Xios: os/utils.c popen/System shell -> $(MEMO_PREFIX)/bin/sh (rootless has no /bin/sh)
	$(call DO_PATCH,tigervnc-xserver,tigervnc/unix/xserver,-p1)
	# No ACLOCAL='aclocal -I <sysroot aclocal>' override: it outranks the tree's own
	# ACLOCAL_AMFLAGS=-I m4, so the sysroot's target libtool.m4 (2.4.7) beat the one
	# libtoolize just installed and libtool died with "Version mismatch error".
	# Procursus already exports ACLOCAL_PATH=<sysroot aclocal>, searched after m4/.
	# xorg-server 1.20 predates C23 (`Bool bool;` in xf86Opt.h): pin gnu17, clang 23 defaults to C23.
	cd $(BUILD_WORK)/tigervnc/unix/xserver && \
	export gcc=cc && autoreconf -fiv && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--with-pic \
		--without-dtrace \
		--disable-static \
		--disable-dri \
		--disable-xinerama \
		--enable-xvfb \
		--disable-xnest \
		--disable-xorg \
		--disable-dmx \
		--disable-xwin \
		--disable-xephyr \
		--disable-xwayland \
		--disable-xquartz \
		--disable-kdrive \
		--disable-config-dbus \
		--disable-config-hal \
		--disable-config-udev \
		--disable-dri2 \
		--enable-install-libxf86config \
		--disable-glx \
		--with-sha1=libmd \
		--with-default-font-path="catalogue:$(MEMO_PREFIX)/etc/X11/fontpath.d,built-ins" \
		--with-fontdir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/X11/fonts \
		--with-xkb-path=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/X11/xkb \
		--with-xkb-output=$(MEMO_PREFIX)/var/lib/xkb \
		--with-xkb-bin-directory=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		--with-serverconfig-path=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg \
		$(TIGERVNC_CONFIGURE_FLAGS) \
		CFLAGS="$(CFLAGS) -std=gnu17 -I$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/pixman-1" \
		LIBS=-lz
	+cd $(BUILD_WORK)/tigervnc/unix/xserver && $(MAKE) TIGERVNC_SRCDIR=$(BUILD_WORK)/tigervnc
	+$(MAKE) -C $(BUILD_WORK)/tigervnc/unix/xserver install \
		DESTDIR=$(BUILD_STAGE)/tigervnc
	rm -f $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/protocol.txt
	rm -f $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man1/Xserver.1
	$(call AFTER_BUILD,copy)
endif

tigervnc-package: tigervnc-stage
# tigervnc.mk Package Structure
	rm -rf $(BUILD_DIST)/tigervnc-{standalone-server,xorg-extension,scraping-server,common}
	mkdir -p $(BUILD_DIST)/tigervnc-standalone-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_DIST)/tigervnc-common/{$(MEMO_PREFIX)/etc,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin} \
		$(BUILD_DIST)/tigervnc-scraping-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{libexec,bin} \
		$(BUILD_DIST)/tigervnc-xorg-extension/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/modules/extensions \

# tigervnc.mk Prep tigervnc-standalone-server
	rm -rf $(BUILD_STAGE)/tigervnc/usr/lib/xorg/protocol.txt
	rm -rf $(BUILD_STAGE)/tigervnc/usr/share/man/man1/Xserver.1
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Xvnc \
		$(BUILD_DIST)/tigervnc-standalone-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

# tigervnc.mk Prep tigervnc-common
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)/etc $(BUILD_DIST)/tigervnc-common$(MEMO_PREFIX)/etc
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/{vncconfig,vncpasswd} \
		$(BUILD_DIST)/tigervnc-common/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

# tigervnc.mk Prep tigervnc-xorg-extension
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/modules/extensions/libvnc.so \
		$(BUILD_DIST)/tigervnc-xorg-extension/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/modules/extensions

# tigervnc.mk Prep tigervnc-scraping-server
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/x0vncserver \
		$(BUILD_DIST)/tigervnc-scraping-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec \
		$(BUILD_DIST)/tigervnc-scraping-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec

# tigervnc.mk Sign
	$(call SIGN,tigervnc-standalone-server,general.xml)
	$(call SIGN,tigervnc-xorg-extension,general.xml)
	$(call SIGN,tigervnc-scraping-server,general.xml)
	$(call SIGN,tigervnc-common,general.xml)

# tigervnc.mk Make .debs
	$(call PACK,tigervnc-standalone-server,DEB_TIGERVNC_V)
	$(call PACK,tigervnc-xorg-extension,DEB_TIGERVNC_V)
	$(call PACK,tigervnc-scraping-server,DEB_TIGERVNC_V)
	$(call PACK,tigervnc-common,DEB_TIGERVNC_V)

# tigervnc.mk Build cleanup
	rm -rf $(BUILD_DIST)/tigervnc-{standalone-server,xorg-extension,scraping-server,common}

.PHONY: tigervnc tigervnc-package
