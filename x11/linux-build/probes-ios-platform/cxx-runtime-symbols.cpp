// cxx-runtime-symbols: which libc++ runtime symbols does the iPad's /usr/lib/libc++.1.dylib
// (iOS 16.6, shared cache) export, and do the ones the wiki doubts actually work?
//   1. dlopen("/usr/lib/libc++.1.dylib") and dlsym every symbol listed in a file
//      (argv[1], one mangled name per line WITH the leading underscore as in a .tbd);
//      prints present/missing counts and every missing name.
//   2. calls what exists: floating-point std::to_chars (double, float, long double, with
//      chars_format and precision), std::pmr::new_delete_resource/get_default_resource
//      (allocate+deallocate through the vtable), null_memory_resource.
//      std::__1::__libcpp_verbose_abort is only looked up, never called (it aborts).
// Build (any SDK; this file declares what it calls by hand):
//   aarch64-apple-darwin-clang++ -arch arm64 -miphoneos-version-min=16.0 -std=c++20 \
//     -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk cxx-runtime-symbols.cpp -o cxxsym
//   ldid -S cxxsym
// Run as mobile from /var/jb/var/mobile/tmp/cxx:  ./cxxsym symbols.txt
#include <dlfcn.h>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <string>
#include <vector>

struct to_chars_result { char *ptr; int ec; };           // std::to_chars_result {char*; errc}
typedef to_chars_result (*tc_d)(char *, char *, double);
typedef to_chars_result (*tc_f)(char *, char *, float);
typedef to_chars_result (*tc_e)(char *, char *, long double);
typedef to_chars_result (*tc_dfmt)(char *, char *, double, int /*chars_format*/);
typedef to_chars_result (*tc_dfmtp)(char *, char *, double, int, int);

struct MR;                                               // std::pmr::memory_resource
// Itanium layout: vptr; slots 0,1 destructors; 2 do_allocate; 3 do_deallocate; 4 do_is_equal
typedef void *(*alloc_fn)(MR *, size_t, size_t);
typedef void (*dealloc_fn)(MR *, void *, size_t, size_t);
typedef MR *(*res_fn)();

static void *h;
static void *S(const char *mangled) { return dlsym(h, mangled); }

int main(int argc, char **argv) {
  h = dlopen("/usr/lib/libc++.1.dylib", RTLD_NOW);
  printf("dlopen libc++.1.dylib: %s\n", h ? "ok" : dlerror());
  if (!h) return 1;
  if (argc > 1) {
    FILE *f = fopen(argv[1], "r");
    char line[1024]; int present = 0, missing = 0;
    std::vector<std::string> miss;
    while (f && fgets(line, sizeof line, f)) {
      line[strcspn(line, "\n")] = 0;
      if (!line[0]) continue;
      if (dlsym(h, line + 1)) present++; else { missing++; miss.push_back(line); }
    }
    printf("symbols listed: %d  present: %d  missing: %d\n", present + missing, present, missing);
    for (auto &m : miss) printf("MISSING %s\n", m.c_str());
  }
  const char *names[] = {
    "_ZNSt3__18to_charsEPcS0_d", "_ZNSt3__18to_charsEPcS0_f", "_ZNSt3__18to_charsEPcS0_e",
    "_ZNSt3__13pmr20get_default_resourceEv", "_ZNSt3__13pmr19new_delete_resourceEv",
    "_ZNSt3__13pmr20null_memory_resourceEv", "_ZNSt3__13pmr25monotonic_buffer_resource11do_allocateEmm",
    "_ZTVNSt3__13pmr25monotonic_buffer_resourceE", "_ZTVNSt3__13pmr15memory_resourceE",
    "_ZNSt3__122__libcpp_verbose_abortEPKcz", "_ZTVNSt3__119bad_expected_accessIvEE",
    "_ZNKSt3__119bad_expected_accessIvE4whatEv", "_ZNSt3__113__hash_memoryEPKvm",
    "_ZNSt3__127__from_chars_floating_pointIdEENS_19__from_chars_resultIT_EEPKcS5_NS_12chars_formatE",
    "_ZNSt3__18to_charsEPcS0_dNS_12chars_formatE", "_ZNSt3__18to_charsEPcS0_dNS_12chars_formatEi",
    "_ZNSt3__14__fs10filesystem16filesystem_errorD1Ev" };
  for (auto n : names) printf("dlsym %-70s %s\n", n, S(n) ? "present" : "ABSENT");

  if (auto p = (tc_d)S("_ZNSt3__18to_charsEPcS0_d")) {
    char b[64]; memset(b, 0, sizeof b);
    auto r = p(b, b + 63, 1.5);  printf("to_chars(1.5)      ec=%d text='%.*s'\n", r.ec, (int)(r.ptr - b), b);
    memset(b, 0, sizeof b); r = p(b, b + 63, 0.1); printf("to_chars(0.1)      ec=%d text='%.*s'\n", r.ec, (int)(r.ptr - b), b);
    memset(b, 0, sizeof b); r = p(b, b + 63, 1e300); printf("to_chars(1e300)    ec=%d text='%.*s'\n", r.ec, (int)(r.ptr - b), b);
    memset(b, 0, sizeof b); r = p(b, b + 3, 123456.789); printf("to_chars(small buf) ec=%d (errc::value_too_large is EOVERFLOW = 84 on Darwin)\n", r.ec);
  }
  if (auto p = (tc_f)S("_ZNSt3__18to_charsEPcS0_f")) {
    char b[64]; memset(b, 0, sizeof b); auto r = p(b, b + 63, 2.25f);
    printf("to_chars(2.25f)    ec=%d text='%.*s'\n", r.ec, (int)(r.ptr - b), b);
  }
  if (auto p = (tc_dfmtp)S("_ZNSt3__18to_charsEPcS0_dNS_12chars_formatEi")) {
    char b[64]; memset(b, 0, sizeof b);
    auto r = p(b, b + 63, 3.14159, 2 /*chars_format::fixed*/, 2);
    printf("to_chars(3.14159, fixed, 2) ec=%d text='%.*s'\n", r.ec, (int)(r.ptr - b), b);
  }
  for (const char *rn : {"_ZNSt3__13pmr19new_delete_resourceEv", "_ZNSt3__13pmr20get_default_resourceEv"}) {
    if (auto g = (res_fn)S(rn)) {
      MR *r = g();
      void **vt = *(void ***)r;
      printf("%s -> %p vtable %p\n", rn, (void *)r, (void *)vt);
      auto a = (alloc_fn)vt[2]; auto d = (dealloc_fn)vt[3];
      void *m = a(r, 100, 16);
      if (m) { memset(m, 0xAB, 100); printf("  allocate(100,16) -> %p aligned16=%d, wrote 100 bytes\n", m, ((uintptr_t)m & 15) == 0); d(r, m, 100, 16); printf("  deallocate ok\n"); }
      else printf("  allocate returned null\n");
    }
  }
  return 0;
}
