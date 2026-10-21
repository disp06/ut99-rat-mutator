import sys, os, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.collections import PolyCollection
def draw(ax, P, tri, view, title=''):
    # view: 'side' (x=Y? ) choose axes
    a,b,d={'side':(1,2,0),'top':(1,0,2),'front':(0,2,1)}[view]
    T=P[tri]; depth=T[:,:,d].mean(1); order=np.argsort(depth if view!='top' else depth)
    T=T[order]
    n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9
    shade=0.3+0.7*np.abs(n[:,d])
    pc=PolyCollection(T[:,:,[a,b]],facecolors=plt.cm.gray(shade),edgecolors='none')
    ax.add_collection(pc); ax.autoscale(); ax.set_aspect('equal'); ax.set_title(title,fontsize=8)
if __name__=='__main__':
    from rig import Rig
    r=Rig()
    names=sys.argv[2:]
    fig,axs=plt.subplots(len(names),2,figsize=(10,3*len(names)))
    axs=np.atleast_2d(axs)
    for i,nm in enumerate(names):
        st,k=nm.rsplit(':',1); fi=r.frames[st][int(k)]
        P=r.skin(r.world(fi))
        draw(axs[i,0],P,r.tri,'side',nm+' side'); draw(axs[i,1],P,r.tri,'top',nm+' top')
    plt.tight_layout(); plt.savefig(sys.argv[1],dpi=80)
