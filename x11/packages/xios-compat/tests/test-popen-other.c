/* test-popen-other.c: the second source file of the xios-popen.h test: a stream opened in one
 * file must close in another (less does this). */
#define _GNU_SOURCE
#include <stdio.h>
#include <xios-compat/xios-popen.h>

int popen_other_file_close(FILE *fp);
FILE *popen_other_file_open(const char *cmd, const char *mode);

int popen_other_file_close(FILE *fp) { return pclose(fp); }
FILE *popen_other_file_open(const char *cmd, const char *mode) { return popen(cmd, mode); }
