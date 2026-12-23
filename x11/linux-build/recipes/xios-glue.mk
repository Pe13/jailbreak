ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libxios_glue: shared iOS hardware, IOSurface, and Wayland/EGL glue library
# Consumed by Mutter (MetaBackendIOS) and iosc.

SUBPROJECTS       += xios-glue
XIOS_GLUE_VERSION := 1.0.0
DEB_XIOS_GLUE_V   ?= $(XIOS_GLUE_VERSION)+ios3

xios-glue-setup: setup
	rm -rf $(BUILD_WORK)/xios-glue
	mkdir -p $(BUILD_WORK)/xios-glue/src $(BUILD_WORK)/xios-glue/include
	cp $(XIOS_X11_DIR)/linux-build/patches/xios/xios_surface.c $(BUILD_WORK)/xios-glue/src/
	cp $(XIOS_X11_DIR)/linux-build/patches/xios/xios_surface.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/linux-build/patches/xios/xios_output_queue.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/wayland/xios_egl.c $(BUILD_WORK)/xios-glue/src/
	cp $(XIOS_X11_DIR)/wayland/xios_egl.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/wayland/xios_metal_sync.m $(BUILD_WORK)/xios-glue/src/
	cp $(XIOS_X11_DIR)/wayland/xios_metal_sync.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/apps/shared/XiosMetalEventBroker.m $(BUILD_WORK)/xios-glue/src/
	cp $(XIOS_X11_DIR)/apps/shared/XiosMetalEventBroker.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/apps/shared/XiosProtocol.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/wayland/xios_input_socket.c $(BUILD_WORK)/xios-glue/src/
	cp $(XIOS_X11_DIR)/wayland/xios_input_socket.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/wayland/xios_glue_defaults.c $(BUILD_WORK)/xios-glue/src/
	cp $(XIOS_X11_DIR)/wayland/xios-glue-stub.h $(BUILD_WORK)/xios-glue/include/
	cp $(XIOS_X11_DIR)/wayland/iosc-iosurface.xml $(BUILD_WORK)/xios-glue/

ifneq ($(wildcard $(BUILD_WORK)/xios-glue/.build_complete),)
xios-glue:
	@echo "Using previously built xios-glue."
else
xios-glue: xios-glue-setup xios-egl-shim mesa
	mkdir -p $(BUILD_WORK)/xios-glue/obj
	for f in $(BUILD_WORK)/xios-glue/src/*.c $(BUILD_WORK)/xios-glue/src/*.m; do \
		$(CC) $(CFLAGS) \
			-I$(BUILD_WORK)/xios-glue/include \
			-I$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
			-I$(BUILD_BASE)$(MEMO_PREFIX)/include \
			$(XIOS_ROOT_CFLAGS) -O2 -Wall -Wextra -Wno-unused-parameter \
			-c "$$f" -o "$(BUILD_WORK)/xios-glue/obj/$$(basename $$f).o" || exit 1; \
	done
	$(AR) rcs $(BUILD_WORK)/xios-glue/libxios_glue.a $(BUILD_WORK)/xios-glue/obj/*.o
	$(CC) $(CFLAGS) $(LDFLAGS) -dynamiclib \
		-install_name $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libxios_glue.dylib \
		$(BUILD_WORK)/xios-glue/obj/*.o \
		-L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -liosexec \
		-L$(BUILD_BASE)$(MEMO_PREFIX)/lib/angle -lEGL -lGLESv2 \
		-framework IOSurface -framework CoreFoundation -framework Foundation -framework Metal \
		-Wl,-rpath,$(MEMO_PREFIX)/lib/angle \
		-o $(BUILD_WORK)/xios-glue/libxios_glue.dylib
	rm -rf $(BUILD_STAGE)/xios-glue
	mkdir -p $(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig \
		$(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-glue \
		$(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/xios-glue/protocols
	cp $(BUILD_WORK)/xios-glue/libxios_glue.a $(BUILD_WORK)/xios-glue/libxios_glue.dylib \
		$(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp $(BUILD_WORK)/xios-glue/include/*.h \
		$(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-glue/
	cp $(BUILD_WORK)/xios-glue/iosc-iosurface.xml \
		$(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/xios-glue/protocols/
	printf 'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)\nexec_prefix=$${prefix}\nlibdir=$${prefix}/lib\nincludedir=$${prefix}/include\n\nName: xios-glue\nDescription: Shared iOS hardware and Wayland/EGL glue library\nVersion: $(XIOS_GLUE_VERSION)\nLibs: -L$${libdir} -lxios_glue\nCflags: -I$${includedir}/xios-glue\n' \
		> $(BUILD_STAGE)/xios-glue$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/xios-glue.pc
	mkdir -p $(XIOS_X11_DIR)/wayland/out/xios-glue-include
	cp -a $(BUILD_WORK)/xios-glue/libxios_glue.a $(XIOS_X11_DIR)/wayland/out/
	cp -a $(BUILD_WORK)/xios-glue/libxios_glue.dylib $(XIOS_X11_DIR)/wayland/out/
	cp -a $(BUILD_WORK)/xios-glue/include/*.h $(XIOS_X11_DIR)/wayland/out/xios-glue-include/
	$(call AFTER_BUILD,copy)
endif

xios-glue-package: xios-glue-stage
	rm -rf $(BUILD_DIST)/libxios-glue0 $(BUILD_DIST)/libxios-glue-dev
	mkdir -p $(BUILD_DIST)/libxios-glue0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libxios-glue-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/xios-glue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libxios_glue.dylib \
		$(BUILD_DIST)/libxios-glue0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/xios-glue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libxios_glue.a \
		$(BUILD_DIST)/libxios-glue-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/xios-glue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig \
		$(BUILD_DIST)/libxios-glue-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/xios-glue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libxios-glue-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/
	cp -a $(BUILD_STAGE)/xios-glue/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share \
		$(BUILD_DIST)/libxios-glue-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/
	$(call SIGN,libxios-glue0,general.xml)
	$(call PACK,libxios-glue0,DEB_XIOS_GLUE_V)
	$(call PACK,libxios-glue-dev,DEB_XIOS_GLUE_V)
	rm -rf $(BUILD_DIST)/libxios-glue0 $(BUILD_DIST)/libxios-glue-dev

.PHONY: xios-glue xios-glue-package
