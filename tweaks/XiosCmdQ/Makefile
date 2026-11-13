TARGET := iphone:clang:latest:15.0
# Restarting SpringBoard is needed for the hook to load, and installing it does that.
INSTALL_TARGET_PROCESSES = SpringBoard
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = XiosCmdQ
XiosCmdQ_FILES = Tweak.c
XiosCmdQ_CFLAGS = -fno-objc-arc
XiosCmdQ_FRAMEWORKS = CoreFoundation

include $(THEOS_MAKE_PATH)/tweak.mk
