# Rat Rush • Feral Hunt for UT99 469

This branch builds **Rat Rush v3**. The original V2 source and tools remain available below. Enable only one rat mutator per match.

![Original animated rat model](rat_preview.png)

## Play v3

Get the **RatRush-UT99** artifact from a successful Rat Rush build. Extract it into your game directory and enable **Rat Rush - Feral Hunt**. See [RUSH.txt](RUSH.txt) for controls, server setup and balance details.

1. Press Feign Death to transform. Chase wounded enemies by following their scent.
2. Alt-fire to pounce. Contact can land during the leap. Chain two more hits for a Crusher.
3. Spend two charges with `mutate ratsweep` to clear space, or bank five for six seconds of Frenzy. Bind a free key with `set input Q mutate ratsweep`.
4. Finish enemies with your teeth to recover up to 15 health. Returning to human clears your progress for that hunt.

V3 shortens the vertical collision cylinder to better fit the model. Mouse, standard and giant half-heights are 7, 18 and 63 units. The camera, animated model and score-based growth carry over from v2.

## Building v3

Use the [branch workflow](.github/workflows/rat-rush.yml) or stage CustomRatPkg as RatRushArt and copy RatRush into the UT root. Append EditPackages=RatRushArt followed by EditPackages=RatRush to the editor package list in a disposable build INI and run UCC make against that INI. Copy RatRush.int into System. The original build.bat targets v2 only.

The CI-only RushCheck package runs a controlled sequence of strikes against test pawns, checks charge consumption, sweep cooldown, combo reset and Frenzy timing, and stays out of the distribution. Test the camera, contact accuracy, HUD and multiplayer with live players.

---

# Rat Mutator v2 for UT99 (v469)

Feign Death turns you into a 3D rat, seen from behind in third person. Your score decides how big the rat is.

![Rat preview](rat_preview.png)

| Score | Form | DrawScale | Collision (radius x half-height) | Speed |
|---|---|---|---|---|
| 0 or less | Mouse | 0.3 | 6 x 12 | 115% |
| 1 to 15 | Rat | 1.0 | 18 x 36 | 100% |
| 16 to 29 | Growing rat | 1.0 rising to 3.5 | rises with the scale | slows down |
| 30 and up | Behemoth | 3.5, then +0.05 per frag, max 4.0 | 63 x 126 and up | 80% |

## Playing

1. Run `build.bat`. It copies `CustomRatPkg` (the rat model) and `RatMutatorV2` into your UT folder and compiles both with UCC. The output goes to `build.log` and `ucc.log`.
2. Add **Rat Mutator v2** from the Mutators list, or start an offline test on DM-Codex with `run-test.bat`.
3. Press **Feign Death** to become a rat. Press it again to become human. You can also bind a key to this: `set input R mutate rat`.

While you are a rat:
- The camera switches to third person and stays there. It sits low behind the rat, moves further back as you grow, and stops at walls and floors instead of clipping through them.
- **Fire** bites. **Alt-fire** pounces forward and bites. Bigger rats reach further, hit harder and knock targets back more.
- You can't switch or throw weapons. Your real weapon comes back when you turn human.
- The model idles, sits up and sniffs, walks, runs, bites, jumps, flinches when hit and dies as a rat. The stock player animation names (RunSm, Breath1, Dead1 and the rest) all point at rat frames, so the normal player animation code drives the rat without errors.
- Your size follows your score. You shrink back to a mouse if your score drops to 0.
- Mice make no footstep sounds and are harder for bots to notice. A Behemoth stomps loudly and shakes the screens of nearby players. You squeak when hurt and when you bump into walls or players.
- A rat leaves a rat corpse. If the corpse is blown apart, it bursts into blood, not human body parts.
- You can't turn back into a human where there's no room to stand up.

Console helpers:
- `mutate ratinfo` shows your current scale, hitbox and speed.
- `mutate ratscore 30` sets your score (offline or admin only), so you can try Behemoth size without fragging.

For a server, add `ServerPackages=CustomRatPkg` and `ServerPackages=RatMutatorV2` to the server ini.

## Settings

Edit `System\RatMutatorV2.ini` (section `[RatMutatorV2.RatMutatorV2]`). The bracket values, speeds, camera distance (`CamDistance`, `CamMinDistance`, `CamPivotHeight`) and bite numbers can all be changed there.

## Where this differs from brief v2, and why

- **`RatMorphState` lives in a helper actor.** A mutator can't add a state to the player class, so the state belongs to `RatMorphV2`, one per rat. It swaps `Mesh` to `LodMesh'CustomRatPkg.PlayableRat'`, sets `bBehindView`, and drives `RatIdle`, `RatRun` and `RatBite` as the brief describes.
- **Camera distance.** With plain `bBehindView = true`, the engine always pulls the camera back a fixed 150 units, which is too far for a mouse and too close for a Behemoth. The player's view target is a small camera actor (`RatCamV2`) placed so the engine's pull-back ends at a distance that matches the rat's size. Like the stock behind view, this shows no crosshair.
- **Hitbox height.** The collision values are exactly the brief's. Note that a standard rat model is about 22 units tall, while its collision cylinder is 72 tall (half-height 36), so shots well above the rat's back still hit it. If you want the hitbox to hug the model, try `StandardHeight=14`, `MouseHeight=5` and `BehemothHeight=49`. The living rat's feet stay on the floor either way, but with these values its corpse sinks partly into the floor.
- **Size formula.** The brief has both brackets and a `1.0 + Score * 0.1` formula, and they disagree. The brackets are used: mouse at 0 or below, rat from 1 to 15, steady growth to Behemoth at 30, then a little more per frag up to the 4.0 cap from the formula.
- **Animations not in the model.** The FBX has idle, walk and run animations only. RatBite (a lunge and jaw snap) and RatDie (a roll onto its side) were made by posing the model's own skeleton. RatIdle is a four-legged sniffing loop. The model's own sitting idle became RatSit, which plays while waiting and for taunts.
- **Model detail.** UT99 can't use the FBX directly. The body was baked into a UT vertex-animated mesh: 4,500 triangles, 149 frames and a 512x512 skin. The separate fur-card mesh was left out. `tools/` contains the converter and `tools/README-tools.md` explains it.
- **Skin slot.** The rat's texture is in mesh slot 6, so a player's team skins (slots 0 to 3) never cover it.

## Files

- `CustomRatPkg/` contains the rat model package: `Classes/RatAssets.uc` (import script), `Models/` and `Textures/`.
- `RatMutatorV2/Classes/` contains RatMutatorV2 (rules and Feign Death interception), RatMorphV2 (the rat state), RatCamV2 (camera), RatBiteV2 (weapon), RatCarcassV2 (corpse) and RatMessageV2 (on-screen messages).
- `RatMutatorV2.int` registers the mutator in the menus.
- `build.bat`, `RatMakeV2.ini` and `run-test.bat` build and test the mod. `RatMakeV2.ini` is a minimal ini used only for compiling; your `UnrealTournament.ini` is not touched.
- `tools/` contains the FBX-to-UT conversion scripts.
