/*
 * iosc_input.h — xkb "us" keymap + X-keysym→evdev-keycode reverse map for iosc's
 * wl_keyboard. Built once from libxkbcommon (the xkb data lives on-device at
 * /var/jb/usr/share/X11/xkb). iosc sends the keymap string to clients via
 * wl_keyboard.keymap, and turns the app's X keysyms into (evdev keycode + Shift)
 * so wl_keyboard.key carries codes that fit the keymap the client was handed.
 */
#ifndef IOSC_INPUT_H
#define IOSC_INPUT_H

#include <stdint.h>

/* Load the keymaps (rules=evdev, model=pc105): the user's layout, which clients
 * get, from <prefix>/var/mobile/.config/xios/keyboard (lines "layout=it" and
 * "variant="; Italian if absent), and a fixed US one for the physical key table.
 * 0 on success; nonzero => no keyboard (caller should advertise pointer-only). */
int iosc_input_init(void);

/* The keymap as an XKB_V1 text string (NUL-terminated) + the size to pass to
 * wl_keyboard.keymap (strlen + 1, the client mmaps including the NUL). */
const char *iosc_input_keymap_string(void);
uint32_t    iosc_input_keymap_size(void);

/* Physical keys. The app names a key by its US keysym (e.g. 'a'=0x61,
 * XK_Return=0xff0d), so this maps through a fixed US table, whatever the layout:
 * the result is the key's position, and the client's keymap gives it a meaning.
 * Yields the Linux evdev keycode for wl_keyboard.key (= xkb keycode − 8) and whether
 * Shift is needed to reach that symbol's level. 0 on success, −1 if unknown. */
int iosc_input_lookup(uint32_t keysym, uint32_t *evdev_keycode, int *needs_shift);

/* Typed text: the key that produces this symbol in the user's layout. */
int iosc_input_lookup_text(uint32_t keysym, uint32_t *evdev_keycode,
                           int *needs_shift, int *needs_altgr);

/* The key between Left Shift and Z on ISO keyboards, which has no US keysym. */
#define IOSC_KEYSYM_ISO_102ND 0x1000ff64u

/* xkb modifier MASKS (1<<index) for the loaded keymap, for wl_keyboard.modifiers. */
uint32_t iosc_input_mod_shift(void);
uint32_t iosc_input_mod_ctrl(void);
uint32_t iosc_input_mod_alt(void);
uint32_t iosc_input_mod_super(void);
uint32_t iosc_input_mod_caps(void);
uint32_t iosc_input_mod_num(void);
/* AltGr's mask if Right Alt is AltGr in the user's layout, else 0. */
uint32_t iosc_input_mod_altgr(void);

#endif /* IOSC_INPUT_H */
