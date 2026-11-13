ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libgtkintl: the proxy-libintl symbol shim (see gtkintl_shim.c), shipped as its own deb. GTK3 and GTK4
# relink onto it. -Wl,-reexport-lintl pulls in libintl.8 so real libintl_* still resolve, and the wrappers
# add the g_libintl_* names dyld needs.
#
# glib's build stages its bundled proxy-libintl (exports g_libintl_* only, install_name
# @rpath/libintl.dylib) into $(BUILD_BASE)/.../lib as libintl.8.dylib so GTK's own link resolves
# g_libintl_*. So build_base's libintl lacks the real gettext libintl_* the shim must reexport, and a bare
# -lintl against build_base fails ("Undefined symbols: _libintl_gettext"). Putting gettext's build_stage lib
# dir first makes -reexport-lintl record a reexport onto @rpath/libintl.8.dylib, the device's real gettext.

SUBPROJECTS        += libgtkintl
LIBGTKINTL_VERSION := 1.1
DEB_LIBGTKINTL_V   ?= $(LIBGTKINTL_VERSION)

libgtkintl-setup: setup

ifneq ($(wildcard $(BUILD_WORK)/libgtkintl/.build_complete),)
libgtkintl:
	@echo "Using previously built libgtkintl."
else
libgtkintl: libgtkintl-setup gettext
	mkdir -p $(BUILD_STAGE)/libgtkintl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	$(CC) $(CFLAGS) -dynamiclib -fno-common \
		-install_name @rpath/libgtkintl.dylib \
		$(BUILD_FIXES)/gtkintl_shim.c \
		-L$(BUILD_STAGE)/gettext/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-L$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -Wl,-reexport-lintl \
		-o $(BUILD_STAGE)/libgtkintl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libgtkintl.dylib
	ln -sf libgtkintl.dylib $(BUILD_STAGE)/libgtkintl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libintl.dylib
	$(call AFTER_BUILD,copy)
endif

libgtkintl-package: libgtkintl-stage
	# libgtkintl.mk Package Structure
	rm -rf $(BUILD_DIST)/libgtkintl
	mkdir -p $(BUILD_DIST)/libgtkintl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libgtkintl.mk Prep libgtkintl
	cp -a $(BUILD_STAGE)/libgtkintl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libgtkintl.dylib \
		$(BUILD_DIST)/libgtkintl/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libgtkintl.mk Sign
	$(call SIGN,libgtkintl,general.xml)

	# libgtkintl.mk Make .debs
	$(call PACK,libgtkintl,DEB_LIBGTKINTL_V)

	# libgtkintl.mk Build cleanup
	rm -rf $(BUILD_DIST)/libgtkintl

.PHONY: libgtkintl libgtkintl-package
