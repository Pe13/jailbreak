/* xios-wordexp.h: wordexp()/wordfree() for iOS, which declares both __IPHONE_NA in <wordexp.h>
 * and has neither in libSystem (iOS 16.6). A real wordexp runs /bin/sh, which iOS doesn't have,
 * so this is an expander written in C that never runs a command.
 *
 * Part of xios-compat. The functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h). The SDK's <wordexp.h> is included first for
 * wordexp_t and the WRDE_* values, then wordexp/wordfree become macros for xios_wordexp/
 * xios_wordfree. Off on non-Apple targets and with XIOS_COMPAT_NATIVE_WORDEXP.
 *
 * What it does, following POSIX word expansion in order:
 *  - tilde: a leading `~` or `~/...` becomes $HOME (or the passwd entry if HOME is unset),
 *    `~user` the user's home directory; an unknown user is left as written;
 *  - parameters: $NAME and ${NAME} from the environment; an unset one is empty, or
 *    WRDE_BADVAL with WRDE_UNDEF; special and positional parameters ($1, $@, $$, ...) count
 *    as unset; a `$` not followed by a name is literal;
 *  - field splitting of unquoted expansions on space, tab and newline (IFS is not read);
 *  - pathname expansion (glob(3)) of words with unquoted `*`, `?` or `[`; no match keeps the
 *    word as written, as the shell does;
 *  - quote removal: '...', "..." (in which \ escapes only $ ` " \ and newline) and \x.
 * What it refuses:
 *  - command substitution, $(...) and `...`, and arithmetic $((...)): WRDE_CMDSUB, with or
 *    without WRDE_NOCMD, since there is no shell to run them;
 *  - ${NAME<op>...} forms (${X:-y}, ${#X}, ...): WRDE_SYNTAX;
 *  - unquoted newline | & ; < > ( ) { }: WRDE_BADCHAR, as glibc does;
 *  - an unterminated quote, ${ or trailing backslash: WRDE_SYNTAX.
 * Flags: WRDE_APPEND, WRDE_DOOFFS, WRDE_REUSE and WRDE_UNDEF are honoured, WRDE_NOCMD is the
 * default behaviour and WRDE_SHOWERR has nothing to show. On an error the wordexp_t is left as
 * it was (emptied first if WRDE_REUSE was given). */
#ifndef XIOS_COMPAT_WORDEXP_H
#define XIOS_COMPAT_WORDEXP_H

#include <wordexp.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_WORDEXP)

#include <glob.h>
#include <pwd.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifdef __cplusplus
extern "C" {
#endif

struct xios_wexp_str { char *p; size_t len, cap; };
struct xios_wexp_list { char **v; size_t n, cap; };
struct xios_wexp {
    struct xios_wexp_str text;     /* the word as it will be returned */
    struct xios_wexp_str pat;      /* the same word as a glob pattern, quoted chars escaped */
    struct xios_wexp_list words;
    int started;                   /* a word exists, even an empty one ("" or '') */
    int meta;                      /* an unquoted * ? [ is in it */
    int flags;
};

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

static inline int xios_wexp_putc(struct xios_wexp_str *s, char c)
{
    if (s->len + 2 > s->cap) {
        size_t cap = s->cap ? s->cap * 2 : 64;
        char *p = (char *)realloc(s->p, cap);
        if (p == NULL)
            return -1;
        s->p = p;
        s->cap = cap;
    }
    s->p[s->len++] = c;
    s->p[s->len] = '\0';
    return 0;
}

/* One character of the current word. Quoted characters are escaped in the glob pattern. */
static inline int xios_wexp_add(struct xios_wexp *st, char c, int quoted)
{
    st->started = 1;
    if (!quoted && (c == '*' || c == '?' || c == '['))
        st->meta = 1;
    if (quoted && (c == '*' || c == '?' || c == '[' || c == ']' || c == '\\'))
        if (xios_wexp_putc(&st->pat, '\\') != 0)
            return -1;
    if (xios_wexp_putc(&st->pat, c) != 0 || xios_wexp_putc(&st->text, c) != 0)
        return -1;
    return 0;
}

static inline int xios_wexp_push(struct xios_wexp_list *l, const char *s)
{
    if (l->n + 1 >= l->cap) {
        size_t cap = l->cap ? l->cap * 2 : 8;
        char **v = (char **)realloc(l->v, cap * sizeof(char *));
        if (v == NULL)
            return -1;
        l->v = v;
        l->cap = cap;
    }
    char *dup = strdup(s);
    if (dup == NULL)
        return -1;
    l->v[l->n++] = dup;
    return 0;
}

/* End the current word: glob it if it has unquoted pattern characters. */
static inline int xios_wexp_finish(struct xios_wexp *st)
{
    if (!st->started)
        return 0;
    const char *text = st->text.p ? st->text.p : "";
    int rc = 0;
    if (st->meta) {
        glob_t g;
        memset(&g, 0, sizeof(g));
        int gr = glob(st->pat.p, 0, NULL, &g);
        if (gr == 0) {
            for (size_t i = 0; i < (size_t)g.gl_pathc && rc == 0; i++)
                rc = xios_wexp_push(&st->words, g.gl_pathv[i]);
        } else if (gr == GLOB_NOSPACE) {
            rc = -1;
        } else {
            rc = xios_wexp_push(&st->words, text);
        }
        globfree(&g);
    } else {
        rc = xios_wexp_push(&st->words, text);
    }
    st->text.len = st->pat.len = 0;
    if (st->text.p) st->text.p[0] = '\0';
    if (st->pat.p) st->pat.p[0] = '\0';
    st->started = st->meta = 0;
    return rc != 0 ? WRDE_NOSPACE : 0;
}

/* Append an expansion's value. Unquoted, it is split into fields on blanks. */
static inline int xios_wexp_value(struct xios_wexp *st, const char *v, int quoted)
{
    if (quoted)
        st->started = 1;
    for (; *v; v++) {
        if (!quoted && (*v == ' ' || *v == '\t' || *v == '\n')) {
            int r = xios_wexp_finish(st);
            if (r != 0)
                return r;
            continue;
        }
        if (xios_wexp_add(st, *v, quoted) != 0)
            return WRDE_NOSPACE;
    }
    return 0;
}

static inline int xios_wexp_name_start(char c)
{
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
}
static inline int xios_wexp_name_char(char c)
{
    return xios_wexp_name_start(c) || (c >= '0' && c <= '9');
}

/* *pp points just after a '$'. */
static inline int xios_wexp_param(struct xios_wexp *st, const char **pp, int quoted)
{
    const char *p = *pp;
    char name[256];
    size_t nl = 0;

    if (*p == '(')
        return WRDE_CMDSUB;
    if (*p == '{') {
        p++;
        if (!xios_wexp_name_start(*p))
            return WRDE_SYNTAX;
        while (xios_wexp_name_char(*p)) {
            if (nl + 1 >= sizeof(name))
                return WRDE_SYNTAX;
            name[nl++] = *p++;
        }
        if (*p != '}')
            return WRDE_SYNTAX;
        p++;
    } else if (xios_wexp_name_start(*p)) {
        while (xios_wexp_name_char(*p)) {
            if (nl + 1 >= sizeof(name))
                return WRDE_SYNTAX;
            name[nl++] = *p++;
        }
    } else if ((*p >= '0' && *p <= '9') || (*p != '\0' && strchr("@*#?-$!", *p) != NULL)) {
        p++;                       /* special or positional parameter: unset here */
        *pp = p;
        return (st->flags & WRDE_UNDEF) ? WRDE_BADVAL : 0;
    } else {
        *pp = p;                   /* a lone '$' is literal */
        return xios_wexp_add(st, '$', quoted) != 0 ? WRDE_NOSPACE : 0;
    }
    name[nl] = '\0';
    *pp = p;

    const char *val = getenv(name);
    if (val == NULL) {
        if (st->flags & WRDE_UNDEF)
            return WRDE_BADVAL;
        val = "";
    }
    return xios_wexp_value(st, val, quoted);
}

/* *pp points at a '~' that starts a word. */
static inline int xios_wexp_tilde(struct xios_wexp *st, const char **pp)
{
    const char *p = *pp + 1;
    const char *end = p;
    while (*end && *end != '/' && *end != ' ' && *end != '\t' && *end != '\n')
        end++;
    for (const char *q = p; q < end; q++)
        if (!xios_wexp_name_char(*q) && *q != '.' && *q != '-')
            return xios_wexp_add(st, '~', 0) != 0 ? WRDE_NOSPACE : (*pp = p, 0);

    const char *home = NULL;
    if (end == p) {
        home = getenv("HOME");
        if (home == NULL) {
            struct passwd *pw = getpwuid(getuid());
            home = pw ? pw->pw_dir : NULL;
        }
    } else {
        char user[256];
        size_t ul = (size_t)(end - p);
        if (ul < sizeof(user)) {
            memcpy(user, p, ul);
            user[ul] = '\0';
            struct passwd *pw = getpwnam(user);
            home = pw ? pw->pw_dir : NULL;
        }
    }
    if (home == NULL) {            /* unknown: keep "~user" as written */
        if (xios_wexp_add(st, '~', 0) != 0)
            return WRDE_NOSPACE;
        *pp = p;
        return 0;
    }
    *pp = end;
    return xios_wexp_value(st, home, 1);
}

static inline int xios_wexp_run(struct xios_wexp *st, const char *s)
{
    int r;
    while (*s) {
        char c = *s;
        if (c == ' ' || c == '\t') {
            if ((r = xios_wexp_finish(st)) != 0)
                return r;
            s++;
        } else if (c == '~' && !st->started) {
            if ((r = xios_wexp_tilde(st, &s)) != 0)
                return r;
        } else if (c == '\\') {
            if (s[1] == '\0')
                return WRDE_SYNTAX;
            if (xios_wexp_add(st, s[1], 1) != 0)
                return WRDE_NOSPACE;
            s += 2;
        } else if (c == '\'') {
            const char *q = strchr(s + 1, '\'');
            if (q == NULL)
                return WRDE_SYNTAX;
            st->started = 1;
            for (s++; s < q; s++)
                if (xios_wexp_add(st, *s, 1) != 0)
                    return WRDE_NOSPACE;
            s = q + 1;
        } else if (c == '"') {
            st->started = 1;
            for (s++;; ) {
                if (*s == '\0')
                    return WRDE_SYNTAX;
                if (*s == '"') {
                    s++;
                    break;
                }
                if (*s == '`')
                    return WRDE_CMDSUB;
                if (*s == '$') {
                    s++;
                    if ((r = xios_wexp_param(st, &s, 1)) != 0)
                        return r;
                    continue;
                }
                if (*s == '\\' && s[1] != '\0' && strchr("$`\"\\\n", s[1]) != NULL) {
                    if (s[1] != '\n' && xios_wexp_add(st, s[1], 1) != 0)
                        return WRDE_NOSPACE;
                    s += 2;
                    continue;
                }
                if (xios_wexp_add(st, *s, 1) != 0)
                    return WRDE_NOSPACE;
                s++;
            }
        } else if (c == '$') {
            s++;
            if ((r = xios_wexp_param(st, &s, 0)) != 0)
                return r;
        } else if (c == '`') {
            return WRDE_CMDSUB;
        } else if (strchr("\n|&;<>(){}", c) != NULL) {
            return WRDE_BADCHAR;
        } else {
            if (xios_wexp_add(st, c, 0) != 0)
                return WRDE_NOSPACE;
            s++;
        }
    }
    return xios_wexp_finish(st);
}

XIOS_COMPAT_API void xios_wordfree(wordexp_t *we)
{
    if (we == NULL || we->we_wordv == NULL)
        return;
    for (char **w = we->we_wordv + we->we_offs; *w != NULL; w++)
        free(*w);
    free(we->we_wordv);
    we->we_wordv = NULL;
    we->we_wordc = 0;
}

XIOS_COMPAT_API int xios_wordexp(const char *words, wordexp_t *we, int flags)
{
    struct xios_wexp st;
    memset(&st, 0, sizeof(st));
    st.flags = flags;

    if (flags & WRDE_REUSE)
        xios_wordfree(we);
    if (!(flags & WRDE_APPEND)) {
        we->we_wordc = 0;
        we->we_wordv = NULL;
        if (!(flags & WRDE_DOOFFS))
            we->we_offs = 0;
    }

    int rc = xios_wexp_run(&st, words);
    if (rc == 0) {
        size_t offs = (flags & WRDE_DOOFFS) ? we->we_offs : 0;
        size_t old = (flags & WRDE_APPEND) ? we->we_wordc : 0;
        size_t total = offs + old + st.words.n + 1;
        char **v = (char **)realloc((flags & WRDE_APPEND) ? we->we_wordv : NULL,
                                    total * sizeof(char *));
        if (v == NULL) {
            rc = WRDE_NOSPACE;
        } else {
            if (!(flags & WRDE_APPEND) || we->we_wordv == NULL)
                for (size_t i = 0; i < offs; i++)
                    v[i] = NULL;
            for (size_t i = 0; i < st.words.n; i++)
                v[offs + old + i] = st.words.v[i];
            v[offs + old + st.words.n] = NULL;
            we->we_wordv = v;
            we->we_wordc = old + st.words.n;
            we->we_offs = offs;
            st.words.n = 0;        /* now owned by we */
        }
    }
    for (size_t i = 0; i < st.words.n; i++)
        free(st.words.v[i]);
    free(st.words.v);
    free(st.text.p);
    free(st.pat.p);
    return rc;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API void xios_wordfree(wordexp_t *we);
XIOS_COMPAT_API int xios_wordexp(const char *words, wordexp_t *we, int flags);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#ifdef __cplusplus
}
#endif

#undef wordexp
#undef wordfree
#define wordexp  xios_wordexp
#define wordfree xios_wordfree

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_WORDEXP */
#endif /* XIOS_COMPAT_WORDEXP_H */
