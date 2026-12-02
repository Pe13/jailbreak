// ports-frameworks: do the Apple frameworks that port patches call "missing on iOS" exist on
// iOS 16.6, and do their entry points work?
//   SystemConfiguration  (python3.14 0004: "_scproxy wraps SystemConfiguration, which iOS lacks")
//   CoreServices         (exempi.mk: "no -framework CoreServices, which iOS lacks")
//   DiskArbitration      (kio.mk: "macOS DiskArbitration branch is unavailable in the iPhoneOS SDK")
//   OpenGL.framework     (libepoxy 0002/recipe: "iOS has no OpenGL.framework")
//   BrowserEngineCore    (firefox 0004: be_memory_inline_jit_restrict_* "are iOS 17.4 APIs")
// Build:  aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//           -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -framework CoreFoundation \
//           ports-frameworks.c -o ports-frameworks && ldid -S ports-frameworks
// Run:    su mobile -c '/var/jb/var/mobile/tmp/ports/ports-frameworks'
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>

static void *lib(const char *path) {
  void *h = dlopen(path, RTLD_NOW);
  printf("dlopen %-62s %s\n", path, h ? "OK" : dlerror());
  return h;
}
static void show(const char *what, CFTypeRef o) {
  char buf[600] = "(null)";
  if (o) { CFStringRef d = CFCopyDescription(o); CFStringGetCString(d, buf, sizeof buf, kCFStringEncodingUTF8); CFRelease(d); }
  for (char *p = buf; *p; p++) if (*p == '\n') *p = ' ';
  printf("  %s = %.400s\n", what, buf);
}

int main(void) {
  void *sc = lib("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration");
  if (sc) {
    CFDictionaryRef (*prox)(void *) = dlsym(sc, "SCDynamicStoreCopyProxies");
    printf("  SCDynamicStoreCopyProxies: %s\n", prox ? "PRESENT" : "absent");
    if (prox) show("proxies", prox(NULL));
    CFStringRef (*cn)(void *, void *, void *) = dlsym(sc, "SCDynamicStoreCopyComputerName");
    printf("  SCDynamicStoreCopyComputerName: %s\n", cn ? "PRESENT" : "absent");
    if (cn) show("computer name", cn(NULL, NULL, NULL));
  }
  void *cs = lib("/System/Library/Frameworks/CoreServices.framework/CoreServices");
  if (cs) printf("  LSCopyDefaultApplicationURLForURL: %s\n", dlsym(cs, "LSCopyDefaultApplicationURLForURL") ? "PRESENT" : "absent");
  void *da = lib("/System/Library/Frameworks/DiskArbitration.framework/DiskArbitration");
  if (da) {
    void *(*mk)(void *) = dlsym(da, "DASessionCreate");
    printf("  DASessionCreate: %s\n", mk ? "PRESENT" : "absent");
    if (mk) { void *s = mk(NULL); printf("  DASessionCreate(NULL) = %p\n", s); }
  }
  lib("/System/Library/Frameworks/OpenGL.framework/OpenGL");
  lib("/System/Library/Frameworks/OpenGLES.framework/OpenGLES");
  lib("/System/Library/Frameworks/Carbon.framework/Carbon");
  void *be = lib("/System/Library/Frameworks/BrowserEngineCore.framework/BrowserEngineCore");
  if (be) {
    const char *names[] = {"be_memory_inline_jit_restrict_rwx_to_rw_with_witness",
                           "be_memory_inline_jit_restrict_rwx_to_rx_with_witness",
                           "be_memory_inline_jit_restrict_with_witness_supported", 0};
    for (int i = 0; names[i]; i++) printf("  %s: %s\n", names[i], dlsym(be, names[i]) ? "PRESENT" : "absent");
    int (*sup)(void) = dlsym(be, "be_memory_inline_jit_restrict_with_witness_supported");
    if (sup) printf("  ..._supported() = %d\n", sup());
    void (*rw)(void) = dlsym(be, "be_memory_inline_jit_restrict_rwx_to_rw_with_witness");
    void (*rx)(void) = dlsym(be, "be_memory_inline_jit_restrict_rwx_to_rx_with_witness");
    void *m = mmap(0, 16384, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANON | MAP_JIT, -1, 0);
    printf("  mmap(MAP_JIT RWX) = %p errno=%d (%s)\n", m, m == MAP_FAILED ? errno : 0, m == MAP_FAILED ? strerror(errno) : "");
    if (m != MAP_FAILED && rw && rx) {
      rw(); ((volatile char *)m)[0] = 0x42; rx();
      printf("  rw/write/rx sequence completed, byte=0x%x\n", ((volatile unsigned char *)m)[0]);
    }
  }
  return 0;
}
