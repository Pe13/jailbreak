/*
 * iosc_input.c — see iosc_input.h. Wraps libxkbcommon: compile the user's keymap,
 * expose its text form for wl_keyboard.keymap, and precompute keysym→(evdev
 * keycode, level) tables by walking every key/level: a fixed US one for physical
 * keys, which the app names by US keysym, and the user's layout for typed text.
 */
#include "iosc_input.h"

#include <xkbcommon/xkbcommon.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "xios-root-path.h"

static char    *s_keymap_str;
static uint32_t s_keymap_size;

static uint32_t s_mod_shift, s_mod_ctrl, s_mod_alt, s_mod_super, s_mod_caps, s_mod_num, s_mod_altgr;

/* keysym -> (evdev keycode, level). Small (a few hundred entries); linear scan on
 * key events is fine. First (lowest-keycode, lowest-level) wins. */
struct keymap_entry { uint32_t sym; uint32_t evdev; uint8_t level; };
struct keymap_table { struct keymap_entry *e; int n, cap; };
static struct keymap_table s_physical, s_text;

static void rev_add(struct keymap_table *t, uint32_t sym, uint32_t evdev, int level)
{
    if (sym == 0 || sym == XKB_KEY_NoSymbol) return;
    for (int i = 0; i < t->n; i++)
        if (t->e[i].sym == sym) return;           /* keep the first mapping */
    if (t->n >= t->cap) return;
    t->e[t->n++] = (struct keymap_entry){ sym, evdev, (uint8_t)level };
}

/* Walk layout 0 for every key, up to max_levels; xkb keycode − 8 = evdev keycode. */
static int rev_build(struct keymap_table *t, struct xkb_keymap *km, int max_levels)
{
    xkb_keycode_t kc_min = xkb_keymap_min_keycode(km);
    xkb_keycode_t kc_max = xkb_keymap_max_keycode(km);
    t->cap = (int)(kc_max - kc_min + 1) * max_levels + 16;
    t->e = calloc((size_t)t->cap, sizeof(*t->e));
    if (!t->e) return -1;
    for (int want = 0; want < max_levels; want++)   /* a lower level always wins */
        for (xkb_keycode_t kc = kc_min; kc <= kc_max; kc++) {
            if (kc < 8) continue;                   /* no valid evdev code */
            if (want >= (int)xkb_keymap_num_levels_for_key(km, kc, 0)) continue;
            const xkb_keysym_t *syms = NULL;
            int n = xkb_keymap_key_get_syms_by_level(km, kc, 0, (xkb_level_index_t)want, &syms);
            for (int i = 0; i < n; i++)
                rev_add(t, (uint32_t)syms[i], (uint32_t)(kc - 8), want);
        }
    return 0;
}

/* Apple ISO keyboards report the key left of 1 as HID 0x64 and the key beside Left
 * Shift as 0x35, the reverse of other ISO keyboards, and ANSI keyboards use 0x35 for
 * the key left of 1, so the app can't tell them apart. "iso_keys=apple" or "standard"
 * in the keyboard file decides; without it, layouts other than us assume Apple. */
static int s_iso_keys_apple = -1;

static void read_layout(char *layout, size_t layout_n, char *variant, size_t variant_n)
{
    snprintf(layout, layout_n, "it");
    variant[0] = 0;
    FILE *f = fopen(ROOT_PATH("/var/mobile/.config/xios/keyboard"), "r");
    if (!f) return;
    char line[128];
    while (fgets(line, sizeof line, f)) {
        line[strcspn(line, "\r\n")] = 0;
        if (!strncmp(line, "layout=", 7) && line[7]) snprintf(layout, layout_n, "%s", line + 7);
        else if (!strncmp(line, "variant=", 8)) snprintf(variant, variant_n, "%s", line + 8);
        else if (!strcmp(line, "iso_keys=apple")) s_iso_keys_apple = 1;
        else if (!strcmp(line, "iso_keys=standard")) s_iso_keys_apple = 0;
    }
    fclose(f);
}

/* Modifier MASK (1<<index) for a named modifier, or 0 if the keymap lacks it. */
static uint32_t mod_mask(struct xkb_keymap *km, const char *name)
{
    xkb_mod_index_t mi = xkb_keymap_mod_get_index(km, name);
    return (mi == XKB_MOD_INVALID) ? 0 : (1u << mi);
}

int iosc_input_init(void)
{
    /* libxkbcommon's compiled-in default config root may not match a rootless
     * jailbreak; point it at the on-device xkb data explicitly (no-override so a
     * caller's env still wins). */
    setenv("XKB_CONFIG_ROOT", ROOT_PATH("/usr/share/X11/xkb"), 0);

    struct xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    if (!ctx) { fprintf(stderr, "iosc_input: xkb_context_new failed\n"); return -1; }

    char layout[64], variant[64];
    read_layout(layout, sizeof layout, variant, sizeof variant);
    struct xkb_rule_names names = {
        .rules = "evdev", .model = "pc105", .layout = layout, .variant = variant, .options = ""
    };
    struct xkb_keymap *km = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    if (!km) {
        fprintf(stderr, "iosc_input: no keymap for layout '%s' variant '%s', using us\n", layout, variant);
        snprintf(layout, sizeof layout, "us");
        variant[0] = 0;
        km = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    }
    struct xkb_rule_names us_names = {
        .rules = "evdev", .model = "pc105", .layout = "us", .variant = "", .options = ""
    };
    struct xkb_keymap *us = xkb_keymap_new_from_names(ctx, &us_names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    if (!km || !us) {
        fprintf(stderr, "iosc_input: keymap compile failed (xkb data at %s?)\n",
                getenv("XKB_CONFIG_ROOT"));
        if (km) xkb_keymap_unref(km);
        if (us) xkb_keymap_unref(us);
        xkb_context_unref(ctx);
        return -1;
    }

    s_keymap_str = xkb_keymap_get_as_string(km, XKB_KEYMAP_FORMAT_TEXT_V1);
    if (!s_keymap_str) {
        fprintf(stderr, "iosc_input: keymap_get_as_string failed\n");
        xkb_keymap_unref(km); xkb_keymap_unref(us); xkb_context_unref(ctx); return -1;
    }
    s_keymap_size = (uint32_t)strlen(s_keymap_str) + 1;   /* include the NUL */

    /* Modifier masks (1<<index) for this keymap. */
    s_mod_shift = mod_mask(km, XKB_MOD_NAME_SHIFT);
    s_mod_ctrl  = mod_mask(km, XKB_MOD_NAME_CTRL);
    s_mod_alt   = mod_mask(km, XKB_MOD_NAME_ALT);
    s_mod_super = mod_mask(km, XKB_MOD_NAME_LOGO);
    s_mod_caps  = mod_mask(km, XKB_MOD_NAME_CAPS);
    s_mod_num   = mod_mask(km, XKB_MOD_NAME_NUM);

    /* Right Alt is AltGr if the layout says so. Mod5 is where xkb puts level 3. */
    const xkb_keysym_t *ralt = NULL;
    if (xkb_keymap_key_get_syms_by_level(km, 100 + 8, 0, 0, &ralt) == 1 &&
        ralt[0] == XKB_KEY_ISO_Level3_Shift)
        s_mod_altgr = mod_mask(km, "Mod5");

    if (rev_build(&s_physical, us, 2) != 0 || rev_build(&s_text, km, 4) != 0) {
        xkb_keymap_unref(km); xkb_keymap_unref(us); xkb_context_unref(ctx);
        return -1;
    }
    {
        int apple = s_iso_keys_apple >= 0 ? s_iso_keys_apple : strcmp(layout, "us") != 0;
        rev_add(&s_physical, IOSC_KEYSYM_ISO_102ND, apple ? 41 : 86, 0);
        if (apple)
            for (int i = 0; i < s_physical.n; i++)
                if (s_physical.e[i].sym == XKB_KEY_grave) s_physical.e[i].evdev = 86;
    }
    fprintf(stderr, "iosc_input: layout %s%s%s ready (%u bytes, %d text keysyms, "
                    "mods shift=0x%x ctrl=0x%x alt=0x%x super=0x%x caps=0x%x num=0x%x altgr=0x%x)\n",
            layout, variant[0] ? "/" : "", variant, s_keymap_size, s_text.n, s_mod_shift, s_mod_ctrl,
            s_mod_alt, s_mod_super, s_mod_caps, s_mod_num, s_mod_altgr);

    /* The keymap string + reverse tables are retained; drop the compile objects. */
    xkb_keymap_unref(km);
    xkb_keymap_unref(us);
    xkb_context_unref(ctx);
    return 0;
}

const char *iosc_input_keymap_string(void) { return s_keymap_str; }
uint32_t    iosc_input_keymap_size(void)   { return s_keymap_size; }
uint32_t    iosc_input_mod_shift(void)     { return s_mod_shift; }
uint32_t    iosc_input_mod_ctrl(void)      { return s_mod_ctrl; }
uint32_t    iosc_input_mod_alt(void)       { return s_mod_alt; }
uint32_t    iosc_input_mod_super(void)     { return s_mod_super; }
uint32_t    iosc_input_mod_caps(void)      { return s_mod_caps; }
uint32_t    iosc_input_mod_num(void)       { return s_mod_num; }

uint32_t    iosc_input_mod_altgr(void)     { return s_mod_altgr; }

static const struct keymap_entry *rev_find(const struct keymap_table *t, uint32_t keysym)
{
    for (int i = 0; i < t->n; i++)
        if (t->e[i].sym == keysym) return &t->e[i];
    return NULL;
}

int iosc_input_lookup(uint32_t keysym, uint32_t *evdev_keycode, int *needs_shift)
{
    const struct keymap_entry *e = rev_find(&s_physical, keysym);
    if (!e && keysym >= XKB_KEY_F13 && keysym <= XKB_KEY_F24) {
        /* xkeyboard-config binds F13-F24's keys (evdev KEY_F13..KEY_F24 = 183..194)
         * to XF86 keysyms or to nothing, so they are not in the table. Send the key
         * anyway: a client ignores a key with no symbol, but a compositor still sees
         * it, which is what the app's F24 tap needs (a Cmd release after Cmd+Tab must
         * not look like a lone Meta tap to KWin). */
        if (evdev_keycode) *evdev_keycode = 183 + (keysym - XKB_KEY_F13);
        if (needs_shift)   *needs_shift   = 0;
        return 0;
    }
    if (!e) return -1;
    if (evdev_keycode) *evdev_keycode = e->evdev;
    if (needs_shift)   *needs_shift   = e->level & 1;
    return 0;
}

int iosc_input_lookup_text(uint32_t keysym, uint32_t *evdev_keycode,
                           int *needs_shift, int *needs_altgr)
{
    const struct keymap_entry *e = rev_find(&s_text, keysym);
    if (!e || (e->level >= 2 && !s_mod_altgr)) return -1;
    if (evdev_keycode) *evdev_keycode = e->evdev;
    if (needs_shift)   *needs_shift   = e->level & 1;
    if (needs_altgr)   *needs_altgr   = e->level >= 2;
    return 0;
}
