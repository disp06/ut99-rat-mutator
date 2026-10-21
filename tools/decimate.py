import numpy as np, heapq
from collections import defaultdict
def decimate(P, tri, uv, target, lock_extra=None):
    """Edge-collapse to existing vertices (keeps vertex subset). tri: (n,3) int; uv: (n,3,2).
    Returns new tri, uv, list of kept vertex ids."""
    tri=[list(t) for t in tri]; uv=[[tuple(c) for c in u] for u in uv]
    alive=[True]*len(tri); nalive=len(tri)
    vf=defaultdict(set)
    for f,t in enumerate(tri):
        for v in t: vf[v].add(f)
    # seam / boundary detection
    vuv=defaultdict(set); edgecount=defaultdict(int)
    for f,t in enumerate(tri):
        for k in range(3):
            vuv[t[k]].add((round(uv[f][k][0],4),round(uv[f][k][1],4)))
            e=tuple(sorted((t[k],t[(k+1)%3]))); edgecount[e]+=1
    locked=set(v for v,s in vuv.items() if len(s)>1)
    for e,c in edgecount.items():
        if c!=2: locked.update(e)
    if lock_extra is not None: locked.update(lock_extra)
    def plane(f):
        a,b,c=P[tri[f]]; n=np.cross(b-a,c-a); ar=np.linalg.norm(n)
        if ar<1e-12: return np.zeros((4,4))
        n/=ar; d=-n@a; p=np.r_[n,d]; return np.outer(p,p)*ar
    Q=defaultdict(lambda: np.zeros((4,4)))
    for f in range(len(tri)):
        q=plane(f)
        for v in tri[f]: Q[v]=Q[v]+q
    ver=defaultdict(int); heap=[]
    def cost(a,b):  # move a onto b
        if a in locked: return None
        v=np.r_[P[b],1.0]; return float(v@(Q[a]+Q[b])@v)
    def push_edges(v):
        nb=set()
        for f in vf[v]:
            nb.update(tri[f])
        nb.discard(v)
        for u in nb:
            for a,b in ((v,u),(u,v)):
                c=cost(a,b)
                if c is not None: heapq.heappush(heap,(c,a,b,ver[a],ver[b]))
    for v in list(vf.keys()): push_edges(v)
    def nbrs(v):
        s=set()
        for f in vf[v]: s.update(tri[f])
        s.discard(v); return s
    while nalive>target and heap:
        c,a,b,va,vb=heapq.heappop(heap)
        if ver[a]!=va or ver[b]!=vb or not vf[a] or not vf[b]: continue
        shared=[f for f in vf[a] if b in tri[f]]
        if not shared: continue
        # link condition
        common=nbrs(a)&nbrs(b)
        if len(common)!=len(shared): continue
        # flip check
        ok=True
        for f in vf[a]:
            if f in shared: continue
            t=tri[f]; p_old=P[t]; t2=[b if x==a else x for x in t]; p_new=P[t2]
            n0=np.cross(p_old[1]-p_old[0],p_old[2]-p_old[0]); n1=np.cross(p_new[1]-p_new[0],p_new[2]-p_new[0])
            l0=np.linalg.norm(n0); l1=np.linalg.norm(n1)
            if l1<1e-12 or (n0@n1)<0.3*l0*l1: ok=False;break
        if not ok: continue
        # uv of b on a's side
        sf=shared[0]; buv=uv[sf][tri[sf].index(b)]
        for f in shared:
            alive[f]=False; nalive-=1
            for v in tri[f]: vf[v].discard(f)
        for f in list(vf[a]):
            k=tri[f].index(a); tri[f][k]=b; uv[f][k]=buv; vf[b].add(f)
        vf[a]=set(); Q[b]=Q[b]+Q[a]; ver[b]+=1
        for u in nbrs(b): ver[u]+=1
        push_edges(b)
        for u in nbrs(b): push_edges(u)
    idx=[f for f in range(len(tri)) if alive[f]]
    nt=np.array([tri[f] for f in idx]); nuv=np.array([uv[f] for f in idx])
    return nt, nuv, idx, locked

if __name__ == '__main__':
    # Reduce the rat body in its four-legged stop pose and save the result for bake.py.
    import os, sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from rig import Rig, W
    r = Rig()
    P = r.skin(r.world(r.frames['Mammals|run_end_A'][10]))
    nt, nuv, idx, locked = decimate(P, r.tri, r.uv, int(sys.argv[1]) if len(sys.argv) > 1 else 4500)
    np.savez(W + '/dec.npz', tri=nt, uv=nuv, idx=np.array(idx), mat=r.mat[idx])
    print('triangles', len(nt), 'vertices', len(np.unique(nt)))
