// ftopen: open every face and every named instance of every font file under the given
// directories with FreeType, as Firefox does (FT_New_Face with index | instance << 16), and
// report the ones that fail. Built against our FreeType (Procursus freetype), run as mobile.
// Each open is done in a forked child, so a crash inside FreeType is reported instead of
// ending the scan.
//   ftopen [dir...]   default: /System/Library/Fonts /var/jb/usr/share/fonts
#include <ft2build.h>
#include FT_FREETYPE_H
#include <fts.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
static FT_Library lib;
static long opened, failed, crashed;
static void try_open(const char *p, long idx) {
  fflush(stdout);
  pid_t c = fork();
  if (c == 0) {
    FT_Face f; FT_Error e = FT_New_Face(lib, p, idx, &f);
    if (e) { printf("FAIL %s index %ld instance %ld: FT error 0x%02x\n", p, idx & 0xffff, idx >> 16, e); _exit(2); }
    FT_Done_Face(f); _exit(0);
  }
  int st; waitpid(c, &st, 0);
  if (WIFSIGNALED(st)) { crashed++; printf("CRASH %s index %ld instance %ld: signal %d\n", p, idx & 0xffff, idx >> 16, WTERMSIG(st)); }
  else if (WEXITSTATUS(st) == 2) failed++;
  else opened++;
}
static void scan(const char *p) {
  FT_Face f;
  if (FT_New_Face(lib, p, -1, &f)) return;             /* not a font */
  long faces = f->num_faces; FT_Done_Face(f);
  for (long i = 0; i < faces; i++) {
    try_open(p, i);
    if (FT_New_Face(lib, p, i, &f)) continue;
    long inst = f->style_flags >> 16; FT_Done_Face(f);   /* named instances */
    for (long n = 1; n <= inst; n++) try_open(p, i | (n << 16));
  }
}
int main(int argc, char **argv) {
  char *def[] = {"/System/Library/Fonts", "/var/jb/usr/share/fonts", NULL};
  FT_Init_FreeType(&lib);
  FTS *t = fts_open(argc > 1 ? argv + 1 : def, FTS_PHYSICAL | FTS_NOCHDIR, NULL); FTSENT *e;
  while ((e = fts_read(t))) if (e->fts_info == FTS_F) scan(e->fts_path);
  printf("opened %ld, failed %ld, crashed %ld\n", opened, failed, crashed);
  return crashed ? 1 : 0;
}
