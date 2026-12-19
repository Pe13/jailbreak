/* The frame rate of a desktop while the Xios app is in the background. iosc reads the
 * setting (iosc_saved_background_fps) and applies a change within a second or a frame.
 * --ask opens the app's sheet for it (BackgroundRateViewController.swift). */
#include <errno.h>
#include <notify.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "xios-root-path.h"

#define DIR_PATH ROOT_PATH("/var/mobile/.config/xios")
#define FILE_PATH DIR_PATH "/background-fps"
#define DEFAULT_FPS 2
#define MAX_FPS 120
#define MOBILE 501

static int parse(const char *s)
{
    char *end;
    long v = strtol(s, &end, 10);
    return end == s || (*end && *end != '\n') || v < 0 || v > MAX_FPS ? -1 : (int)v;
}

static int show(void)
{
    int fps = -1;
    char line[64];
    FILE *f = fopen(FILE_PATH, "r");
    if (f) {
        while (fps < 0 && fgets(line, sizeof(line), f))
            if (!strncmp(line, "fps=", 4))
                fps = parse(line + 4);
        fclose(f);
    }
    if (fps < 0)
        printf("%d fps (default)\n", DEFAULT_FPS);
    else if (fps == 0)
        printf("no limit\n");
    else
        printf("%d fps\n", fps);
    return 0;
}

static int fail(const char *what)
{
    fprintf(stderr, "xios-background-fps: %s: %s\n", what, strerror(errno));
    return 1;
}

static int save(int fps)
{
    char tmp[] = FILE_PATH ".XXXXXX";
    int root = geteuid() == 0;
    if (mkdir(DIR_PATH, 0755) == 0) {
        if (root && chown(DIR_PATH, MOBILE, MOBILE) != 0)
            return fail(DIR_PATH);
    } else if (errno != EEXIST) {
        return fail(DIR_PATH);
    }
    int fd = mkstemp(tmp);
    if (fd < 0)
        return fail(DIR_PATH);
    /* The setting stays the desktop user's when root changes it. */
    int ok = dprintf(fd, "fps=%d\n", fps) > 0 && fchmod(fd, 0644) == 0 &&
             (!root || fchown(fd, MOBILE, MOBILE) == 0);
    if (close(fd) != 0 || !ok || rename(tmp, FILE_PATH) != 0) {
        int e = errno;
        unlink(tmp);
        errno = e;
        return fail(FILE_PATH);
    }
    return show();
}

int main(int argc, char **argv)
{
    if (argc == 1)
        return show();
    if (argc == 2 && !strcmp(argv[1], "--ask")) {
        uint32_t status = notify_post("com.max.xios.background-fps");
        if (status != NOTIFY_STATUS_OK)
            fprintf(stderr, "xios-background-fps: notify_post failed (%u)\n", status);
        return status != NOTIFY_STATUS_OK;
    }
    if (argc == 2 && !strcmp(argv[1], "default"))
        return unlink(FILE_PATH) != 0 && errno != ENOENT ? fail(FILE_PATH) : show();
    int fps = argc == 2 ? (!strcmp(argv[1], "off") ? 0 : parse(argv[1])) : -1;
    if (fps < 0) {
        fprintf(stderr,
                "usage: xios-background-fps [FPS | off | default | --ask]\n"
                "The frame rate of a desktop while the Xios app is in the background.\n"
                "  (nothing)  print the setting\n"
                "  FPS        1 to %d\n"
                "  off        no limit (0): an animated window can use a whole core\n"
                "  default    back to %d fps\n"
                "  --ask      open the setting in the Xios app\n", MAX_FPS, DEFAULT_FPS);
        return 2;
    }
    return save(fps);
}
