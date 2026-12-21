# Started by app-child-cluster.dylib as a child of the app: 40 timed runs of cpu-cluster.
cd /var/jb/var/mobile/tmp/acc
for i in $(seq 1 40); do echo "$(date +%T) $(./cpu-cluster app-child 1)"; done > child.txt 2>&1
echo END >> child.txt
