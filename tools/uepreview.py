import numpy as np, os, json, sys
W = os.environ.get("RATWORK", "work")
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
from matplotlib.collections import PolyCollection
from PIL import Image
O=W+'/out'
A=np.load(f'{O}/frames_ue.npy'); tri=np.load(f'{O}/tri.npy'); uv=np.load(f'{O}/uv.npy')
tex=np.asarray(Image.open(f'{O}/Textures/RatSkin.pcx').convert('RGB'))/255.
S=json.load(open(f'{O}/sequences.json'))
uvc=uv.mean(1); px=np.clip((uvc[:,0]*512).astype(int),0,511); py=np.clip(((1-uvc[:,1])*512).astype(int),0,511)
col=tex[py,px]
def draw(ax,P,view,title):
    # UE: X fwd, Y right, Z up. side view from the rat's left (camera at -Y looking +Y): screen x = X, y = Z
    if view=='side': a,b,d,sg=0,2,1,1
    elif view=='front': a,b,d,sg=1,2,0,-1
    else: a,b,d,sg=0,1,2,-1
    T=P[tri]; n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0])
    vis = (n[:,d]*sg) < 0  # facing camera (camera on the negative side of d for side view)
    depth=T[:,:,d].mean(1)*sg
    o=np.argsort(-depth)
    nn=n/ (np.linalg.norm(n,axis=1,keepdims=True)+1e-9)
    light=0.35+0.65*np.clip(-(nn@np.array([0.3,-0.5,-0.8]))*-1,0,1)
    fc=np.clip(col*light[:,None]*1.6,0,1)
    keep=[i for i in o if vis[i]]
    ax.add_collection(PolyCollection(T[keep][:,:,[a,b]],facecolors=fc[keep],edgecolors='none'))
    ax.autoscale(); ax.set_aspect('equal'); ax.set_title(title,fontsize=8); ax.set_facecolor('#9ab')
if __name__=='__main__':
    items=[('RatIdle',0),('RatSit',20),('RatRun',5),('RatWalk',4),('RatBite',4),('RatDie',8),('RatDie',19),('RatJump',0)]
    fig,axs=plt.subplots(4,2,figsize=(12,11)); axs=axs.ravel()
    for ax,(nm,k) in zip(axs,items):
        f=S[nm][0]+k; draw(ax,A[f],'side',f'{nm} {k}')
        ax.axhline(-36,color='k',lw=0.5); ax.set_ylim(-40,10); ax.set_xlim(-75,35)
    plt.tight_layout(); plt.savefig(sys.argv[1] if len(sys.argv)>1 else '/tmp/claude-0/ue1.png',dpi=70)
