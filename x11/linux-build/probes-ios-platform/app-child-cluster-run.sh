#!/var/jb/bin/bash
# app-child-cluster-run.sh: as root on the iPad, with cpu-cluster, app-child-cluster.sh and the
# dylib (acc.dylib) in /var/jb/var/mobile/tmp/acc. Brings the Xios app to the front, loads the
# dylib, moves to another app after 6 s and kills the Xios app after 41 s. Takes over the screen
# for about a minute.
export PATH=/var/jb/usr/bin:/var/jb/bin:/var/jb/usr/sbin:$PATH
D=/var/jb/var/mobile/tmp/acc; cd $D; rm -f child.txt spawn.txt; chown -R mobile $D
icli app launch com.max.xios >/dev/null 2>&1; sleep 3
P=$(ps ax -o pid,command | awk '/Xios.app\/Xios$/{print $1}' | head -1)
timeout 30 opainject $P $D/acc.dylib >/dev/null 2>&1; echo "$(date +%T) loaded into Xios ($P), app in front"
sleep 6; icli app launch ${OTHER_APP:-wiki.qaq.iGhostVT} >/dev/null 2>&1; echo "$(date +%T) app in background"
sleep 35; kill $P; sleep 1; echo "$(date +%T) Xios app killed, alive: $(ps -o pid= -p $P || echo no)"
n=0; until grep -q END child.txt 2>/dev/null || [ $n -gt 120 ] || { [ $n -gt 5 ] && ! ps ax | grep -q '[a]pp-child-cluster.sh'; }; do sleep 1; n=$((n+1)); done
cat spawn.txt child.txt; ps ax | grep -c '[a]pp-child-cluster.sh' | sed 's/^/child scripts still running: /'
