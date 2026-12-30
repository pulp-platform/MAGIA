"""stall.py <variant> <job[/job]> <from> <to> <len>...: one stall of the memory at every cycle of the range"""
import sys, sweep as s
v,grp,a,b=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])
st=[(c,l) for l in map(int,sys.argv[5].split(',')) for c in range(a,b)]
if len(sys.argv)>6: st=[(c,l,l+g,int(sys.argv[6])) for c,l in st for g in range(1,14)]
gr=[[s.Job(*map(int,t.split(','))) for t in grp.split('/')] for _ in st]
res=s.batch(v,gr,stall=st,timeout=5000)
n=len(gr[0]); hits=[(st[i//n],r[1],r[3][:75]) for i,r in enumerate(res) if r[3]]
print(v,grp,len(st),len(hits),hits[:4])
