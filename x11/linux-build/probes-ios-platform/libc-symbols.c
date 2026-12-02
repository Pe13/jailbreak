// libc-symbols: are the C library symbols the wiki calls "missing" really absent on iOS 16.6,
// or only undeclared in the SDK headers? Each is found with dlsym (no header declaration is
// used: everything is called through a function pointer) and then called.
//   C11 uchar (mbrtoc16/c16rtomb/mbrtoc32/c32rtomb), C11 threads (thrd_*, mtx_*, cnd_*,
//   call_once, tss_*), bswap_*, kIOMainPortDefault vs kIOMasterPortDefault, iconv_open,
//   newlocale/freelocale/uselocale, uuid_*, sem_init / sem_open.
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//          -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk libc-symbols.c -o libc-symbols
// Sign: ldid -S libc-symbols     Run: su mobile -c ./libc-symbols  (from /var/jb/var/mobile/tmp/<dir>)
#include <dlfcn.h>
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <semaphore.h>
#include <wchar.h>
#include <unistd.h>
#include <mach/mach.h>

static void *sym(const char *n, const char *lib) {
  void *h = lib ? dlopen(lib, RTLD_NOW) : RTLD_DEFAULT;
  void *p = dlsym(h, n);
  Dl_info di; const char *where = "";
  if (p && dladdr(p, &di) && di.dli_fname) where = di.dli_fname;
  printf("dlsym %-22s %s %s\n", n, p ? "FOUND" : "absent", where);
  return p;
}

// ---- C11 threads through function pointers (thrd_t = pthread_t on Apple? we don't know: use
// a generic 8-byte slot).
typedef struct { uint64_t a[8]; } blob;
static int thr_body(void *arg) { *(int *)arg += 41; return 7; }
static int once_n;
static void once_fn(void) { once_n++; }
static int dtor_n;
static void tss_dtor(void *p) { dtor_n++; }
typedef struct { blob m, c; int ready; } shared;
static shared S;
static int (*p_mtx_lock)(void *), (*p_mtx_unlock)(void *), (*p_cnd_wait)(void *, void *),
    (*p_cnd_signal)(void *);
static int waiter(void *arg) {
  p_mtx_lock(&S.m);
  while (!S.ready) p_cnd_wait(&S.c, &S.m);
  p_mtx_unlock(&S.m);
  return 5;
}

int main(void) {
  printf("== uchar (C11)\n");
  size_t (*mbrtoc16_)(uint16_t *, const char *, size_t, mbstate_t *) = sym("mbrtoc16", 0);
  size_t (*c16rtomb_)(char *, uint16_t, mbstate_t *) = sym("c16rtomb", 0);
  size_t (*mbrtoc32_)(uint32_t *, const char *, size_t, mbstate_t *) = sym("mbrtoc32", 0);
  size_t (*c32rtomb_)(char *, uint32_t, mbstate_t *) = sym("c32rtomb", 0);
  if (mbrtoc32_) {
    // U+00E9 (2 bytes), U+20AC (3), U+1F600 (4). Needs a UTF-8 locale, so test C locale and
    // what setlocale gives.
    extern char *setlocale(int, const char *);
    printf("setlocale(LC_ALL,\"\") = %s\n", setlocale(0 /*LC_ALL*/, ""));
    printf("setlocale(LC_CTYPE,\"en_US.UTF-8\") = %s\n", setlocale(2 /*LC_CTYPE*/, "en_US.UTF-8"));
    const char *s = "\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80";
    mbstate_t st; memset(&st, 0, sizeof st);
    const char *p = s; size_t left = strlen(s);
    while (left) {
      uint32_t c = 0; size_t r = mbrtoc32_(&c, p, left, &st);
      printf("mbrtoc32 -> r=%zd c=U+%04X\n", (ssize_t)r, c);
      if (r == (size_t)-1 || r == (size_t)-2 || r == 0) break;
      p += r; left -= r;
    }
    char out[8]; memset(&st, 0, sizeof st);
    size_t r = c32rtomb_(out, 0x1F600, &st);
    printf("c32rtomb(U+1F600) -> %zd bytes: %02x %02x %02x %02x\n", (ssize_t)r,
           (unsigned char)out[0], (unsigned char)out[1], (unsigned char)out[2], (unsigned char)out[3]);
    // mbrtowc/wcrtomb comparison (what the shim uses)
    wchar_t w = 0; memset(&st, 0, sizeof st);
    r = mbrtowc(&w, "\xf0\x9f\x98\x80", 4, &st);
    printf("mbrtowc(U+1F600 utf8) -> r=%zd w=U+%X (sizeof wchar_t=%zu)\n", (ssize_t)r, (unsigned)w, sizeof(wchar_t));
  }
  if (mbrtoc16_) {
    mbstate_t st; memset(&st, 0, sizeof st);
    uint16_t c = 0; size_t r = mbrtoc16_(&c, "\xf0\x9f\x98\x80", 4, &st);
    printf("mbrtoc16(U+1F600) -> r=%zd c=0x%04X\n", (ssize_t)r, c);
    r = mbrtoc16_(&c, "\xf0\x9f\x98\x80", 4, &st);
    printf("mbrtoc16 (2nd, low surrogate) -> r=%zd c=0x%04X\n", (ssize_t)r, c);
  }
  if (c16rtomb_) {
    mbstate_t st; memset(&st, 0, sizeof st); char out[8] = {0};
    size_t r = c16rtomb_(out, 0x00E9, &st);
    printf("c16rtomb(U+00E9) -> %zd: %02x %02x\n", (ssize_t)r, (unsigned char)out[0], (unsigned char)out[1]);
  }

  printf("== threads (C11)\n");
  const char *names[] = {"thrd_create","thrd_join","thrd_current","thrd_sleep","thrd_yield","mtx_init","mtx_lock","mtx_unlock","mtx_destroy","cnd_init","cnd_wait","cnd_signal","cnd_broadcast","call_once","tss_create","tss_get","tss_set","tss_delete"};
  for (unsigned i = 0; i < sizeof names / sizeof *names; i++) sym(names[i], 0);
  int (*thrd_create_)(void *, int (*)(void *), void *) = dlsym(RTLD_DEFAULT, "thrd_create");
  int (*thrd_join_)(blob *, int *) = dlsym(RTLD_DEFAULT, "thrd_join");
  int (*mtx_init_)(void *, int) = dlsym(RTLD_DEFAULT, "mtx_init");
  p_mtx_lock = dlsym(RTLD_DEFAULT, "mtx_lock");
  p_mtx_unlock = dlsym(RTLD_DEFAULT, "mtx_unlock");
  int (*cnd_init_)(void *) = dlsym(RTLD_DEFAULT, "cnd_init");
  p_cnd_wait = dlsym(RTLD_DEFAULT, "cnd_wait");
  p_cnd_signal = dlsym(RTLD_DEFAULT, "cnd_signal");
  void (*call_once_)(void *, void (*)(void)) = dlsym(RTLD_DEFAULT, "call_once");
  int (*tss_create_)(void *, void (*)(void *)) = dlsym(RTLD_DEFAULT, "tss_create");
  if (thrd_create_ && thrd_join_) {
    blob t; memset(&t, 0, sizeof t); int arg = 1, res = -1;
    int r = thrd_create_(&t, thr_body, &arg);
    int j = thrd_join_(&t, &res);
    printf("thrd_create=%d thrd_join=%d arg=%d res=%d\n", r, j, arg, res);
  }
  if (mtx_init_ && cnd_init_ && p_mtx_lock) {
    memset(&S, 0, sizeof S);
    int a = mtx_init_(&S.m, 0), b = cnd_init_(&S.c);
    printf("mtx_init=%d cnd_init=%d\n", a, b);
    if (thrd_create_ && thrd_join_) {
      blob t; memset(&t, 0, sizeof t);
      thrd_create_(&t, waiter, 0);
      usleep(100000);
      p_mtx_lock(&S.m); S.ready = 1; p_cnd_signal(&S.c); p_mtx_unlock(&S.m);
      int res = -1; thrd_join_(&t, &res);
      printf("cnd_wait/cnd_signal handshake: waiter returned %d\n", res);
    }
  }
  if (call_once_) {
    long flag[4] = {0}; call_once_(flag, once_fn); call_once_(flag, once_fn);
    printf("call_once ran %d time(s)\n", once_n);
  }
  if (tss_create_) { blob k; memset(&k,0,sizeof k); int r = tss_create_(&k, tss_dtor); printf("tss_create=%d\n", r); }

  printf("== byteswap\n");
  sym("bswap_16", 0); sym("bswap_32", 0); sym("bswap_64", 0); sym("__bswap_32", 0);
  sym("OSSwapInt32", 0); sym("_OSSwapInt32", 0);

  printf("== IOKit port constants\n");
  void *io = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
  printf("dlopen IOKit: %s\n", io ? "ok" : dlerror());
  mach_port_t *mp = io ? dlsym(io, "kIOMainPortDefault") : 0;
  mach_port_t *msp = io ? dlsym(io, "kIOMasterPortDefault") : 0;
  printf("kIOMainPortDefault   %s value=%u\n", mp ? "FOUND" : "absent", mp ? *mp : 0);
  printf("kIOMasterPortDefault %s value=%u\n", msp ? "FOUND" : "absent", msp ? *msp : 0);
  kern_return_t (*IOMainPort_)(mach_port_t, mach_port_t *) = io ? dlsym(io, "IOMainPort") : 0;
  kern_return_t (*IOMasterPort_)(mach_port_t, mach_port_t *) = io ? dlsym(io, "IOMasterPort") : 0;
  printf("IOMainPort %s IOMasterPort %s\n", IOMainPort_ ? "FOUND" : "absent", IOMasterPort_ ? "FOUND" : "absent");
  if (IOMainPort_) { mach_port_t p = 0; kern_return_t k = IOMainPort_(0, &p); printf("IOMainPort(0) -> kr=%d port=%u\n", k, p); }

  printf("== iconv\n");
  void *(*io_)(const char *, const char *) = sym("iconv_open", 0);
  void *h1 = dlopen("/usr/lib/libSystem.B.dylib", RTLD_NOW);
  Dl_info di;
  printf("iconv_open in libSystem.B handle: %s\n", dlsym(h1, "iconv_open") ? "FOUND" : "absent");
  void *lh = dlopen("/usr/lib/libiconv.2.dylib", RTLD_NOW);
  printf("dlopen libiconv.2.dylib: %s\n", lh ? "ok" : dlerror());
  void *(*iopen)(const char *, const char *) = lh ? dlsym(lh, "iconv_open") : 0;
  size_t (*ic)(void *, char **, size_t *, char **, size_t *) = lh ? dlsym(lh, "iconv") : 0;
  if (!iopen && lh) { iopen = dlsym(lh, "libiconv_open"); ic = dlsym(lh, "libiconv"); }
  printf("libiconv iconv_open=%p (%s)\n", (void *)iopen, dlsym(lh, "iconv_open") ? "iconv_open" : "libiconv_open");
  if (iopen && ic) {
    void *cd = iopen("UTF-16LE", "UTF-8");
    printf("iconv_open(UTF-16LE, UTF-8) -> %p errno=%d\n", cd, errno);
    char in[] = "h\xc3\xa9\xf0\x9f\x98\x80"; char ob[32]; char *ip = in, *op = ob; size_t il = strlen(in), ol = sizeof ob;
    size_t r = ic(cd, &ip, &il, &op, &ol);
    printf("iconv -> r=%zd out bytes=%zu:", (ssize_t)r, sizeof ob - ol);
    for (size_t i = 0; i < sizeof ob - ol; i++) printf(" %02x", (unsigned char)ob[i]);
    printf("\n");
  }
  if (io_ && dladdr((void *)io_, &di)) printf("RTLD_DEFAULT iconv_open lives in %s\n", di.dli_fname);

  printf("== locale\n");
  void *(*newlocale_)(int, const char *, void *) = sym("newlocale", 0);
  int (*freelocale_)(void *) = sym("freelocale", 0);
  void *(*uselocale_)(void *) = sym("uselocale", 0);
  if (newlocale_) {
    void *l = newlocale_(0x7f /*LC_ALL_MASK*/, "C", 0);
    printf("newlocale(LC_ALL_MASK,\"C\") -> %p\n", l);
    void *old = uselocale_ ? uselocale_(l) : 0;
    printf("uselocale(l) -> old=%p\n", old);
    if (uselocale_) uselocale_(old);
    printf("freelocale -> %d\n", freelocale_ ? freelocale_(l) : -99);
    void *l2 = newlocale_(0x7f, "en_US.UTF-8", 0);
    printf("newlocale(\"en_US.UTF-8\") -> %p\n", l2);
    if (l2 && freelocale_) freelocale_(l2);
  }

  printf("== uuid\n");
  void (*ug)(unsigned char *) = sym("uuid_generate", 0);
  int (*up)(const char *, unsigned char *) = sym("uuid_parse", 0);
  void (*uu)(const unsigned char *, char *) = sym("uuid_unparse", 0);
  if (ug && up && uu) {
    unsigned char a[16], b[16]; char s[40];
    ug(a); uu(a, s); int r = up(s, b);
    printf("uuid_generate -> %s ; uuid_parse(roundtrip)=%d equal=%d ; version nibble=%x\n", s, r, !memcmp(a, b, 16), a[6] >> 4);
    r = up("not-a-uuid", b); printf("uuid_parse(garbage)=%d\n", r);
  }

  printf("== semaphores\n");
  sem_t sm; errno = 0;
  int r = sem_init(&sm, 0, 1);
  printf("sem_init(pshared=0) -> %d errno=%d (%s)\n", r, errno, strerror(errno));
  errno = 0; r = sem_init(&sm, 1, 1);
  printf("sem_init(pshared=1) -> %d errno=%d (%s)\n", r, errno, strerror(errno));
  char nm[64]; snprintf(nm, sizeof nm, "/libcprobe%d", getpid());
  errno = 0; sem_t *ns = sem_open(nm, O_CREAT | O_EXCL, 0600, 1);
  printf("sem_open(%s) -> %s errno=%d (%s)\n", nm, ns == SEM_FAILED ? "SEM_FAILED" : "ok", errno, strerror(errno));
  if (ns != SEM_FAILED) {
    printf("sem_wait=%d sem_post=%d sem_trywait=%d\n", sem_wait(ns), sem_post(ns), sem_trywait(ns));
    sem_close(ns); sem_unlink(nm);
  }
  return 0;
}
