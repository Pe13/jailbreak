ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# SFML 3.1 for the Xios desktop (ROADMAP R25, step 1): the X11 backend under the iosc
# desktop's Xwayland, desktop OpenGL through GLX on Mesa's libGL (software), sound through
# PulseAudio. SFML has no Wayland backend upstream (its FAQ: Wayland desktops run it
# through XWayland). Xwayland runs under iosc, and kwin (+ios17 and later) and mutter
# are built with it too (ROADMAP.md, "GPU X11 programs and Xwayland everywhere"), so
# SFML can run there too (it was tested only under iosc).
#   - Patch 0001 makes an iOS target the Unix X11 desktop (SFML_SYSTEM_XIOS, -DSFML_XIOS=ON)
#     instead of UIKit, as guide 8.73 says for desktop apps.
#   - System libraries for FreeType, HarfBuzz, FLAC and Vorbis. mbedTLS (no Procursus
#     package) with libssh2 and SheenBidi (never packaged) are the copies SFML's CMake
#     fetches (mbedTLS and libssh2 pinned by sha256, SheenBidi by tag), linked in statically.
#   - libiosexec.h (pulled in by build_base's stdlib.h) defines `system` as ie_system,
#     which renames sf::Event's `system` key field in some files only. SFML runs no
#     programs, so its C++ is built with LIBIOSEXEC_INTERNAL (no libiosexec macros).
#   - FindOpenGL on APPLE looks for OpenGL.framework: point it at Mesa's libGL.
#   - The examples are built (not packaged) for testing on the iPad.

SUBPROJECTS    += sfml
SFML_VERSION   := 3.1.0
SFML_SOVERSION := 3.1
DEB_SFML_V     ?= $(SFML_VERSION)+ios4
SFML_PREFIX    := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
SFML_MODULES   := system window graphics audio network

sfml-setup: setup
	$(call GITHUB_ARCHIVE,SFML,SFML,$(SFML_VERSION),$(SFML_VERSION))
	$(call EXTRACT_TAR,SFML-$(SFML_VERSION).tar.gz,SFML-$(SFML_VERSION),sfml)
	$(call DO_PATCH,sfml,sfml,-p1)

ifneq ($(wildcard $(BUILD_WORK)/sfml/.build_complete),)
sfml:
	@echo "Using previously built sfml."
else
sfml: sfml-setup libx11 libxrandr libxcursor libxi mesa freetype harfbuzz flac libvorbis libogg pulseaudio
	rm -rf $(BUILD_WORK)/sfml/build
	cd $(BUILD_WORK)/sfml && cmake -B build -G Ninja \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_OSX_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET) \
		-DCMAKE_BUILD_TYPE=Release \
		-DBUILD_SHARED_LIBS=ON \
		-DCMAKE_CXX_FLAGS="$(CXXFLAGS) -DLIBIOSEXEC_INTERNAL" \
		-DSFML_XIOS=ON \
		-DSFML_USE_SYSTEM_DEPS=ON \
		-DSFML_BUILD_EXAMPLES=ON \
		-DSFML_BUILD_TEST_SUITE=OFF \
		-DSFML_BUILD_DOC=OFF \
		-DSFML_INSTALL_PKGCONFIG_FILES=ON \
		-DSFML_CA_PATH=$(MEMO_PREFIX)/etc/ssl/certs \
		-DOPENGL_INCLUDE_DIR=$(BUILD_BASE)$(SFML_PREFIX)/include \
		-DOPENGL_gl_LIBRARY=$(BUILD_BASE)$(SFML_PREFIX)/lib/libGL.dylib \
		-DCMAKE_INSTALL_NAME_DIR=$(SFML_PREFIX)/lib \
		-DCMAKE_INSTALL_RPATH=$(SFML_PREFIX)/lib
	# Patch 0001 took the Unix branches: X11 window code and the PulseAudio backend.
	grep -q 'WindowImplX11.cpp' $(BUILD_WORK)/sfml/build/build.ninja
	grep -q 'GlxContext.cpp' $(BUILD_WORK)/sfml/build/build.ninja
	+ninja -C $(BUILD_WORK)/sfml/build
	+DESTDIR=$(BUILD_STAGE)/sfml ninja -C $(BUILD_WORK)/sfml/build install
	# The bundled mbedTLS and libssh2 install themselves too. They are linked into
	# libsfml-network and must not reach build_base (Procursus has its own libssh2).
	cd $(BUILD_STAGE)/sfml$(SFML_PREFIX) && rm -rf include/mbedtls include/psa include/libssh2*.h \
		lib/libmbed*.a lib/libssh2.a lib/cmake/MbedTLS lib/cmake/libssh2 \
		lib/pkgconfig/mbed*.pc lib/pkgconfig/libssh2.pc
	# libssh2's docs land in share/doc/SFML: keep its licence, add mbedTLS's (only in the
	# stage: PACK drops share/doc from every package, as for all of Procursus).
	cd $(BUILD_STAGE)/sfml$(SFML_PREFIX)/share/doc/SFML && mv COPYING libssh2-COPYING && \
		rm -f AUTHORS BINDINGS.md HACKING.md NEWS README RELEASE-NOTES && \
		cp $(BUILD_WORK)/sfml/build/_deps/mbedtls-src/LICENSE mbedtls-LICENSE
	! find $(BUILD_STAGE)/sfml -type f | grep -viE 'sfml'
	# The examples, with their resources, for testing on the iPad (not packaged).
	rm -rf $(BUILD_WORK)/sfml/xios-examples && mkdir -p $(BUILD_WORK)/sfml/xios-examples
	cd $(BUILD_WORK)/sfml && for d in examples/*/; do \
		n=$$(basename $$d); [ -x build/bin/$$n ] || continue; \
		mkdir -p xios-examples/$$n && cp build/bin/$$n xios-examples/$$n/; \
		[ -d $$d/resources ] && cp -a $$d/resources xios-examples/$$n/ || true; \
	done
	$(call AFTER_BUILD,copy)
endif

sfml-package: sfml
	# sfml.mk Package Structure
	rm -rf $(BUILD_DIST)/libsfml-*
	for m in $(SFML_MODULES); do \
		mkdir -p $(BUILD_DIST)/libsfml-$${m}$(SFML_SOVERSION)$(SFML_PREFIX)/lib && \
		cp -a $(BUILD_STAGE)/sfml$(SFML_PREFIX)/lib/libsfml-$${m}.$(SFML_SOVERSION)*.dylib \
			$(BUILD_DIST)/libsfml-$${m}$(SFML_SOVERSION)$(SFML_PREFIX)/lib/ || exit 1; \
	done
	mkdir -p $(BUILD_DIST)/libsfml-dev$(SFML_PREFIX)/lib
	cp -a $(BUILD_STAGE)/sfml$(SFML_PREFIX)/include $(BUILD_DIST)/libsfml-dev$(SFML_PREFIX)
	cp -a $(BUILD_STAGE)/sfml$(SFML_PREFIX)/lib/{cmake,pkgconfig} $(BUILD_DIST)/libsfml-dev$(SFML_PREFIX)/lib
	for m in $(SFML_MODULES); do \
		cp -a $(BUILD_STAGE)/sfml$(SFML_PREFIX)/lib/libsfml-$$m.dylib $(BUILD_DIST)/libsfml-dev$(SFML_PREFIX)/lib/; \
	done

	# sfml.mk Sign
	$(call SIGN,libsfml-system$(SFML_SOVERSION),general.xml)
	$(call SIGN,libsfml-window$(SFML_SOVERSION),general.xml)
	$(call SIGN,libsfml-graphics$(SFML_SOVERSION),general.xml)
	$(call SIGN,libsfml-audio$(SFML_SOVERSION),general.xml)
	$(call SIGN,libsfml-network$(SFML_SOVERSION),general.xml)

	# sfml.mk Make .debs
	$(call PACK,libsfml-system$(SFML_SOVERSION),DEB_SFML_V)
	$(call PACK,libsfml-window$(SFML_SOVERSION),DEB_SFML_V)
	$(call PACK,libsfml-graphics$(SFML_SOVERSION),DEB_SFML_V)
	$(call PACK,libsfml-audio$(SFML_SOVERSION),DEB_SFML_V)
	$(call PACK,libsfml-network$(SFML_SOVERSION),DEB_SFML_V)
	$(call PACK,libsfml-dev,DEB_SFML_V)

	# sfml.mk Build cleanup
	rm -rf $(BUILD_DIST)/libsfml-*

.PHONY: sfml sfml-package
