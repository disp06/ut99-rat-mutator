"""Bake the FBX rat into an Unreal Engine 1 vertex mesh (_d.3d / _a.3d) + 8-bit texture.

Sequences (frames at 30 fps unless noted):
  RatIdle  - four-legged idle with sniffing head and swaying tail (procedural on the stop pose)
  RatSit   - sitting up and sniffing (idle_A2 from the source, 15 fps)
  RatRun   - run cycle (run_A1)
  RatWalk  - walk cycle (walk_A1)
  RatBite  - lunge + jaw snap (procedural)
  RatDie   - death roll onto the back (procedural)
  RatJump, RatLand, RatHit - single poses
"""
import sys, os, struct, json
import numpy as np, os
W = os.environ.get("RATWORK", "work")
sys.path.insert(0, os.path.dirname(__file__))
from rig import Rig, rotx, roty, rotz, trans

OUT = sys.argv[1] if len(sys.argv) > 1 else W+'/out'
CM_TO_UU = 2.2          # 22 cm body -> ~48 UU at DrawScale 1.0
FEET_Z = -36.0          # collision half-height of the standard rat (brief: CollisionHeight = 36)
CENTER_Y_CM = -2.5      # body centre along the FBX forward axis (rat faces -Y)
RAW = 12.0              # raw units per UU in the packed vertex format

r = Rig()
dec = np.load(W+'/dec.npz')
tri_full = dec['tri']; uv_full = dec['uv']; mat_full = dec['mat']
keep = np.unique(tri_full)
remap = -np.ones(len(r.v), int); remap[keep] = np.arange(len(keep))
tri = remap[tri_full]
kv = r.v[keep]; kwi = r.wi[keep]; kww = r.ww[keep]

def skinK(W):
    return r.skin(W, kv, kwi, kww)

def frame_of(stack, k):
    return r.world(r.frames[stack][k])

def smooth(x):
    x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)

def bump(t, a, b):  # 0 -> 1 -> 0 between a and b
    if t <= a or t >= b: return 0.0
    m = (a + b) / 2
    return smooth((t - a) / (m - a)) if t < m else smooth((b - t) / (b - m))

STOP = frame_of('Mammals|run_end_A', 10)   # four-legged standing pose
tail_bones = [n for n in r.name if n.startswith('Tail.00')]

seqs = []   # (name, frames list of (nv,3) arrays in FBX cm, rate)

# --- RatIdle: 30 frames, seamless loop
fr = []
for k in range(30):
    a = 2 * np.pi * k / 30
    e = {'Head_Head.001': rotz(0.18 * np.sin(a)) @ rotx(0.07 * np.sin(2 * a)),
         'Head_Jaw.001': rotx(0.06 * max(0, np.sin(3 * a)))}
    for i, b in enumerate(tail_bones):
        e[b] = rotz(0.05 * np.sin(a + i * 0.6))
    fr.append(skinK(r.pose(STOP, e)))
seqs.append(('RatIdle', fr, 15.0))

# --- RatSit: idle_A2 every 2nd frame (50 frames)
st = r.frames['Mammals|idle_A2']
seqs.append(('RatSit', [skinK(r.world(st[k])) for k in range(0, len(st) - 1, 2)], 15.0))

# --- RatRun / RatWalk: drop the duplicated last frame
st = r.frames['Mammals|run_A1']
seqs.append(('RatRun', [skinK(r.world(st[k])) for k in range(len(st) - 1)], 30.0))
st = r.frames['Mammals|walk_A1']
seqs.append(('RatWalk', [skinK(r.world(st[k])) for k in range(len(st) - 1)], 30.0))

# --- RatBite: 12 frames
fr = []
for k in range(12):
    t = k / 11.0
    lunge = bump(t, 0.0, 1.0)
    jaw = bump(t, 0.05, 0.5) * 0.75 + bump(t, 0.55, 0.85) * 0.15
    e = {'Root': trans([0, -2.2 * lunge, -0.4 * lunge]),
         'Head_Head.001': rotx(0.30 * bump(t, 0.2, 0.75) - 0.12 * bump(t, 0.0, 0.3)),
         'Head_Jaw.001': rotx(jaw)}
    fr.append(skinK(r.pose(STOP, e)))
seqs.append(('RatBite', fr, 30.0))

# --- RatDie: 20 frames, roll onto the back
fr = []
for k in range(20):
    t = k / 19.0
    roll = np.pi * 0.5 * smooth(t / 0.6)
    hop = 1.2 * bump(t, 0.0, 0.45)
    e = {'Head_Jaw.001': rotx(0.6 * smooth(t / 0.4)),
         'Head_Head.001': rotx(-0.35 * smooth(t / 0.5))}
    for i, b in enumerate(tail_bones):
        e[b] = rotz(0.25 * smooth(t) * (1 if i % 2 else -1))
    P = skinK(r.pose(STOP, e))
    piv = np.array([0, P[:, 1].mean(), 4.0])
    c, s = np.cos(roll), np.sin(roll)
    R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])   # roll about the forward (Y) axis
    P = (P - piv) @ R.T + piv
    P[:, 2] += -P[:, 2].min() * smooth(t / 0.6) + hop  # settle on the floor
    fr.append(P)
seqs.append(('RatDie', fr, 25.0))

# --- single poses
st = r.frames['Mammals|run_A1']
seqs.append(('RatJump', [skinK(r.world(st[4]))], 30.0))
seqs.append(('RatLand', [skinK(r.world(r.frames['Mammals|run_end_A'][0]))], 30.0))
seqs.append(('RatHit', [skinK(r.pose(STOP, {'Head_Head.001': rotx(-0.3), 'Root': trans([0, 1.0, 0])}))], 30.0))

# ---------------------------------------------------------------------------
# Convert FBX (right-handed Z-up, cm, facing -Y) to UE (left-handed: X fwd, Y right, Z up)
def to_ue(P):
    X = -(P[:, 1] - CENTER_Y_CM) * CM_TO_UU
    Y = -P[:, 0] * CM_TO_UU
    Z = P[:, 2] * CM_TO_UU + FEET_Z
    return np.stack([X, Y, Z], 1)

allf = []
starts = {}
for name, frames, rate in seqs:
    starts[name] = (len(allf), len(frames), rate)
    allf += [to_ue(P) for P in frames]
A = np.array(allf)
print('frames', len(A), 'verts', A.shape[1], 'tris', len(tri))
print('UE bbox', A.min((0, 1)).round(1), A.max((0, 1)).round(1))
raw = np.round(A * RAW).astype(int)
assert abs(raw[..., 0]).max() < 1023 and abs(raw[..., 1]).max() < 1023 and abs(raw[..., 2]).max() < 511, 'out of packed range'

# winding: stock UT meshes have outward normals with the math cross product in raw space
P0 = A[starts['RatRun'][0]]
T = P0[tri]; n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); c = T.mean(1) - P0.mean(0)
ratio = ((n * c).sum(1) > 0).mean()
if ratio < 0.5:
    tri = tri[:, [0, 2, 1]]; uv_full = uv_full[:, [0, 2, 1]]
    print('winding flipped, outward ratio was', round(ratio, 3))
else:
    print('winding kept, outward ratio', round(ratio, 3))

# polygon types: whiskers / fur-card region of the atlas are two-sided
uvc = uv_full.mean(1)
twosided = (uvc[:, 0] > 0.79) & (uvc[:, 1] > 0.54)
ptype = np.where(twosided, 1, 0)
print('two-sided tris', int(twosided.sum()))

def uvbyte(u, v):
    return int(np.clip(round(u * 256), 0, 255)), int(np.clip(round((1 - v) * 256), 0, 255))

os.makedirs(f'{OUT}/Models', exist_ok=True); os.makedirs(f'{OUT}/Textures', exist_ok=True)
TEXNUM = 6
# weapon triangle near the mouth (special face, not rendered)
P0 = A[starts['RatIdle'][0]]
mouth = np.argsort(-P0[:, 0])[:3]
polys = []
for t, u, ty in zip(tri, uv_full, ptype):
    b = [uvbyte(*u[i]) for i in range(3)]
    polys.append(struct.pack('<3HBB6BBB', int(t[0]), int(t[1]), int(t[2]), int(ty), 0,
                             b[0][0], b[0][1], b[1][0], b[1][1], b[2][0], b[2][1], TEXNUM, 0))
polys.append(struct.pack('<3HBB6BBB', int(mouth[0]), int(mouth[1]), int(mouth[2]), 8, 0, 0, 0, 0, 0, 0, 0, TEXNUM, 0))
with open(f'{OUT}/Models/PlayableRat_d.3d', 'wb') as f:
    f.write(struct.pack('<HH', len(polys), A.shape[1]) + b'\0' * 44)
    f.write(b''.join(polys))
with open(f'{OUT}/Models/PlayableRat_a.3d', 'wb') as f:
    f.write(struct.pack('<HH', len(A), A.shape[1] * 4))
    x = raw[..., 0].astype(np.int64) & 0x7ff
    y = raw[..., 1].astype(np.int64) & 0x7ff
    z = raw[..., 2].astype(np.int64) & 0x3ff
    packed = (x | (y << 11) | (z << 22)).astype(np.uint32)
    f.write(packed.astype('<u4').tobytes())

# texture: 512x512 8-bit palette PCX
from PIL import Image
im = Image.open(W+'/model/src/blackrat_color.png').convert('RGB').resize((512, 512), Image.LANCZOS)
im.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(f'{OUT}/Textures/RatSkin.pcx')
im.save(f'{OUT}/rat_preview_texture.png')

json.dump({k: v for k, v in starts.items()}, open(f'{OUT}/sequences.json', 'w'), indent=1)
print(json.dumps(starts))
np.save(f'{OUT}/frames_ue.npy', A); np.save(f'{OUT}/tri.npy', tri); np.save(f'{OUT}/uv.npy', uv_full)
