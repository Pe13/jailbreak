#!/var/jb/bin/bash
# launchd-submit-jpi.sh: as root on the iPad, with launchd-submit-jpi.c and cpu-cluster in
# /var/jb/var/mobile/tmp/cpuc. Submits a cpu-cluster job without and with
# _JetsamPropertiesIdentifier=com.openssh.sshd, prints its domain, jetsam band and clock, removes it.
export PATH=/var/jb/usr/bin:/var/jb/bin:$PATH
cd /var/jb/var/mobile/tmp/cpuc && clang -O1 launchd-submit-jpi.c -o launchd-submit-jpi -framework CoreFoundation 2>&1 | grep -E "error" ; chown -R mobile .
for t in "test.xios.jpi-submit.none -" "test.xios.jpi-submit.sshd com.openssh.sshd"; do set -- $t
  rm -f out-$1.txt; ./launchd-submit-jpi submit $1 $2
  n=0; until [ -s out-$1.txt ] || [ $n -gt 20 ]; do sleep 1; n=$((n+1)); done
  echo "$1: $(launchctl print system/$1 2>/dev/null | grep -E 'jetsam priority|domain' | tr -s '\t ' ' ' | tr '\n' ' ')"; cat out-$1.txt 2>/dev/null || echo "(no output)"
  ./launchd-submit-jpi remove $1 >/dev/null; launchctl bootout system/$1 2>/dev/null; rm -f out-$1.txt
done
