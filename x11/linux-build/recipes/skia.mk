ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Skia m148, the version Ladybird pins (vcpkg.json "skia 148"), as a static library in build_base.
# Ladybird links it into its executables, so it makes no deb.
#
# GN and ninja with the host's gn. xcode_sysroot skips Skia's only xcrun call. FreeType comes from
# our own sysroot and every codec, SVG, PDF and ICU piece is off (Ladybird uses none of them), so
# none of the third_party/externals checkouts is needed. The Metal backend is on.
SUBPROJECTS  += skia
SKIA_VERSION := 148
SKIA_COMMIT  := e7c90ecca9444fe09598f1630ab7cee2c0ee027a

SKIA_INCLUDE  = $(BUILD_STAGE)/skia/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/skia
SKIA_LIBDIR   = $(BUILD_STAGE)/skia/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

skia-setup: setup
	$(call GITHUB_ARCHIVE,google,skia,$(SKIA_COMMIT),$(SKIA_COMMIT))
	$(call EXTRACT_TAR,skia-$(SKIA_COMMIT).tar.gz,skia-$(SKIA_COMMIT),skia)
	$(call DO_PATCH,skia,skia,-p1)
	# GN's iOS archive rule calls a bare "libtool" and means Apple's, not the host's GNU one.
	mkdir -p $(BUILD_WORK)/skia/xios-shim
	ln -sf "$$(command -v $(GNU_HOST_TRIPLE)-libtool)" $(BUILD_WORK)/skia/xios-shim/libtool
	# The iOS config compiles for arm64 and arm64e; the rest of the tree is arm64 only.
	sed -i '/current_cpu == "arm64"/,/}/{/"-arch",/{N;/arm64e/d}}' $(BUILD_WORK)/skia/gn/skia/BUILD.gn
	! grep -q arm64e $(BUILD_WORK)/skia/gn/skia/BUILD.gn

ifneq ($(wildcard $(BUILD_WORK)/skia/.build_complete),)
skia:
	@echo "Using previously built skia."
else
skia: skia-setup freetype
	printf '%s\n' \
		'target_os="ios"' \
		'target_cpu="arm64"' \
		'ios_min_target="16.0"' \
		'xcode_sysroot="$(TARGET_SYSROOT)"' \
		'cc="$(CC)"' \
		'cxx="$(CXX)"' \
		'ar="$(AR)"' \
		'is_official_build=true' \
		'is_component_build=false' \
		'is_debug=false' \
		'skia_enable_ganesh=true' \
		'skia_enable_graphite=false' \
		'skia_use_metal=true' \
		'skia_use_gl=false' \
		'skia_use_vulkan=false' \
		'skia_use_dawn=false' \
		'skia_use_freetype=true' \
		'skia_use_system_freetype2=true' \
		'skia_system_freetype2_include_path="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/freetype2"' \
		'skia_use_freetype_zlib=false' \
		'skia_use_fontconfig=false' \
		'skia_use_harfbuzz=false' \
		'skia_use_icu=false' \
		'skia_use_expat=false' \
		'skia_use_zlib=false' \
		'skia_use_wuffs=false' \
		'skia_use_piex=false' \
		'skia_use_dng_sdk=false' \
		'skia_use_perfetto=false' \
		'skia_use_libpng_decode=false' \
		'skia_use_libpng_encode=false' \
		'skia_use_no_png_encode=true' \
		'skia_use_libjpeg_turbo_decode=false' \
		'skia_use_libjpeg_turbo_encode=false' \
		'skia_use_no_jpeg_encode=true' \
		'skia_use_jpeg_gainmaps=false' \
		'skia_use_libwebp_decode=false' \
		'skia_use_libwebp_encode=false' \
		'skia_use_no_webp_encode=true' \
		'skia_use_xps=false' \
		'skia_use_lua=false' \
		'skia_enable_pdf=false' \
		'skia_enable_svg=false' \
		'skia_enable_skottie=false' \
		'skia_enable_tools=false' \
		'skia_enable_spirv_validation=false' \
		'extra_cflags=["-DSKCMS_DLL"]' \
		'extra_cflags_cc=["-USK_HIDE_PATH_EDIT_METHODS"]' \
		> $(BUILD_WORK)/skia/xios-args.gn
	mkdir -p $(BUILD_WORK)/skia/out/ios
	cp $(BUILD_WORK)/skia/xios-args.gn $(BUILD_WORK)/skia/out/ios/args.gn
	cd $(BUILD_WORK)/skia && gn gen out/ios
	+cd $(BUILD_WORK)/skia && PATH="$(BUILD_WORK)/skia/xios-shim:$$PATH" ninja -C out/ios skia pathops modules/skcms
	mkdir -p $(SKIA_LIBDIR)/pkgconfig $(SKIA_INCLUDE)
	cp -a $(BUILD_WORK)/skia/out/ios/libskia.a $(SKIA_LIBDIR)/
	# The skia target leaves out PathOps, which LibWeb needs: add its objects.
	$(AR) rs $(SKIA_LIBDIR)/libskia.a $$(find $(BUILD_WORK)/skia/out/ios/obj/src/pathops -name '*.o')
	$(RANLIB) $(SKIA_LIBDIR)/libskia.a
	# Headers as Ladybird's own skia install lays them out: -I<prefix>/include/skia with
	# "include/..." stripped, plus skcms.
	cp -a $(BUILD_WORK)/skia/include/. $(SKIA_INCLUDE)/
	cd $(BUILD_WORK)/skia && find src modules -name '*.h' -exec cp --parents -t $(SKIA_INCLUDE) {} +
	cp -a $(BUILD_WORK)/skia/modules/skcms/skcms.h $(SKIA_INCLUDE)/
	cp -a $(BUILD_WORK)/skia/modules/skcms/src/*.h $(SKIA_INCLUDE)/src/
	grep -rlZ '#include "include/' $(SKIA_INCLUDE) | xargs -0 -r sed -i 's|#include "include/|#include "|g'
	printf '%s\n' \
		'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)' \
		'libdir=$${prefix}/lib' \
		'includedir=$${prefix}/include/skia' \
		'' \
		'Name: skia' \
		'Description: 2D graphics library (static, for Ladybird)' \
		'Version: $(SKIA_VERSION)' \
		'Libs: -L$${libdir} -lskia -lfreetype -lobjc -Wl,-framework,CoreFoundation -Wl,-framework,CoreGraphics -Wl,-framework,CoreText -Wl,-framework,ImageIO -Wl,-framework,Foundation -Wl,-framework,Metal -Wl,-framework,MobileCoreServices' \
		'Cflags: -I$${includedir} -DSK_GANESH -DSK_METAL' \
		> $(SKIA_LIBDIR)/pkgconfig/skia.pc
	$(call AFTER_BUILD,copy)
endif

.PHONY: skia
