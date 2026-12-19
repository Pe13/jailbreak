ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# TigerVNC: Xvnc (a standalone X server that serves its screen over VNC),
# x0vncserver (scrapes an existing X display), vncpasswd, vncconfig, and
# libvnc.so (the VNC extension module for an Xorg server).
#
# Xvnc is built inside an xorg-server source tree with TigerVNC's own patch
# for that server series (unix/xserver21.patch for 21.1.x). The tree is
# xorg-server 21.1.26, the newest 21.1 release (2026-11-10), unrelated to
# Procursus's xorg-server.mk (1.20.11). The TigerVNC patches are in
# ports/tigervnc (applied to the TigerVNC tree), the iOS ones for the server
# tree in ports/tigervnc-xserver (applied after xserver21.patch).
#
# Hashes: tigervnc's GitHub tag archive matches FreeBSD's distinfo
# (net/tigervnc-server); xorg-server matches FreeBSD's distinfo and its .sig
# (Olivier Fourdan, 67DC86F2623FC5FD4BB5225D14706DBE1E4B4540), checked
# 2026-12-08.

SUBPROJECTS                 += tigervnc
TIGERVNC_VERSION            := 1.16.2
TIGERVNC_SHA256             := b107c0c8b8a962594281690366c24186e95c2ea4a169acbc0076aa62ed01f467
TIGERVNC_XSERVER_VERSION    := 21.1.26
TIGERVNC_XSERVER_SHA256     := c8609f9cdafde14de7ec7cb406dac9507add1d536df8d3c3e3d3d9c1cd864066
# unix/xserver<N>.patch in the TigerVNC tree that matches the server above.
TIGERVNC_XSERVER_PATCH      := 21
DEB_TIGERVNC_V              ?= $(TIGERVNC_VERSION)+ios2

ifeq (,$(findstring darwin,$(MEMO_TARGET)))
TIGERVNC_CONFIGURE_FLAGS := --disable-mitshm
else
TIGERVNC_CONFIGURE_FLAGS := --enable-mitshm
endif

tigervnc-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/tigervnc-$(TIGERVNC_VERSION).tar.gz,https://github.com/TigerVNC/tigervnc/archive/refs/tags/v$(TIGERVNC_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,tigervnc-$(TIGERVNC_VERSION).tar.gz,$(TIGERVNC_SHA256))
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.x.org/archive/individual/xserver/xorg-server-$(TIGERVNC_XSERVER_VERSION).tar.xz)
	$(call CHECKSUM_VERIFY,sha256,xorg-server-$(TIGERVNC_XSERVER_VERSION).tar.xz,$(TIGERVNC_XSERVER_SHA256))
	$(call EXTRACT_TAR,tigervnc-$(TIGERVNC_VERSION).tar.gz,tigervnc-$(TIGERVNC_VERSION),tigervnc)
	$(call DO_PATCH,tigervnc,tigervnc,-p1)
	# The xorg-server source goes over unix/xserver (which holds TigerVNC's
	# hw/vnc), as BUILDING.txt says. Only once per tree: a second copy would
	# overwrite patched files while their DO_PATCH .done markers stay.
	if [ ! -f $(BUILD_WORK)/tigervnc/unix/xserver/configure.ac ]; then \
		tar -xf $(BUILD_SOURCE)/xorg-server-$(TIGERVNC_XSERVER_VERSION).tar.xz \
			-C $(BUILD_WORK)/tigervnc/unix/xserver --strip-components=1 && \
		patch -sNf -p1 -d $(BUILD_WORK)/tigervnc/unix/xserver \
			< $(BUILD_WORK)/tigervnc/unix/xserver$(TIGERVNC_XSERVER_PATCH).patch; \
	fi
	$(call DO_PATCH,tigervnc-xserver,tigervnc/unix/xserver,-p1)

ifneq ($(wildcard $(BUILD_WORK)/tigervnc/.build_complete),)
tigervnc:
	@echo "Using previously built tigervnc."
else
ifneq (,$(findstring darwin,$(MEMO_TARGET)))
tigervnc: tigervnc-setup libmd libx11 libxau libxmu xorgproto xtrans libpixman gnutls nettle libjpeg-turbo libxdamage libxfixes libxtst libxrandr libxfont2 libgeneral libxdmcp font-util libxkbfile libxcvt
else
tigervnc: tigervnc-setup libmd libx11 libxau libxmu xorgproto xtrans libpixman gnutls nettle libjpeg-turbo libxdamage libxfixes libxtst libxrandr libxfont2 libgeneral libxdmcp font-util libxkbfile libxcvt openpam libxshmfence
endif
	# XIOS=ON: ports/tigervnc 0001. The viewer needs FLTK (not built here);
	# H.264 would link FFmpeg into the server (TIGERVNC.md question 2).
	# Nettle (RSA-AES security types) is the sysroot's 3.10; at Nettle 4.0 this
	# needs upstream PR #2093 (digest functions lost their length argument).
	# No GTest: the sysroot has it, and tests/unit then builds iOS test
	# programs that gtest_discover_tests runs on the host ("exec format error").
	cd $(BUILD_WORK)/tigervnc && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_DISABLE_FIND_PACKAGE_GTest=ON \
		-DXIOS=ON \
		-DBUILD_VIEWER=OFF \
		-DBUILD_JAVA=OFF \
		-DENABLE_H264=OFF \
		-DENABLE_NETTLE=ON \
		-DENABLE_GNUTLS=ON \
		-DGETTEXT_MSGFMT_EXECUTABLE=$(shell command -v msgfmt)
	+$(MAKE) -C $(BUILD_WORK)/tigervnc
	+$(MAKE) -C $(BUILD_WORK)/tigervnc install \
		DESTDIR=$(BUILD_STAGE)/tigervnc
	# No ACLOCAL='aclocal -I <sysroot aclocal>' override: it outranks the tree's own
	# ACLOCAL_AMFLAGS=-I m4, so the sysroot's target libtool.m4 (2.4.7) beat the one
	# libtoolize just installed and libtool died with "Version mismatch error".
	# Procursus already exports ACLOCAL_PATH=<sysroot aclocal>, searched after m4/.
	# DRI3 off: Xvnc's DRI3 needs GBM and a /dev/dri render node, which iOS has not.
	cd $(BUILD_WORK)/tigervnc/unix/xserver && \
	autoreconf -fiv && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--with-pic \
		--without-dtrace \
		--disable-static \
		--disable-dri \
		--disable-dri2 \
		--disable-dri3 \
		--disable-glx \
		--disable-xinerama \
		--disable-xvfb \
		--disable-xnest \
		--disable-xorg \
		--disable-xwin \
		--disable-xephyr \
		--disable-xquartz \
		--disable-kdrive \
		--disable-config-hal \
		--disable-config-udev \
		--disable-systemd-logind \
		--with-sha1=libmd \
		--with-default-font-path="catalogue:$(MEMO_PREFIX)/etc/X11/fontpath.d,built-ins" \
		--with-xkb-path=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/X11/xkb \
		--with-xkb-output=$(MEMO_PREFIX)/var/lib/xkb \
		--with-xkb-bin-directory=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		--with-serverconfig-path=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg \
		$(TIGERVNC_CONFIGURE_FLAGS) \
		CFLAGS="$(CFLAGS) -I$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/pixman-1" \
		LIBS=-lz
	+cd $(BUILD_WORK)/tigervnc/unix/xserver && $(MAKE) TIGERVNC_SRCDIR=$(BUILD_WORK)/tigervnc
	+$(MAKE) -C $(BUILD_WORK)/tigervnc/unix/xserver install \
		DESTDIR=$(BUILD_STAGE)/tigervnc
	rm -f $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/protocol.txt
	rm -f $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/Xserver.1
	$(call AFTER_BUILD,copy)
endif

tigervnc-package: tigervnc-stage
# tigervnc.mk Package Structure
	rm -rf $(BUILD_DIST)/tigervnc-{standalone-server,xorg-extension,scraping-server,common}
	mkdir -p $(BUILD_DIST)/tigervnc-standalone-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_DIST)/tigervnc-common/{$(MEMO_PREFIX)/etc,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin} \
		$(BUILD_DIST)/tigervnc-scraping-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{libexec,bin} \
		$(BUILD_DIST)/tigervnc-xorg-extension/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/modules/extensions

# tigervnc.mk Prep tigervnc-standalone-server
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Xvnc \
		$(BUILD_DIST)/tigervnc-standalone-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

# tigervnc.mk Prep tigervnc-common
# (copy the contents: until 1.11.0+rootless5 these landed in etc/etc and libexec/libexec)
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)/etc/. $(BUILD_DIST)/tigervnc-common/$(MEMO_PREFIX)/etc
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/{vncconfig,vncpasswd} \
		$(BUILD_DIST)/tigervnc-common/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin

# tigervnc.mk Prep tigervnc-xorg-extension
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/modules/extensions/libvnc.so \
		$(BUILD_DIST)/tigervnc-xorg-extension/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xorg/modules/extensions

# tigervnc.mk Prep tigervnc-scraping-server
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/x0vncserver \
		$(BUILD_DIST)/tigervnc-scraping-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/
	cp -a $(BUILD_STAGE)/tigervnc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/. \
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
