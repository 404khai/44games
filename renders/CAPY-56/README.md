# VFX proof set (CAPY-56)

Rendered by `game/tools/run_vfx_captures.sh` at 320x180 with a fixed 60 fps clock on a machine with
no GPU (software Vulkan through lavapipe), which is why the frames are small and the clips are short.
Everything here is regenerable: run the script, then `art/scripts/vfx_contact_sheet.py renders/CAPY-56`.

| Path | What it is |
|---|---|
| `dark/<shot>.mp4` | The effect in a dark room: does the flash have a hot core, and does its light actually reach the wall and the weapon? |
| `fog/<shot>.mp4` | The same in the drop-storm preset (fog density 1.00, wetness 1.00): does a tracer bloom, do sparks die sooner, does smoke sit inside the haze? |
| `far/<shot>.mp4` | The same from 3.6x the distance (gameplay range): does the effect still read? |
| `contact-{dark,fog,far}.png` | One frame of every shot per rig, labelled. |
| `contact-impacts-closeup.png` | The eight impact surfaces, 3x cropped, so the debris can be compared. |
| `strips/` | Per-frame strips of the effects where timing is the point (muzzle, tracer, clash, blast, sword). |
| `timing/<effect>/` | The frame-timing battery: `timing.txt` per frame (mean luminance, wall patch, saturated pixels) and the sequence as a clip. |

`timing.txt` is the measurement behind the claims in `reports/CAPY-56.md`, e.g. for the rifle flash:

```
VFX TIMING muzzle_rifle: lit frames 2, strong wall frames 1, peak hot pixels 53, base wall 0.0135
  f000  mean 0.0365  wall 0.0327  LIT  env 0.0208  hot 53
  f001  mean 0.0128  wall 0.0153  LIT  env 0.0088  hot 14
  f002  mean 0.0116  wall 0.0146  env 0.0083  hot 13
```
