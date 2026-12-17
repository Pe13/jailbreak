#!/bin/sh
# cache-delete-paths: does iOS's cache cleaner (CacheDelete) know the rootless prefix? Read-only:
# lists its registered services and the paths built into its programs, looks for the prefix or its
# volume in them, and compares the volumes. It does NOT trigger a purge (that would empty the
# caches of the owner's iOS apps), so it shows what the programs name, not what a purge does.
#   device: sh cache-delete-paths.sh       (as root)
# Not covered: code in the dyld shared cache (CacheDelete.framework itself, which is not a file
# on disk) and plugins inside other daemons.
PATH=/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:$PATH
CD=/System/Library/CacheDelete
PROGS="/System/Library/PrivateFrameworks/CacheDelete.framework/deleted
/System/Library/PrivateFrameworks/CacheDelete.framework/deleted_helper
/System/Library/CoreServices/CacheDeleteAppContainerCaches
/System/Library/CoreServices/CacheDeleteDaily
/usr/libexec/dirs_cleaner"
echo "1. registered services ($CD): $(ls $CD | wc -l)"; ls $CD
echo "2. service lists naming the prefix or its volume:"
grep -alE "/var/jb|preboot" $CD/*.plist || echo "   none"
echo "3. per program: size, mentions of /var/jb or preboot, container and Caches paths"
for p in $PROGS; do
  [ -f "$p" ] || { echo "$p: missing"; continue; }
  echo "$p: $(wc -c < "$p") bytes, prefix mentions: $(strings -a "$p" | grep -ciE '/var/jb|preboot')"
  strings -a "$p" | grep -E "^/private/var/(mobile/(Containers|Library/Caches)|tmp|vm)|^Library/Caches|^/tmp" | sort -u | sed 's/^/   /'
done
echo "4. volumes (KB): same size and free space, different device"
df -k /private/var /private/preboot | awk '{print "   " $1, $2, $4, $NF}'
echo "5. /var/jb is on: $(df /var/jb/ | awk 'NR==2{print $NF}')"
echo "6. last CacheDelete activity, and files over 30 days old still in our caches"
ls -ld /private/var/mobile/Library/Caches/com.apple.cache_delete/CacheDeleteAnalytics.plist | awk '{print "   " $6, $7, $8}'
for d in /var/jb/var/mobile/.cache /var/jb/var/mobile/Library/Caches; do
  echo "   $d: $(find $d -type f -mtime +30 | wc -l)"
done
