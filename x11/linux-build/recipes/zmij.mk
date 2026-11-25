ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Shortest float-to-string conversion, for Ladybird. Static, linked into its executables, so it makes no deb.
SUBPROJECTS  += zmij
ZMIJ_VERSION := 1.2

zmij-setup: setup
	$(call GITHUB_ARCHIVE,vitaut,zmij,$(ZMIJ_VERSION),v$(ZMIJ_VERSION))
	$(call EXTRACT_TAR,zmij-$(ZMIJ_VERSION).tar.gz,zmij-$(ZMIJ_VERSION),zmij)

ifneq ($(wildcard $(BUILD_WORK)/zmij/.build_complete),)
zmij:
	@echo "Using previously built zmij."
else
zmij: zmij-setup
	# The constexpr tables have no explicit sizes, which older libc++/clang modes reject (upstream 5b87a80c60).
	sed -i 's/minor\[\] = {/minor[28] = {/; s/major\[\] = {/major[25] = {/; s/fixups\[\] = {/fixups[21] = {/' $(BUILD_WORK)/zmij/zmij.h
	cd $(BUILD_WORK)/zmij && cmake . $(DEFAULT_CMAKE_FLAGS) -DBUILD_SHARED_LIBS=OFF -DZMIJ_TEST=OFF -DZMIJ_EXAMPLE=OFF
	+$(MAKE) -C $(BUILD_WORK)/zmij install DESTDIR="$(BUILD_STAGE)/zmij"
	$(call AFTER_BUILD,copy)
endif

.PHONY: zmij
