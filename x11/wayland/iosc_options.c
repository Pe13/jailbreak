#include "iosc_options.h"
#include "iosc_util.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "xios-root-path.h"

void iosc_options_init(struct iosc_options *o)
{
    *o = (struct iosc_options){
        .sock_name = "wayland-0",
        .ddx_sock = ROOT_PATH("/tmp/iosc-ddx.sock"),
        .json_path = ROOT_PATH("/tmp/xios.json"),
        .input_sock = ROOT_PATH("/tmp/iosc-input.sock"),
        .clipboard_sock = ROOT_PATH("/tmp/iosc-clipboard.sock"),
        .wm_sock = ROOT_PATH("/tmp/iosc-wm.sock"),
        .width = 2880,
        .height = 2160,
        .dpi = 96,
        .scale = 2,
        .native_arg = -1,
        .background_fps = -1,
    };
}

int iosc_parse_background_fps(const char *s)
{
    char *end;
    long v = strtol(s, &end, 10);
    if (end == s || (*end && *end != '\n') || v < 0 || v > IOSC_BACKGROUND_FPS_MAX)
        return -1;
    return (int)v;
}

int iosc_saved_background_fps(void)
{
    int fps = -1;
    char line[64];
    FILE *f = fopen(ROOT_PATH("/var/mobile/.config/xios/background-fps"), "r");
    if (f) {
        while (fps < 0 && fgets(line, sizeof(line), f))
            if (!strncmp(line, "fps=", 4))
                fps = iosc_parse_background_fps(line + 4);
        fclose(f);
    }
    return fps < 0 ? IOSC_BACKGROUND_FPS_DEFAULT : fps;
}

void iosc_parse_args(int argc, char **argv, struct iosc_options *o)
{
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-g") && i + 1 < argc) {
            iosc_parse_size(argv[++i], &o->width, &o->height);
        } else if (!strcmp(argv[i], "-logical") && i + 1 < argc) {
            /* Express the desktop by its LOGICAL size; the output IOSurface is
             * derived as logical * scale after parsing so -scale may appear in
             * any order. */
            iosc_parse_size(argv[++i], &o->logical_w, &o->logical_h);
        } else if (!strcmp(argv[i], "-dpi") && i + 1 < argc) {
            int dpi = atoi(argv[++i]);
            if (dpi > 0) o->dpi = dpi;
        } else if (!strcmp(argv[i], "-scale") && i + 1 < argc) {
            int scale = atoi(argv[++i]);
            if (scale > 0) o->scale = scale;
        } else if (!strcmp(argv[i], "-s") && i + 1 < argc) {
            o->sock_name = argv[++i];
        } else if (!strcmp(argv[i], "-ddx-sock") && i + 1 < argc) {
            o->ddx_sock = argv[++i];
        } else if (!strcmp(argv[i], "-json") && i + 1 < argc) {
            o->json_path = argv[++i];
        } else if (!strcmp(argv[i], "-input-sock") && i + 1 < argc) {
            o->input_sock = argv[++i];
        } else if (!strcmp(argv[i], "-clipboard-sock") && i + 1 < argc) {
            o->clipboard_sock = argv[++i];
        } else if (!strcmp(argv[i], "-wm-sock") && i + 1 < argc) {
            o->wm_sock = argv[++i];
        } else if (!strcmp(argv[i], "-background-fps") && i + 1 < argc) {
            o->background_fps = iosc_parse_background_fps(argv[++i]);
            if (o->background_fps < 0)
                fprintf(stderr, "iosc: -background-fps wants 0 (no limit) to %d, not \"%s\"\n",
                        IOSC_BACKGROUND_FPS_MAX, argv[i]);
        } else if (!strcmp(argv[i], "-native")) {
            o->native_arg = 1;
        } else if (!strcmp(argv[i], "-classic")) {
            o->native_arg = 0;
        }
    }
}
