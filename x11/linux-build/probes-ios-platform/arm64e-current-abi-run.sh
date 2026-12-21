#!/var/jb/bin/bash
# arm64e-current-abi-run.sh: as root on the iPad, with XiosABITest.dylib, XiosABITest.plist and arm64e-current-abi-regions.c
# (below) in /var/jb/var/mobile/tmp. Moves ElleKit's OldABI.dylib and the old-ABI tweak XiosCmdQ aside,
# resprings with the test tweak, lists the ElleKit images SpringBoard loaded, switches apps to
# fire the hook, prints the results, then puts everything back and resprings again.
export PATH=/var/jb/usr/bin:/var/jb/bin:/var/jb/usr/sbin:$PATH
T=/var/jb/var/mobile/tmp; B=$T/abibak; L=/var/jb/usr/lib; mkdir -p $B
cd $T && clang -O1 arm64e-current-abi-regions.c -o regions
mv $L/ellekit/OldABI.dylib $B/ && mv $L/TweakInject/XiosCmdQ.dylib $L/TweakInject/XiosCmdQ.plist $B/ && echo "moved aside: $(ls $B | tr '\n' ' ')"
mv $T/XiosABITest.dylib $T/XiosABITest.plist $L/TweakInject/
rm -f $T/abitest.txt; T0=$(date +%s); sbreload >/dev/null 2>&1; sleep 15
P=$(ps ax -o pid,command | awk '/[S]pringBoard.app\/SpringBoard$/{print $1}')
echo "== SpringBoard $P, ElleKit images loaded:"; ./regions $P ellekit | sed 's#.*/usr/lib/##'; ./regions $P TweakInject | sed 's#.*/usr/lib/##'
icli app launch com.max.xios >/dev/null 2>&1; sleep 3; icli app launch wiki.qaq.iGhostVT >/dev/null 2>&1; sleep 3
echo "== results"; cat $T/abitest.txt
echo "== SpringBoard crash reports since: $(find /var/mobile/Library/Logs/CrashReporter -name 'SpringBoard*' -newermt "@$T0" | wc -l)"
echo "== restoring"
rm -f $L/TweakInject/XiosABITest.dylib $L/TweakInject/XiosABITest.plist
mv $B/OldABI.dylib $L/ellekit/ && mv $B/XiosCmdQ.dylib $B/XiosCmdQ.plist $L/TweakInject/ && rmdir $B
sbreload >/dev/null 2>&1; sleep 12
P=$(ps ax -o pid,command | awk '/[S]pringBoard.app\/SpringBoard$/{print $1}')
echo "after restore, SpringBoard $P loads: $(./regions $P OldABI | sed 's#.*/##') $(./regions $P XiosCmdQ | sed 's#.*/##')"
icli app launch wiki.qaq.iGhostVT >/dev/null 2>&1
rm -f regions arm64e-current-abi-regions.c abitest.txt
