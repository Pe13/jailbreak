ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Xios: 1.13.2 (Procursus: 1.11.1), for the compilers on the iPad (ROADMAP R24). Tests off:
# they would fetch googletest. Commands run through $(MEMO_PREFIX)/bin/sh (patch 0001: there is no /bin/sh).
SUBPROJECTS   += ninja
NINJA_VERSION := 1.13.2
DEB_NINJA_V   ?= $(NINJA_VERSION)+ios2

ninja-setup: setup
	$(call GITHUB_ARCHIVE,ninja-build,ninja,$(NINJA_VERSION),v$(NINJA_VERSION))
	$(call EXTRACT_TAR,ninja-$(NINJA_VERSION).tar.gz,ninja-$(NINJA_VERSION),ninja)
	$(call DO_PATCH,ninja,ninja,-p1)

ifneq ($(wildcard $(BUILD_WORK)/ninja/.build_complete),)
ninja:
	@echo "Using previously built ninja."
else
ninja: ninja-setup
	cd $(BUILD_WORK)/ninja && cmake -B build \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_CXX_FLAGS="$(CXXFLAGS) -DNINJA_SHELL='\"$(MEMO_PREFIX)/bin/sh\"'" \
		-DBUILD_TESTING=OFF
	+$(MAKE) -C $(BUILD_WORK)/ninja/build
	+$(MAKE) -C $(BUILD_WORK)/ninja/build install \
		DESTDIR="$(BUILD_STAGE)/ninja"
	$(call AFTER_BUILD)
endif

ninja-package: ninja-stage
	# ninja.mk Package Structure
	rm -rf $(BUILD_DIST)/ninja

	# ninja.mk Prep ninja
	cp -a $(BUILD_STAGE)/ninja $(BUILD_DIST)

	# ninja.mk Sign
	$(call SIGN,ninja,general.xml)

	# ninja.mk Make .debs
	$(call PACK,ninja,DEB_NINJA_V)

	# ninja.mk Build cleanup
	rm -rf $(BUILD_DIST)/ninja

.PHONY: ninja ninja-package
