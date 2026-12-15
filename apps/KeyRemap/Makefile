TARGET := iphone:clang:latest:15.0
ARCHS = arm64
# A jailbreak app (deb, /var/jb/Applications), not a TrollStore one: its Fn layer needs the
# helper LaunchDaemon. Packaged by the Procursus recipe com.pe13.keyremap.mk.
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = KeyRemap

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KeyRemap

KeyRemap_FILES = main.m KRAppDelegate.m KRRootViewController.m KRHID.m KRKeyNames.m KRStore.m KRRoot.m KRTestViewController.m
KeyRemap_FRAMEWORKS = UIKit CoreGraphics IOKit
KeyRemap_CFLAGS = -fobjc-arc
# HID admin and monitor clients (live remap, key capture), write access to iOS's keyboard
# settings, and persona override to run keyremapd as root (to add or remove its LaunchDaemon).
KeyRemap_CODESIGN_FLAGS = -Sentitlements.plist

# The Fn-layer helper; the app adds or removes its LaunchDaemon.
TOOL_NAME = keyremapd
keyremapd_FILES = helper/main.m
keyremapd_FRAMEWORKS = Foundation CoreFoundation IOKit
keyremapd_CFLAGS = -fobjc-arc
keyremapd_CODESIGN_FLAGS = -Shelper/entitlements.plist
keyremapd_INSTALL_PATH = /usr/libexec

include $(THEOS_MAKE_PATH)/application.mk
include $(THEOS_MAKE_PATH)/tool.mk
