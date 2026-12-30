import sys, sweep as s
v,p,l,n,sp,acq=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),int(sys.argv[4]),sys.argv[5]=='1',0
for grp in sys.argv[6:]:
    hits=[]; c=0
    for sd in range(1,n+1):
        js=[s.Job(*map(int,t.split(',')),special=sp) for t in grp.split('/')]
        r=s.batch(v,[js],(p,l),seed=sd)
        f=[(x[1],x[3][:70]) for x in r if x[3] and not x[3].startswith('ZERO')]
        if f: hits.append((sd,f[0])); 
        if len(hits)>=3: break
    print(v,p,l,grp,sd,hits)
