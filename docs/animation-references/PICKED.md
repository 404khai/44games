# Picked — six frames to steer the pass

Put these next to the renders, one at a time. Paths are relative to
`docs/animation-references/`.

1. **`frames/walk-contact.png`** — the contact pose with the widest stride and the sole still toe-up:
   this is the silhouette the walk is judged on, and it sets how far the arm swing reaches. If our
   contact matches this, the stride is long enough; if not, the walk is a shuffle.

2. **`frames/walk-down.png`** — the weight-absorption extreme, taken one frame after contact: the front
   knee bends and the pelvis is at its lowest. Compare the *pelvis height*, not the legs — this is the
   frame that tells you whether the walk has weight.

3. **`frames/walk-passing.png`** — the standing leg straight under the body, the free leg passing, arms
   at the sides, the **highest** point of the pelvis. Pair it with `walk-down.png`: the gap between
   these two is the walk's vertical travel (target 4.5 cm) and the place where a rig usually bobs twice.

4. **`frames/run-up.png`** — the push/up pose: trailing leg extended to toe-off, opposite knee driven
   forward, arms in full counter-swing. This is the frame that sets the sprint posture target — trunk
   lean, knee height, and the fact that the trailing foot leaves the ground *plantarflexed*.

5. **`frames/run-passing.png`** — mid-stance in a run, with the swing knee tucked high and the stance
   leg near vertical. The critical difference from the walk is that in a run the pelvis is at its
   **lowest** here, not its highest; put this frame beside `walk-passing.png` and the phase flip is
   visible in one glance.

6. **`frames/run-flight.png`** — the airborne stride: both feet off the ground, legs scissored wide.
   This is the frame that proves the duty factor. A run that never shows this pose at 30 fps is a jog
   with a shorter cycle, and no amount of polish will hide it.

**The remaining three frames** are the fallbacks if any of the six fails to read against a render:
`frames/run-contact.png` (foot-strike, for the run's landing), `frames/walk-down.png` is already in the
list, and `frames/walk-up.png` (heel-off with the ankle dorsiflexed 9°). For the weapon carry go
straight to `images/cod-carry/rifle-two-handed-carry.jpg` — both hands committed, elbows inboard.

## Not picked, and why

The two whole-chart strips (`images/walk-cycle/walk-cycle-mannequin-10frame.png`,
`images/run-cycle/run-cycle-9frame.png`) are for *reading the whole cycle at once* while blocking; they
are deliberately not on the six-frame list because the animator needs pose-by-pose comparisons, not
strips. The gait diagrams in `images/gait/` are evidence for the numbers (duty factor, foot-roll
timing), not posing reference — use them when a number is in dispute, not while animating.
