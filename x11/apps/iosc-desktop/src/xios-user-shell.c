/*
 * The one place that turns a root launcher into the mobile user.
 *
 *   xios-user-shell                 mobile's login shell, for terminals
 *   xios-user-shell <cmd> [args]    runs <cmd> as mobile, for session launchers
 *
 * iosc stays root because it owns the display, and everything else in a desktop session starts
 * through this, so programs they spawn are mobile without any per-app setup. It sets the user's
 * identity and home, and clears the user's XDG directories so nothing inherits root's. Run as
 * mobile already, it skips the privilege drop and does the rest.
 *
 * It does not use su, which needs a PAM session that a terminal emulator's child cannot create.
 */
#include <errno.h>
#include <grp.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    struct passwd *pw = getpwnam("mobile");
    if (!pw) {
        fprintf(stderr, "xios-user-shell: no mobile user\n");
        return 1;
    }

    if (geteuid() == 0) {
        if (initgroups(pw->pw_name, pw->pw_gid) != 0 ||
            setgid(pw->pw_gid) != 0 ||
            setuid(pw->pw_uid) != 0) {
            fprintf(stderr, "xios-user-shell: cannot become mobile: %s\n", strerror(errno));
            return 1;
        }
    }

    const char *shell = (pw->pw_shell && pw->pw_shell[0]) ? pw->pw_shell : "/bin/sh";
    setenv("HOME", pw->pw_dir, 1);
    /* Makes NSHomeDirectory, and so Qt, use this home instead of /var/mobile, which
     * is iOS's own: on a rootless jailbreak nothing is written outside /var/jb. */
    setenv("CFFIXED_USER_HOME", pw->pw_dir, 1);
    setenv("USER", pw->pw_name, 1);
    setenv("LOGNAME", pw->pw_name, 1);
    setenv("SHELL", shell, 1);
    unsetenv("XDG_CONFIG_HOME");
    unsetenv("XDG_CACHE_HOME");
    unsetenv("XDG_DATA_HOME");
    unsetenv("XDG_STATE_HOME");
    if (chdir(pw->pw_dir) != 0) {
        fprintf(stderr, "xios-user-shell: cannot enter %s: %s\n", pw->pw_dir, strerror(errno));
    } else {
        /* The home is reached through the /var/jb symlink, so getcwd() returns the
         * physical /private/preboot/... path. bash and fish (and programs that only call
         * getcwd) take the logical path from PWD alone; without it a shell in the
         * desktop showed the physical path instead of ~. zsh falls back to $HOME. */
        setenv("PWD", pw->pw_dir, 1);
    }

    if (argc > 1) {
        execvp(argv[1], argv + 1);
        fprintf(stderr, "xios-user-shell: cannot run %s: %s\n", argv[1], strerror(errno));
        return 127;
    }

    /* A leading dash in argv[0] is what makes it a login shell. */
    const char *base = strrchr(shell, '/');
    char argv0[256];
    snprintf(argv0, sizeof(argv0), "-%s", base ? base + 1 : shell);
    execl(shell, argv0, (char *)NULL);
    fprintf(stderr, "xios-user-shell: cannot run %s: %s\n", shell, strerror(errno));
    return 1;
}
