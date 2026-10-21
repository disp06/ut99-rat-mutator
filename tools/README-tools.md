# How the rat model was converted

The rat in `CustomRatPkg` was baked from `ref/MODEL/source/blackrat.zip` (blackrat.fbx).
Unreal Engine 1 only plays vertex animation, so every animation frame is stored as a full set
of vertex positions.

1. `fbxdump.c` (built with [ufbx](https://github.com/ufbx/ufbx)) reads the FBX and writes the body
   mesh, the UVs, the skin weights and the bone matrices of every frame of every animation.
   `gcc -O2 -I ufbx -o fbxdump fbxdump.c ufbx/ufbx.c -lm`, then
   `fbxdump blackrat.fbx $RATWORK/dump blackrat_body`
2. `decimate.py` reduces the body from 14,842 to 4,500 triangles. It only collapses edges onto
   existing vertices and never moves UV seams, so skin weights and texture mapping stay exact.
   The fur cards (`blackrat_fur`) are not used.
3. `bake.py` skins every frame with `rig.py` and builds the sequences: RatIdle (procedural sniff
   on the stop pose), RatSit (idle_A2), RatRun (run_A1), RatWalk (walk_A1), RatBite and RatDie
   (procedural, posed from the rig's bones), and RatJump/RatLand/RatHit poses. It writes
   `PlayableRat_d.3d`, `PlayableRat_a.3d` and the 512x512 8-bit `RatSkin.pcx`.
4. `uepreview.py` renders the baked frames for a visual check.

Python needs numpy, Pillow and matplotlib. Set `RATWORK` to the working folder.
