// jemcommit: does mozjemalloc's way of giving pages back and taking them again work reliably?
// mozjemalloc (memory/build/Chunk.cpp, non-Windows) decommits with mmap(MAP_FIXED, PROT_NONE)
// over the pages and recommits with mmap(MAP_FIXED, PROT_READ|PROT_WRITE); a failed recommit
// makes malloc return NULL. This reserves N 1 MiB chunks (as mozjemalloc maps them) and then
// decommits/recommits random page runs in them, writing to recommitted pages, counting failures
// and errno.   jemcommit [iterations] [chunks] [mode]   (default 200000, 64, cycle)
//   mode cycle:  decommit then recommit the same run each time (the map stays merged)
//   mode toggle: flip a random run to the other state and leave it (the map fragments into
//                many entries, as a long-lived heap's does); prints the region count at the end
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
int main(int argc, char **argv) {
  long iters = argc > 1 ? atol(argv[1]) : 200000; int nch = argc > 2 ? atoi(argv[2]) : 64;
  const size_t CH = 1 << 20; size_t pg = getpagesize(); size_t pages = CH / pg;
  char **ch = calloc(nch, sizeof *ch);
  for (int i = 0; i < nch; i++) {
    ch[i] = mmap(NULL, CH, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
    if (ch[i] == MAP_FAILED) { printf("initial map %d failed: %s\n", i, strerror(errno)); return 1; }
    memset(ch[i], 1, CH);
  }
  int toggle = argc > 3 && !strcmp(argv[3], "toggle");
  unsigned char *state = calloc((size_t)nch * pages, 1);  /* 1 = decommitted */
  long dfail = 0, cfail = 0, errs[256] = {0};
  srandom(1);
  for (long it = 0; it < iters; it++) {
    int c = random() % nch; size_t first = random() % pages, n = 1 + random() % (pages - first);
    char *a = ch[c] + first * pg; size_t len = n * pg;
    if (toggle) {
      if (n > 4) { n = 1 + random() % 4; len = n * pg; }   /* small runs: many entries */
      unsigned char *st = state + (size_t)c * pages + first;
      int to_none = !st[0];
      if (mmap(a, len, to_none ? PROT_NONE : PROT_READ | PROT_WRITE, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0) == MAP_FAILED) {
        (to_none ? dfail++ : cfail++); errs[errno & 255]++; continue;
      }
      memset(st, to_none, n);
      if (!to_none) { a[0] = 1; a[len - 1] = 1; }
      continue;
    }
    if (mmap(a, len, PROT_NONE, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0) == MAP_FAILED) { dfail++; errs[errno & 255]++; continue; }
    if (mmap(a, len, PROT_READ | PROT_WRITE, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0) == MAP_FAILED) { cfail++; errs[errno & 255]++; continue; }
    a[0] = 1; a[len - 1] = 1;
  }
  if (toggle) {
    long none = 0; for (size_t i = 0; i < (size_t)nch * pages; i++) none += state[i];
    printf("decommitted pages at the end: %ld of %zu\n", none, (size_t)nch * pages);
  }
  printf("page %zu, %d chunks, %ld iterations: decommit failures %ld, recommit failures %ld\n", pg, nch, iters, dfail, cfail);
  for (int e = 0; e < 256; e++) if (errs[e]) printf("  errno %d (%s): %ld\n", e, strerror(e), errs[e]);
  return dfail || cfail;
}
