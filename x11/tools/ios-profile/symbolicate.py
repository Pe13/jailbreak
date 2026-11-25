import sys,re,subprocess,bisect,os,glob,functools
B='/home/pi/repos/Procursus-roothide/build_work/iphoneos-arm64-rootless/1900/'
ST='/home/pi/repos/Procursus-roothide/build_stage/iphoneos-arm64-rootless/1900/'
BB='/home/pi/repos/Procursus-roothide/build_base/iphoneos-arm64-rootless/1900/var/jb/'
def find(n):
    c=glob.glob(B+'kwin/build/bin/'+n)+glob.glob(B+'kwin/build/bin/*.app/'+n)+[B+'ladybird/build/libexec/ladybird/'+n,B+'ladybird/build/bin/'+n.replace('.real','')]+glob.glob(BB+'usr/lib/'+n)+glob.glob(BB+'lib/angle/'+n)+glob.glob(ST+'*/var/jb/Applications/KDE/'+n+'.app/'+n)+glob.glob(ST+'*/var/jb/usr/bin/'+n)+glob.glob(ST+'*/var/jb/usr/local/bin/'+n)+glob.glob(ST+'*/var/jb/usr/lib/'+n)
    for p in c:
        if os.path.isfile(p): return p
@functools.lru_cache(None)
def tab(n):
    p=find(n)
    if not p: return None
    o=subprocess.run(['llvm-nm','-C','--defined-only',p],capture_output=True,text=True).stdout
    s=sorted((int(l[:16],16)&0xffffffff,l[19:]) for l in o.splitlines() if len(l)>19 and l[17] in 'tTsS')
    return [a for a,_ in s],s
def sym(m):
    n,o=m.rsplit('+0x',1); t=tab(n)
    if not t or not t[0]: return m
    i=bisect.bisect_right(t[0],int(o,16))-1
    return n+'`'+re.sub(r'\(.*','',t[1][i][1]) if i>=0 else m
for l in open(sys.argv[1],errors='replace'):
    l=l.rstrip('\n')
    if l.startswith('#'): print(l); continue
    f=l.split(';'); print(';'.join([f[0]]+[sym(x) if '+0x' in x and '`' not in x else x for x in f[1:]]))
