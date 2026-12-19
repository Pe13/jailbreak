/* utf8-locale: which locale names iOS accepts for a UTF-8 LC_CTYPE, through newlocale(3) and
 * setlocale(3), and what MB_CUR_MAX each gives. Written for Luciole's archive code and its 7z
 * child (niri-noctalia.md Session 8, question 30), which asked for C.UTF-8 or en_US.UTF-8.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 utf8-locale.c -o utf8-locale && ldid -S utf8-locale
 * Also lists the locale directory the C library reads (/usr/share/locale on iOS). */
#include <dirent.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <xlocale.h>

int main(void)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    const char *names[] = {"C", "POSIX", "UTF-8", "C.UTF-8", "C.utf8", "en_US.UTF-8", "en_US.utf8",
                           "it_IT.UTF-8", "en_US", NULL};
    for (int i = 0; names[i]; i++) {
        locale_t l = newlocale(LC_CTYPE_MASK, names[i], NULL);
        printf("newlocale(LC_CTYPE, %-12s) %s", names[i], l ? "ok  " : "NULL");
        if (l) { printf(" MB_CUR_MAX=%d", (int)MB_CUR_MAX_L(l)); freelocale(l); }
        const char *s = setlocale(LC_CTYPE, names[i]);
        printf("   setlocale -> %s\n", s ? s : "NULL");
        setlocale(LC_CTYPE, "C");
    }
    DIR *d = opendir("/usr/share/locale");
    int n = 0, utf = 0;
    struct dirent *e;
    while (d && (e = readdir(d))) {
        if (e->d_name[0] == '.') continue;
        n++;
        if (strstr(e->d_name, "UTF-8")) { utf++; printf("  /usr/share/locale/%s\n", e->d_name); }
    }
    if (d) closedir(d);
    printf("/usr/share/locale: %s, %d entries, %d with UTF-8 in the name\n", d ? "present" : "absent", n, utf);
    return 0;
}
