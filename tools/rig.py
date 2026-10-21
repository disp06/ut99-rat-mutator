import numpy as np, os
W = os.environ.get("RATWORK", "work")
D=W+'/dump'
def m34(a):  # 12 floats col-major (cols 0..3, rows 0..2) -> 4x4
    M=np.eye(4); M[:3,:]=a.reshape(4,3).T; return M
class Rig:
    def __init__(s):
        s.nodes=[l.split(None,2) for l in open(f'{D}/nodes.txt').read().splitlines()]
        s.name=[n[2] if len(n)>2 else '' for n in s.nodes]; s.parent=[int(n[1]) for n in s.nodes]
        s.idx={n:i for i,n in enumerate(s.name)}
        t=np.fromfile(f'{D}/tris.bin',dtype=np.float32).view(np.int32).reshape(-1,10)
        tf=t.view(np.float32)
        s.tri=t[:,[0,3,6]].copy(); s.uv=np.stack([tf[:,[1,2]],tf[:,[4,5]],tf[:,[7,8]]],1); s.mat=t[:,9].copy()
        s.v=np.fromfile(f'{D}/verts.bin',dtype=np.float32).reshape(-1,3).astype(np.float64)
        c=np.fromfile(f'{D}/clusters.bin',dtype=np.float32).reshape(-1,13)
        s.cbone=c[:,0].view(np.int32).copy(); s.cg2b=np.array([m34(r[1:]) for r in c])
        W=[]; 
        for l in open(f'{D}/weights.txt'):
            p=l.split(); n=int(p[0]); W.append([(int(p[1+2*k]),float(p[2+2*k])) for k in range(n)])
        s.w=W
        nv=len(W); maxw=max(len(x) for x in W)
        s.wi=np.zeros((nv,maxw),int); s.ww=np.zeros((nv,maxw))
        for i,x in enumerate(W):
            for k,(ci,wt) in enumerate(x): s.wi[i,k]=ci; s.ww[i,k]=wt
        sw=s.ww.sum(1,keepdims=True); sw[sw==0]=1; s.ww/=sw
        fr=np.fromfile(f'{D}/frames.bin',dtype=np.float32).reshape(-1,len(s.name),12)
        s.frames={}
        lines=[l.split() for l in open(f'{D}/frames.txt').read().splitlines()]
        for i,l in enumerate(lines):
            s.frames.setdefault(l[0],[]).append(i)
        s.fr=fr
    def world(s,fi):
        return np.array([m34(x) for x in s.fr[fi]])
    def skin(s,W,verts=None,wi=None,ww=None):
        verts=s.v if verts is None else verts; wi=s.wi if wi is None else wi; ww=s.ww if ww is None else ww
        M=np.einsum('cij,cjk->cik',W[s.cbone],s.cg2b)  # per cluster
        vh=np.c_[verts,np.ones(len(verts))]
        out=np.zeros((len(verts),3))
        for k in range(wi.shape[1]):
            Mk=M[wi[:,k]]  # nv,4,4
            out+=ww[:,k:k+1]*np.einsum('nij,nj->ni',Mk,vh)[:,:3]
        return out

def rotx(a):
    c,s=np.cos(a),np.sin(a); M=np.eye(4); M[1,1]=c;M[1,2]=-s;M[2,1]=s;M[2,2]=c; return M
def roty(a):
    c,s=np.cos(a),np.sin(a); M=np.eye(4); M[0,0]=c;M[0,2]=s;M[2,0]=-s;M[2,2]=c; return M
def rotz(a):
    c,s=np.cos(a),np.sin(a); M=np.eye(4); M[0,0]=c;M[0,1]=-s;M[1,0]=s;M[1,1]=c; return M
def trans(v):
    M=np.eye(4); M[:3,3]=v; return M

def _order(r):
    if hasattr(r,'_ord'): return r._ord
    depth=[0]*len(r.parent)
    for i in range(len(r.parent)):
        d=0;p=r.parent[i]
        while p>=0: d+=1;p=r.parent[p]
        depth[i]=d
    r._ord=sorted(range(len(r.parent)),key=lambda i:depth[i]); return r._ord

def pose(r, W, edits):
    """edits: {bone_name: 4x4 world-space rotation (about the bone's own pivot)}"""
    L=[None]*len(W)
    for i,p in enumerate(r.parent):
        L[i]=W[i] if p<0 else np.linalg.inv(W[p])@W[i]
    N=W.copy()
    for i in _order(r):
        p=r.parent[i]
        N[i]=L[i] if p<0 else N[p]@L[i]
        nm=r.name[i]
        if nm in edits:
            piv=N[i][:3,3]
            N[i]=trans(piv)@edits[nm]@trans(-piv)@N[i]
    return N
Rig.pose=pose
