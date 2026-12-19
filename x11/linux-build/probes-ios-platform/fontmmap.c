// fontmmap: does a font file read through mmap match the same file read with read()?
// FreeType (FT_New_Face, through FT_Stream_Open) and fontconfig's caches read fonts through mmap.
// Firefox content processes crashed with NULL reads inside both, the kernel logging "pmap_enter
// retried due to resource shortage". This compares, for every file under the given directories,
// the mmap view with read(), and reports files that differ (and whether the differing bytes of
// the mapping are zero) and whether each file is stored compressed (UF_COMPRESSED).
// With FONTMMAP_FLAGS=hb the mapping uses HarfBuzz's flags (hb_blob_create_from_file_or_fail:
// MAP_PRIVATE | MAP_NORESERVE) instead of plain MAP_PRIVATE.
//   fontmmap [dir...]   default: /System/Library/Fonts /var/jb/usr/share/fonts
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot <SDK> -O2
//        fontmmap.c -o fontmmap && ldid -S fontmmap. Run as mobile.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <fts.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
static long files, compressed, bad, badcomp, errors;
static void check(const char *p, const struct stat *st) {
  if (st->st_size == 0) return;
  int fd = open(p, O_RDONLY); if (fd < 0) { errors++; return; }
  size_t n = st->st_size;
  unsigned char *buf = malloc(n); size_t got = 0;
  while (got < n) { ssize_t r = pread(fd, buf + got, n - got, got); if (r <= 0) break; got += r; }
  static int flags = -1;
  if (flags < 0) { const char *e = getenv("FONTMMAP_FLAGS"); flags = (e && !strcmp(e, "hb")) ? MAP_PRIVATE | MAP_NORESERVE : MAP_PRIVATE; }
  unsigned char *m = mmap(NULL, n, PROT_READ, flags, fd, 0);
  int merr = errno;
  close(fd);
  if (m == MAP_FAILED || got != n) { errors++; printf("ERROR %s size %zu (mmap %s, read %zu/%zu)\n", p, n, m == MAP_FAILED ? strerror(merr) : "ok", got, n); free(buf); if (m != MAP_FAILED) munmap(m, n); return; }
  files++; int comp = (st->st_flags & UF_COMPRESSED) != 0; compressed += comp;
  size_t first = n, diff = 0, zero = 0;
  for (size_t i = 0; i < n; i++) if (m[i] != buf[i]) { if (first == n) first = i; diff++; if (!m[i]) zero++; }
  if (diff) { bad++; badcomp += comp; printf("DIFF %s size %zu compressed %d: %zu bytes differ from offset %zu, %zu of them zero in the mapping\n", p, n, comp, diff, first, zero); }
  munmap(m, n); free(buf);
}
int main(int argc, char **argv) {
  char *def[] = {"/System/Library/Fonts", "/var/jb/usr/share/fonts", NULL};
  char **roots = argc > 1 ? argv + 1 : def;
  FTS *f = fts_open(roots, FTS_PHYSICAL | FTS_NOCHDIR, NULL); FTSENT *e;
  while ((e = fts_read(f))) if (e->fts_info == FTS_F) check(e->fts_path, e->fts_statp);
  fts_close(f);
  printf("files %ld (compressed %ld), differing %ld (compressed %ld), errors %ld\n", files, compressed, bad, badcomp, errors);
  return bad ? 1 : 0;
}
