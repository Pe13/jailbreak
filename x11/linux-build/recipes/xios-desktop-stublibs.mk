ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS                   += xios-desktop-stublibs
XIOS_DESKTOP_STUBLIBS_VERSION := 0.1.2
DEB_XIOS_DESKTOP_STUBLIBS_V   ?= $(XIOS_DESKTOP_STUBLIBS_VERSION)

xios-desktop-stublibs-setup: setup
	rm -rf $(BUILD_WORK)/xios-desktop-stublibs
	mkdir -p $(BUILD_WORK)/xios-desktop-stublibs/{gudev-stub,udev-stub,pwquality-stub,gsound-stub}
	cp -a $(XIOS_X11_DIR)/linux-build/gudev-stub/* $(BUILD_WORK)/xios-desktop-stublibs/gudev-stub/
	cp -a $(XIOS_X11_DIR)/linux-build/udev-stub/* $(BUILD_WORK)/xios-desktop-stublibs/udev-stub/
	cp -a $(XIOS_X11_DIR)/linux-build/pwquality-stub/* $(BUILD_WORK)/xios-desktop-stublibs/pwquality-stub/
	cp -a $(XIOS_X11_DIR)/linux-build/gsound-stub/* $(BUILD_WORK)/xios-desktop-stublibs/gsound-stub/

ifneq ($(wildcard $(BUILD_WORK)/xios-desktop-stublibs/.build_complete),)
xios-desktop-stublibs:
	@echo "Using previously built xios-desktop-stublibs."
else
xios-desktop-stublibs: xios-desktop-stublibs-setup glib2.0 libgtkintl
	mkdir -p $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig \
		$(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/gudev-1.0/gudev

	# 1. libgudev-1.0 stub
	$(CC) $(CFLAGS) -dynamiclib -fvisibility=default \
		-install_name @rpath/libgudev-1.0.0.dylib \
		-compatibility_version 1.0.0 -current_version 1.3.0 \
		-I$(BUILD_WORK)/xios-desktop-stublibs/gudev-stub \
		-I$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/glib-2.0 \
		-I$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/glib-2.0/include \
		$(BUILD_WORK)/xios-desktop-stublibs/gudev-stub/gudev-stub.c \
		-L$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-lgio-2.0 -lgobject-2.0 -lglib-2.0 \
		-o $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libgudev-1.0.0.dylib
	ln -sf libgudev-1.0.0.dylib $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libgudev-1.0.dylib
	cp -a $(BUILD_WORK)/xios-desktop-stublibs/gudev-stub/gudev/*.h $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/gudev-1.0/gudev/
	printf 'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)\nlibdir=$${prefix}/lib\nincludedir=$${prefix}/include\n\nName: gudev-1.0\nDescription: GUdev stub for iOS\nVersion: 238\nRequires: glib-2.0 gobject-2.0\nLibs: -L$${libdir} -lgudev-1.0\nCflags: -I$${includedir}/gudev-1.0\n' \
		> $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/gudev-1.0.pc

	# 2. libudev stub
	$(CC) $(CFLAGS) -dynamiclib -fvisibility=default \
		-install_name @rpath/libudev.1.dylib \
		-compatibility_version 1.0.0 -current_version 1.7.0 \
		-I$(BUILD_WORK)/xios-desktop-stublibs/udev-stub \
		$(BUILD_WORK)/xios-desktop-stublibs/udev-stub/udev-stub.c \
		-o $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libudev.1.dylib
	ln -sf libudev.1.dylib $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libudev.dylib
	cp -a $(BUILD_WORK)/xios-desktop-stublibs/udev-stub/libudev.h $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/
	printf 'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)\nlibdir=$${prefix}/lib\nincludedir=$${prefix}/include\n\nName: libudev\nDescription: libudev stub for iOS\nVersion: 251\nLibs: -L$${libdir} -ludev\nCflags: -I$${includedir}\n' \
		> $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/libudev.pc

	# 3. libpwquality stub
	$(CC) $(CFLAGS) -dynamiclib -fvisibility=default \
		-install_name @rpath/libpwquality.1.dylib \
		-compatibility_version 1.0.0 -current_version 1.4.5 \
		-I$(BUILD_WORK)/xios-desktop-stublibs/pwquality-stub \
		$(BUILD_WORK)/xios-desktop-stublibs/pwquality-stub/pwquality-stub.c \
		-o $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpwquality.1.dylib
	ln -sf libpwquality.1.dylib $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpwquality.dylib
	cp -a $(BUILD_WORK)/xios-desktop-stublibs/pwquality-stub/pwquality.h $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/
	printf 'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)\nlibdir=$${prefix}/lib\nincludedir=$${prefix}/include\n\nName: pwquality\nDescription: pwquality stub for iOS\nVersion: 1.4.5\nLibs: -L$${libdir} -lpwquality\nCflags: -I$${includedir}\n' \
		> $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/pwquality.pc

	# 4. libgsound stub
	$(CC) $(CFLAGS) -dynamiclib -fvisibility=default \
		-install_name @rpath/libgsound.0.dylib \
		-compatibility_version 1.0.0 -current_version 1.0.3 \
		-I$(BUILD_WORK)/xios-desktop-stublibs/gsound-stub \
		-I$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/glib-2.0 \
		-I$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/glib-2.0/include \
		$(BUILD_WORK)/xios-desktop-stublibs/gsound-stub/gsound-stub.c \
		-L$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-lgio-2.0 -lgobject-2.0 -lglib-2.0 \
		-o $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libgsound.0.dylib
	ln -sf libgsound.0.dylib $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libgsound.dylib
	cp -a $(BUILD_WORK)/xios-desktop-stublibs/gsound-stub/*.h $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/
	printf 'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)\nlibdir=$${prefix}/lib\nincludedir=$${prefix}/include\n\nName: gsound\nDescription: libgsound stub for iOS\nVersion: 1.0.3\nRequires: glib-2.0 gobject-2.0 gio-2.0\nLibs: -L$${libdir} -lgsound\nCflags: -I$${includedir}\n' \
		> $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/gsound.pc

	for f in $$(find $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -name "*.dylib"); do \
		$(I_N_T) -change @rpath/libintl.dylib @rpath/libgtkintl.dylib $$f 2>/dev/null || true; \
	done

	$(call AFTER_BUILD,copy)
endif

xios-desktop-stublibs-package: xios-desktop-stublibs-stage
	rm -rf $(BUILD_DIST)/xios-desktop-stublibs
	mkdir -p $(BUILD_DIST)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.dylib* \
		$(BUILD_DIST)/xios-desktop-stublibs/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	$(call SIGN,xios-desktop-stublibs,general.xml)
	$(call PACK,xios-desktop-stublibs,DEB_XIOS_DESKTOP_STUBLIBS_V)
	rm -rf $(BUILD_DIST)/xios-desktop-stublibs

.PHONY: xios-desktop-stublibs xios-desktop-stublibs-package
