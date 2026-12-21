#!/var/jb/bin/bash
# cpu-cluster-contexts.sh: runs cpu-cluster from the places a process can be started on the
# iPad, to see which get performance cores. Run as root, with cpu-cluster (signed) next to it
# in /var/jb/var/mobile/tmp/cpuc:  ssh root@<ip> /var/jb/bin/bash /var/jb/var/mobile/tmp/cpuc/cpu-cluster-contexts.sh
# Loads and removes launchd jobs of its own (labels test.xios.cpuc.*, and com.dropbear.sshd2,
# a label in Apple's jetsamproperties database that nothing on the device uses; checked
# first). launchd starts jobs with PATH=/usr/bin:/bin:/usr/sbin:/sbin, without /var/jb, so the
# job command sets PATH itself (else bash exits 127). With a niri session running it also asks niri to spawn the probe.
export PATH=/var/jb/usr/local/bin:/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin:/usr/bin:/bin
D=/var/jb/var/mobile/tmp/cpuc
cd $D || exit 1
chown -R mobile $D

job() {  # job <label> <tag> <extra plist keys> [parallel]: run cpu-cluster from a launchd job as mobile
	local label=$1 tag=$2 extra=$3 par=${4:-1}
	cat > $D/$label.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>/var/jb/bin/bash</string><string>-c</string>
<string>export PATH=$PATH; cd $D; for i in \$(seq 1 $par); do ./cpu-cluster '$tag' 2 &gt; out-$label-\$i.txt &amp; done; wait; touch done-$label</string></array>
<key>UserName</key><string>mobile</string>
<key>ProcessType</key><string>Interactive</string>$extra
<key>RunAtLoad</key><true/>
</dict></plist>
EOF
	rm -f done-$label out-$label-*.txt
	launchctl bootstrap system $D/$label.plist 2>/dev/null
	local n=0; until [ -f done-$label ] || [ $n -gt 120 ]; do sleep 1; n=$((n+1)); done
	launchctl bootout system/$label 2>/dev/null
	echo "launchd: $(launchctl print user/501/$label 2>/dev/null | grep -c .) lines left for $label"
	cat out-$label-*.txt; rm -f $D/$label.plist out-$label-*.txt done-$label
}

echo "== $(date '+%F %T') $(uname -m) $(sw_vers -productVersion 2>/dev/null)"
echo "-- 1. SSH session, as mobile"
su mobile -c "$D/cpu-cluster ssh-mobile 2"
echo "-- 2. SSH session, as root"
$D/cpu-cluster ssh-root 2
echo "-- 3. SSH session, QoS clamped (taskpolicy -c utility / background)"
taskpolicy -c utility $D/cpu-cluster ssh+utility 1
taskpolicy -c background $D/cpu-cluster ssh+background 1
echo "-- 4. launchd job, ProcessType Interactive, as mobile"
job test.xios.cpuc.a launchd-interactive ""
echo "-- 5. same, plus POSIXSpawnType Interactive, EnergyEfficiencyMode UserInterface, JetsamPriority 180 in the plist"
job test.xios.cpuc.b launchd+plist-keys "<key>POSIXSpawnType</key><string>Interactive</string><key>EnergyEfficiencyMode</key><string>UserInterface</string><key>JetsamProperties</key><dict><key>JetsamPriority</key><integer>180</integer></dict>"
echo "-- 6. job 4's plist under the label com.dropbear.sshd2 (UserInterface in Apple's database)"
if launchctl print user/501/com.dropbear.sshd2 >/dev/null 2>&1; then echo "label in use, skipped"; else job com.dropbear.sshd2 launchd-label-sshd2 ""; fi
echo "-- 7. job 4 with 8 copies at once (4 efficiency + 4 performance cores on the M1)"
job test.xios.cpuc.c launchd-x8 "" 8
echo "-- 8. 8 copies at once from SSH"
for i in 1 2 3 4 5 6 7 8; do su mobile -c "$D/cpu-cluster ssh-x8 2" > out-ssh8-$i.txt & done; wait; cat out-ssh8-*.txt; rm -f out-ssh8-*.txt
RT=$(ls -d /var/jb/tmp/xios-niri-runtime-* 2>/dev/null | head -1)
if [ -n "$RT" ] && S=$(ls $RT/niri.*.sock 2>/dev/null | head -1) && [ -n "$S" ]; then
	echo "-- 9. spawned by niri (desktop session started by ioscd)"
	rm -f $D/out-niri.txt
	su mobile -c "XDG_RUNTIME_DIR=$RT NIRI_SOCKET=$S niri msg action spawn -- /var/jb/bin/bash -c '$D/cpu-cluster niri-spawn 2 > $D/out-niri.tmp; mv $D/out-niri.tmp $D/out-niri.txt'" >/dev/null 2>&1
	n=0; until [ -f $D/out-niri.txt ] || [ $n -gt 60 ]; do sleep 1; n=$((n+1)); done
	cat $D/out-niri.txt; rm -f $D/out-niri.txt
fi
echo "-- 10. jetsam band and launchd view of the daemons involved"
for j in com.openssh.sshd com.max.ioscd wiki.qaq.ighostvtd; do
	echo "$j: $(launchctl print user/501/$j 2>/dev/null | grep -E 'spawn type|jetsam priority' | tr -s '\t ' ' ' | tr '\n' ';')"
done
