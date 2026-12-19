ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# JSON for Modern C++, header-only. Needed by noctalia (ROADMAP R29, niri-noctalia.md).
# Upstream's release tarball (json.tar.xz) is signed but has no published hash; the sha256
# below is the one fetched on 2026-12-08.

SUBPROJECTS           += nlohmann-json
NLOHMANN_JSON_VERSION := 3.12.0
NLOHMANN_JSON_SHA256  := 42f6e95cad6ec532fd372391373363b62a14af6d771056dbfc86160e6dfff7aa
DEB_NLOHMANN_JSON_V   ?= $(NLOHMANN_JSON_VERSION)+ios1

nlohmann-json-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/nlohmann-json-$(NLOHMANN_JSON_VERSION).tar.xz,https://github.com/nlohmann/json/releases/download/v$(NLOHMANN_JSON_VERSION)/json.tar.xz)
	$(call CHECKSUM_VERIFY,sha256,nlohmann-json-$(NLOHMANN_JSON_VERSION).tar.xz,$(NLOHMANN_JSON_SHA256))
	$(call EXTRACT_TAR,nlohmann-json-$(NLOHMANN_JSON_VERSION).tar.xz,json,nlohmann-json)

ifneq ($(wildcard $(BUILD_WORK)/nlohmann-json/.build_complete),)
nlohmann-json:
	@echo "Using previously built nlohmann-json."
else
nlohmann-json: nlohmann-json-setup
	cd $(BUILD_WORK)/nlohmann-json && cmake -B build . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DJSON_BuildTests=OFF \
		-DJSON_Install=ON \
		-DJSON_MultipleHeaders=ON
	+$(MAKE) -C $(BUILD_WORK)/nlohmann-json/build install \
		DESTDIR="$(BUILD_STAGE)/nlohmann-json"
	$(call AFTER_BUILD,copy)
endif

nlohmann-json-package: nlohmann-json-stage
	rm -rf $(BUILD_DIST)/nlohmann-json3-dev
	mkdir -p $(BUILD_DIST)/nlohmann-json3-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/nlohmann-json/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{include,share} \
		$(BUILD_DIST)/nlohmann-json3-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	# Headers only: nothing to sign.
	$(call PACK,nlohmann-json3-dev,DEB_NLOHMANN_JSON_V)
	rm -rf $(BUILD_DIST)/nlohmann-json3-dev

.PHONY: nlohmann-json nlohmann-json-package
