#ifndef IOSC_OPTIONS_H
#define IOSC_OPTIONS_H

struct iosc_options {
    const char *sock_name;
    const char *ddx_sock;
    const char *json_path;
    const char *input_sock;
    const char *clipboard_sock;
    const char *wm_sock;
    int width;
    int height;
    int dpi;
    int scale;
    int logical_w;
    int logical_h;
    int native_arg;
    int background_fps;   /* -1: not given, use the saved setting */
};

void iosc_options_init(struct iosc_options *o);
/* Frame rate while no Xios app is attached. 0 means no limit. The saved setting is
 * "fps=N" in <prefix>/var/mobile/.config/xios/background-fps, written by
 * xios-background-fps and by the app's Background Frame Rate sheet. */
#define IOSC_BACKGROUND_FPS_DEFAULT 2
#define IOSC_BACKGROUND_FPS_MAX 120
int iosc_parse_background_fps(const char *s);   /* 0..MAX, or -1 when invalid */
int iosc_saved_background_fps(void);

void iosc_parse_args(int argc, char **argv, struct iosc_options *o);

#endif
