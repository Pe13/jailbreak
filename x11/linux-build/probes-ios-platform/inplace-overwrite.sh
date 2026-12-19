#!/bin/sh
# inplace-overwrite: is a signed executable that was overwritten in place (same inode) killed at
# exec? Builds three small programs on the host (A; B, a different size; S, which can sleep),
# signs them, then on the device writes one over another in place (cat >, as scp does) or as a
# new file (rm + cp: new inode), and execs the result, with and without a process still running
# the old file.
#   host:   sh inplace-overwrite.sh build <dir>        (needs the cctools clang, SDK, ldid)
#   device: sh inplace-overwrite.sh run <dir>          (as mobile, dir under /var/jb/var/mobile/tmp)
# Context: Apple "Updating Mac Software" (developer.apple.com/documentation/security/
# updating-mac-software): the kernel caches signature information per file and does not flush it
# when the contents change.
set -u
mode=$1 dir=$2
if [ "$mode" = build ]; then
  printf '#include <stdio.h>\nint main(void){puts("variant A");return 0;}\n' > "$dir/vA.c"
  printf '#include <stdio.h>\nstatic volatile char big[300000] = {1};\nint main(void){puts("variant B (big)");return big[0]-1;}\n' > "$dir/vB.c"
  printf '#include <stdio.h>\n#include <stdlib.h>\n#include <unistd.h>\nint main(int c,char**v){puts("variant S");fflush(stdout);if(c>1)sleep(atoi(v[1]));return 0;}\n' > "$dir/vS.c"
  for v in A B S; do
    aarch64-apple-darwin-clang -arch arm64 -isysroot ~/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 \
      -O1 "$dir/v$v.c" -o "$dir/v$v" && ldid -S "$dir/v$v"
  done
  exit
fi
cd "$dir"
cp vA prog; chmod 755 prog
echo "1. fresh copy of A, inode $(ls -i prog | awk '{print $1}'):"; ./prog; echo "   exit $?"
cat vB > prog
echo "2. B written over it in place, inode $(ls -i prog | awk '{print $1}'):"; ./prog; echo "   exit $?"
rm -f prog; cp vB prog; chmod 755 prog
echo "3. deleted, B copied as a new file, inode $(ls -i prog | awk '{print $1}'):"; ./prog; echo "   exit $?"
cat vA > prog
echo "4. A written in place over the B that just ran:"; ./prog; echo "   exit $?"
rm -f prog; cp vA prog; chmod 755 prog; cat vB > prog
echo "5. new file A never run, then B written in place before any exec:"; ./prog; echo "   exit $?"
rm -f prog; cp vS prog; chmod 755 prog
./prog 6 & P=$!; sleep 1
cat vB > prog
echo "6. B written in place while the old program still runs from it:"; ./prog; echo "   exit $?"
wait $P; echo "   (the running one ended with exit $?)"
echo "7. the same file run again after the old process exited:"; ./prog; echo "   exit $?"
rm -f prog; cp vS prog; chmod 755 prog
./prog 4 & P=$!; sleep 1
rm -f prog; cp vB prog; chmod 755 prog
echo "8. old program still running, file deleted and B copied as a new file:"; ./prog; echo "   exit $?"
wait $P
rm -f prog
