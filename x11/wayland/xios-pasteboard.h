/* The iOS pasteboard, for xios-clipboard-bridge --ios. See xios-pasteboard.m. */
#ifndef XIOS_PASTEBOARD_H
#define XIOS_PASTEBOARD_H
#include <stddef.h>

/* Set by the Xios app on items it writes from the desktop (ClipboardLink). */
#define XPB_FROM_DESKTOP_TYPE "com.max.xios.from-desktop"

long xpb_change_count(void);
int xpb_is_from_desktop(void);
char *xpb_copy_text(size_t *len);   /* malloc'd UTF-8, NULL if none */
void *xpb_copy_png(size_t *len);    /* malloc'd PNG, NULL if none */

#endif
