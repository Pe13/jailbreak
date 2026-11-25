import sys,collections
L=[l.rstrip('\n').split(';') for l in open(sys.argv[1]) if not l.startswith('#')]
N=[l for l in open(sys.argv[1]) if l.startswith('#')]
k=int(sys.argv[2]); n=len(L) or 1
print('on-cpu samples',len(L),N)
for title,fn in (('THREAD',lambda f:[f[0]]),('SELF',lambda f:[f[1]] if len(f)>1 else []),('INCLUSIVE',lambda f:set(f[1:]))):
    c=collections.Counter(); [c.update(fn(f)) for f in L]
    print('--',title); [print('%5.1f%% %s'%(100*v/n,x[:150])) for x,v in c.most_common(8 if title=='THREAD' else k)]
