# fish doesn't read profile.d/xios.sh. Without LC_CTYPE, programs started from fish over SSH (vim)
# fall back to the C locale and treat UTF-8 text as latin1: iOS has one UTF-8 locale, "UTF-8", and
# knows neither it_IT.UTF-8 nor C.UTF-8. A value set by the user wins.
if not set -q LC_CTYPE
    set -gx LC_CTYPE UTF-8
end
