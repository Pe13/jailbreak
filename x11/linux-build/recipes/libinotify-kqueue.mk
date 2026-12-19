ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libinotify-kqueue: the Linux inotify API (inotify_init1, inotify_add_watch, read() of
# struct inotify_event) on kqueue EVFILT_VNODE, the library the BSDs use. Generic: Noctalia
# needs it (config hot reload, desktop entries, icon themes; owner answer 10, 2026-12-09),
# dolphin/baloo could use it later. MIT. Release tarball, sha256 fetched 2026-12-09.
#
# Darwin limits (probe x11/linux-build/probes-ios-platform/inotify-kqueue.c, 2026-12-09):
# kqueue has no NOTE_OPEN/NOTE_CLOSE*, so IN_OPEN, IN_CLOSE_WRITE and IN_CLOSE_NOWRITE are
# never reported (a write still gives IN_MODIFY); directory renames give the names through a
# directory snapshot diff. One descriptor per watched file (O_EVTONLY).
#
# The header goes to include/libinotify/sys/inotify.h, not include/sys/: a plain
# <sys/inotify.h> in the sysroot would make other packages' configure checks (glib, KDE)
# switch to their inotify backends and then fail to link without -linotify. Consumers use
# pkg-config libinotify, whose Cflags point there.

SUBPROJECTS               += libinotify-kqueue
LIBINOTIFY_KQUEUE_VERSION := 20240724
LIBINOTIFY_KQUEUE_SHA256  := 5cc3fb7af407b17b7daa871cc98bb882716c4b5c296fadfb66bfe86c37cc599c
DEB_LIBINOTIFY_KQUEUE_V   ?= $(LIBINOTIFY_KQUEUE_VERSION)+ios1

libinotify-kqueue-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/libinotify-kqueue/libinotify-kqueue/releases/download/$(LIBINOTIFY_KQUEUE_VERSION)/libinotify-$(LIBINOTIFY_KQUEUE_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,libinotify-$(LIBINOTIFY_KQUEUE_VERSION).tar.gz,$(LIBINOTIFY_KQUEUE_SHA256))
	$(call EXTRACT_TAR,libinotify-$(LIBINOTIFY_KQUEUE_VERSION).tar.gz,libinotify-$(LIBINOTIFY_KQUEUE_VERSION),libinotify-kqueue)
	$(call DO_PATCH,libinotify-kqueue,libinotify-kqueue,-p1)

ifneq ($(wildcard $(BUILD_WORK)/libinotify-kqueue/.build_complete),)
libinotify-kqueue:
	@echo "Using previously built libinotify-kqueue."
else
libinotify-kqueue: libinotify-kqueue-setup
	# Patch 0001 changes configure.ac, so regenerate configure. The ik_cv_* answers are the
	# iPad's (probe above): all "no", which is also the patch's default.
	cd $(BUILD_WORK)/libinotify-kqueue && autoreconf -fi
	cd $(BUILD_WORK)/libinotify-kqueue && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--includedir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/libinotify \
		--disable-static \
		ik_cv_note_extend_on_move_to=no \
		ik_cv_note_extend_on_move_from=no \
		ik_cv_o_path=no \
		ik_cv_o_empty_path=no \
		ik_cv_at_empty_path=no
	+$(MAKE) -C $(BUILD_WORK)/libinotify-kqueue
	+$(MAKE) -C $(BUILD_WORK)/libinotify-kqueue install DESTDIR=$(BUILD_STAGE)/libinotify-kqueue
	$(call AFTER_BUILD,copy)
endif

libinotify-kqueue-package: libinotify-kqueue-stage
	rm -rf $(BUILD_DIST)/libinotify0 $(BUILD_DIST)/libinotify-dev
	mkdir -p $(BUILD_DIST)/libinotify0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libinotify-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	cp -a $(BUILD_STAGE)/libinotify-kqueue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libinotify.*.dylib \
		$(BUILD_DIST)/libinotify0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libinotify-kqueue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libinotify.dylib,pkgconfig} \
		$(BUILD_DIST)/libinotify-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libinotify-kqueue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{include,share} \
		$(BUILD_DIST)/libinotify-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	$(call SIGN,libinotify0,general.xml)
	$(call PACK,libinotify0,DEB_LIBINOTIFY_KQUEUE_V)
	$(call PACK,libinotify-dev,DEB_LIBINOTIFY_KQUEUE_V)
	rm -rf $(BUILD_DIST)/libinotify0 $(BUILD_DIST)/libinotify-dev

.PHONY: libinotify-kqueue libinotify-kqueue-package
