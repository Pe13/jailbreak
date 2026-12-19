// dlopen-leaf: does dlopen() of a bare library name ("libfoo.1.dylib", no slash) search the
// caller's LC_RPATH, or only DYLD_LIBRARY_PATH and the fallback paths (/usr/local/lib,
// /usr/lib)? Firefox dlopens libavcodec.<N>.dylib (FFmpegRuntimeLinker), libEGL.dylib
// (GLLibraryEGL) and, from firefox patch 0018, @rpath/libpulse.0.dylib by such names.
// Build (cctools clang, the SDK the ports use):
//   $CC -arch arm64 -isysroot $SDK -miphoneos-version-min=16.0 -O2 dlopen-leaf.c -o dlopen-leaf \
//       -Wl,-rpath,/var/jb/usr/lib
//   ldid -S dlopen-leaf
// Run as mobile from /var/jb/var/mobile/tmp, with and without DYLD_LIBRARY_PATH:
//   env -u DYLD_LIBRARY_PATH ./dlopen-leaf; DYLD_LIBRARY_PATH=/var/jb/usr/lib ./dlopen-leaf
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
  const char* names[] = {
      "libavcodec.61.dylib",           // FFmpegRuntimeLinker's name
      "@rpath/libavcodec.61.dylib",    // the install name, through this binary's rpath
      "libpulse.0.dylib",              // leaf name
      "@rpath/libpulse.0.dylib",       // firefox patch 0018
      "/var/jb/usr/lib/libpulse.0.dylib",
      "libEGL.dylib",                  // GLLibraryEGL (ANGLE lives in /var/jb/lib/angle)
  };
  const char* dlp = getenv("DYLD_LIBRARY_PATH");
  printf("DYLD_LIBRARY_PATH=%s\n", dlp ? dlp : "(unset)");
  for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
    void* h = dlopen(names[i], RTLD_LAZY | RTLD_LOCAL);
    if (h) {
      Dl_info info = {0};
      void* sym = dlsym(h, "pa_context_new");
      if (!sym) sym = dlsym(h, "avcodec_version");
      if (!sym) sym = dlsym(h, "eglGetDisplay");
      if (sym) dladdr(sym, &info);
      printf("%-36s loaded (%s)\n", names[i], info.dli_fname ? info.dli_fname : "?");
      dlclose(h);
    } else {
      const char* e = dlerror();
      printf("%-36s FAILED: %s\n", names[i], e ? e : "?");
    }
  }
  return 0;
}
