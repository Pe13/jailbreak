// jg-macros: build probe for apple-target-in-upstream-code.md "Compiler macros": which of __APPLE__, __MACH__,
// __unix__, TARGET_OS_OSX, TARGET_OS_IPHONE, TARGET_OS_IOS, __MAC_OS_X_VERSION_MIN_REQUIRED are defined with an iOS target.
// Build (nothing runs): dump every macro the compiler defines for this file plus <TargetConditionals.h>, then filter:
//   CC="aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot <SDK>"
//   $CC -dM -E jg-macros.c | grep -E ' (__APPLE__|__MACH__|__unix__|__unix|__linux__|TARGET_OS_(OSX|MAC|IPHONE|IOS)|__MAC_OS_X_VERSION_MIN_REQUIRED|__ENVIRONMENT_IPHONE_OS_VERSION_MIN_REQUIRED__) ' | sort
// Then check "ifdef TARGET_OS_OSX" with:  printf '#include <TargetConditionals.h>\n#ifdef TARGET_OS_OSX\nDEFINED\n#endif\n' | $CC -E -x c - | grep DEFINED
// Results (run for both SDKs): jg-macros-results-2026-12-02.txt
#include <TargetConditionals.h>
