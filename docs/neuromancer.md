# Neuromancer: character and kit

Source art and runtime assets for the third playable runner. Everything here is
built from `references/neuromancer.jpeg`, `references/neuromancer-cyberdeck.jpeg`,
`references/neuromancer-tablet.jpeg` and `references/neuromancer-dagger.png` (with
`references/neuromancer-hud-reference.png` as the screen-language guide), in the
language of [style-guide.md](style-guide.md).

## Runtime assets

| File | What |
|---|---|
| `game/assets/characters/neuromancer/neuromancer.glb` | the runner, rigged, rigid-bound, T-pose rest |
| `game/assets/props/cyberdeck/cyberdeck.glb` | IBIT23 field deck, open/deploy state, hinged lid + fold-out flaps |
| `game/assets/props/tablet/tablet.glb` | companion slab, hinged fold-out flaps |
| `game/assets/weapons/dagger/dagger.glb` | close-combat dagger |
| `game/assets/characters/neuromancer/tendrils/tendrils.glb` | right-forearm wire launcher: port, shutters and four strands (43 bones) |
| `game/characters/neuromancer.tres` | `CharacterDefinition` so he appears in character select |

## Skeleton

`neuromancer.glb` uses the cast's shared SkeletonProfileHumanoid skeleton (60
joints), so any animation authored for Killshot or Sentinel retargets onto him:
Root, Hips, Spine, Chest, UpperChest, Neck, Head; Shoulder/UpperArm/LowerArm/Hand
and UpperLeg/LowerLeg/Foot/Toes per side; Index/Middle/Ring/Little and Thumb in
three segments per hand.

Beyond the shared set it carries five gameplay sockets (non-deform bones):

| Bone | Parent | Use |
|---|---|---|
| `Deck_Dock` | `LeftLowerArm` | cradle on the outside of the left forearm; the tablet clips here, screen out |
| `Deck_Deploy` | `UpperChest` | projected station in front of the chest; the deck flies to this when deployed |
| `Tablet_Holster` | `Hips` | right hip scabbard for the tablet |
| `LeftHand_Grip` / `RightHand_Grip` | `Hand` | weapon-style `BoneAttachment3D` grips |
| `LeftPauldron` / `RightPauldron` | `UpperArm` | pauldron helpers, shared with the Warden cast |

Hip scabbard for the dagger is modelled on the character (`NM_Sheath`, `Hips` bone).

## Markers

- `cyberdeck.glb`: `Grip` (master attach), `Grip_L` / `Grip_R` (the two ribbed grip
  bars, for the two-handed hold), `Deploy` (seats on `Deck_Dock`).
- `tablet.glb`: `Grip`, `Holster` (seats in `Tablet_Holster`).
- `dagger.glb`: `Grip` (hilt centre), `Tip` (blade point, for trails), `Sheath`.

## Deck states

The lid, both fold-out flaps and the antennae are separate objects on real pivots,
so each state is an exact transform rather than a shape key. See
`art/scripts/neuromancer/prop_states.json`:

| State | `Hinge_Lid` (local X) | `Hinge_FoldQR` / `Hinge_FoldSys` (local Y) |
|---|---|---|
| closed | 0° | 0° |
| open | -108° | -104° |
| deploy (as exported) | -114° | -114° |

Screens are emissive materials (`NM_Deck_Print`, atlas `art/textures/neuromancer/nm_deck.png`
with its `_glow` pass), so they stay lit in any engine state; dim them by swapping to
`NM_Deck_Side` or by lowering emission for an off deck.

## Rebuild

```bash
scripts/setup-cloud-toolchain.sh                      # Blender 5.3, Godot 4.7, Graft
python3 art/scripts/neuromancer/nm_textures.py        # print + screen atlases (nm_atlas.py draws them)
blender -b --factory-startup -P art/scripts/neuromancer/build_neuromancer.py   # all four GLBs + blends
python3 art/scripts/neuromancer/verify_glb.py         # independent contract check
blender -b --factory-startup -P art/scripts/neuromancer/build_nm_tendrils.py   # the tendril rig
bash art/scripts/neuromancer/nm_shots.sh 64           # every proof render + the sheet comparison
```

`nm_atlas.py` is the print atlas: every mark on `references/neuromancer.jpeg` is a named
panel drawn at the aspect of the quad it lands on, so lettering never stretches
(`face`, `crown`, `sys`, `k15`, `uest`, `tplate`, `emblem`, `cross`, `micro_a/b`, `esc`,
`uesc`, `rs_l/r`, `arrows`, `dplate`, `lime_l/r`, `c1`, `c4`, `packchev`, `hazard`,
`n257`, `pside`, `n3/n4/n6`, `aio`, `qr_big`, `qr_plate`, `bootx`, `h1`, `farc`, `lamp`,
`screen`, `port`, `scross`). `nm_iter.py` renders the sheet's stance for diffing against
the reference; `nm_compare.py` builds the side-by-side.

`build_neuromancer.py -- --only char|deck|tablet|dagger` builds one asset.
