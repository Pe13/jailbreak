# fish doesn't read profile.d/xios.sh. Without LC_CTYPE, programs started from fish over SSH (vim)
# fall back to the C locale and treat UTF-8 text as latin1: iOS has one UTF-8 locale, "UTF-8", and
# knows neither it_IT.UTF-8 nor C.UTF-8. A value set by the user wins.
if not set -q LC_CTYPE
    set -gx LC_CTYPE UTF-8
end
# The autoconf settings of profile.d/xios.sh: configure runs helpers with ${CONFIG_SHELL-/bin/sh}
# (iOS has no /bin/sh), and config.site names the build machine aarch64 (config.guess says
# 32-bit ARM from `uname -p`).
if not set -q CONFIG_SHELL
    set -gx CONFIG_SHELL /var/jb/bin/sh
end
if not set -q CONFIG_SITE
    set -gx CONFIG_SITE /var/jb/etc/config.site
end
