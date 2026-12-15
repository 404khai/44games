# Locomotion breakdown — Sector 44

The mechanics we are copying for the three RUNNERS (Killshot, Sentinel, Neuromancer) and the four
WARDEN enemies (SCOUT, GUNNER, MARKSMAN, ID OFFICER), each with the number to hit and where the
number comes from. Gaits covered: **walk, jog, run, sprint, crouch walk**.

**Units and conventions**

- Angles are degrees, in bone space, with 0 = the neutral rest pose of the rig.
- Heights in metres on a **1.85 m reference character**. Every distance scales linearly with rig
  height (a 1.78 m rig ×0.962, a 2.10 m rig ×1.135) — the rig heights in the project are the source of
  truth, this is only the measuring stick the centimetres are written against.
- Frames are **30 fps**. "Stride" = two steps (same foot to same foot). "Step" = one foot to the other.
- Rotations are always named by direction ("pelvis yaw toward the forward leg") rather than by sign, so
  the targets survive whatever joint-axis convention the rig uses.
- Every section ends with **What we implement**: the single target number the pass is judged on.

---

## 1. Foot roll: heel strike → flat → heel-off → toe-off

The contact chain is the thing that sells weight, and it is where most game locomotion fails: a foot
that lands flat and leaves flat reads as a sliding prop no matter how good the pelvis is.

Clinical kinesiology fixes five contact events per stance phase, and their timings are stable across
the literature (Clinical Gate, *Kinesiology of Walking*; Musculoskeletal Key, *Fundamentals of Human
Gait*):

| Event | % of gait cycle | What the foot is doing |
|---|---|---|
| Heel contact | **0%** | Calcaneus touches; ankle is **0–5° plantarflexed** |
| Foot flat | **8%** (8–10% in some texts) | Whole plantar surface down; ankle has just swung **5–10° into plantarflexion**, controlled eccentrically by the dorsiflexors |
| Mid-stance | **30%** | Body weight directly over the foot; ankle has moved to **~10° dorsiflexion** as the tibia travels forward over the fixed foot |
| Heel-off | **30–40%** (use 40%) | Heel rises; ankle still **~10° dorsiflexed**, Achilles loaded |
| Toe-off | **60%** | Ankle reaches **15–20° plantarflexion**; MTP joints in **~60° hyperextension** (the toe bends, the foot does not rotate as one plank) |

The roll is therefore **three rockers**: heel rocker (0–8%), ankle rocker (8–40%), forefoot rocker
(40–60%). The pelvis does not change height to make the roll read — the roll happens under it.

In a **run** the heel strike disappears. Runners land closer to the ball of the foot, the flat phase
is very short or absent, and the toe-off plantarflexion is larger (running references in
`images/run-cycle/` show the plantarflexed trailing foot clearly). Treat run contact as
"ball → flat → toe" and drop the heel-beat entirely.

**What we implement:** heel contact with the sole at **−10° (toe up)**; flat by **+2 frames** in a
walk (8% of a 32-frame stride), **+1 frame** in a jog/run; heel-off at **40%** of the cycle with the
ankle at **+9° dorsiflexion**; toe-off at **60%** with **+18° plantarflexion** and **55° MTP
extension** on the trailing foot. In a sprint there is no flat phase at all — the foot is on the
ground for **4 frames** and rolls ball-to-toe.

---

## 2. The four poses and the pelvis path

Richard Williams' four poses per step (*The Animator's Survival Kit*) are the blocking order, and the
order matters — contacts first, then passings, then the extremes:

1. **Contact** — widest stride, both feet on the ground in a walk, arms at maximum swing. Middle height.
2. **Down** — the weight is absorbed, the front knee bends, the pelvis is at its **lowest**. This is an
   extreme, not a breakdown.
3. **Passing** — the free leg passes the stance leg, the stance leg is straight under the body, the
   arms are near the sides.
4. **Up** — the stance leg pushes and rises onto the toes, the pelvis is at its **highest**, just before
   the swing leg reaches for the next contact.

The standard 24-frame cycle spacing is contact 1, down 4, passing 7, up 10, contact 13 — i.e. **even
quarters of the 12-frame half cycle**. The rule that matters: *down exists because up exists*. A step
that never dips has no weight.

**Pelvis path.** Two vertical oscillations per stride (one per step) and one lateral oscillation per
stride. Magnitudes we target:

- Vertical travel: **4–5 cm** in a walk, **7–9 cm** in a jog/run, **5–6 cm** in a sprint (wider stride,
  stiffer leg, shorter contact).
- Lateral travel: **4–5 cm** peak over each stance leg (Orthobullets: the COG displaces 5 cm
  horizontally during an adult male step).
- The path is a **figure-of-eight seen from above**: forward-and-over the stance leg, then back and
  across.

The single most common error is to give the pelvis a pure sine vertical with the same phase in every
gait. Section 6 is about why that is wrong for a run.

**What we implement:** at 30 fps, a **32-frame walk stride** with contact f1, down f5, passing f9,
up f13, contact f17; pelvis Y travel **4.5 cm**, lateral **4.5 cm**, lowest at the down pose
(**f5/f21**), highest at the up pose (**f13/f29**).

---

## 3. Pelvis rotation, pelvic list, and the lateral shift

The pelvis is not a block that slides: it rotates in all three planes, and the numbers are well
established.

- **Transverse rotation (yaw): 7–11°** with the forward swinging leg (Inman et al. 1981; Stokes et al.
  1989, as summarised by Burgess). The pelvis rotates *forward on the swing side* and *backward on the
  stance side*; excursion grows with walking speed. Modern lab data agrees on the size of it: mean
  total transverse excursion **9.5° ± 2.9** at preferred walking speed (4.0–16.8° range) in Lewis et
  al. 2017.
- **Frontal list (roll): 9–11°** with the forward swinging leg (Stokes et al. 1989). The pelvis *drops
  on the swing side*; the lab range is 6–11° total excursion (Lewis et al. 2017), and the drop lowers
  the centre of mass at mid-stance (Orthobullets: pelvis drops 4° on the swing side during normal
  gait).
- **Lateral weight shift:** the body moves to be vertically over the stance leg each stride. This is
  the sixth and last of Saunders' six determinants (after pelvic rotation, pelvic list, knee flexion and
  the foot/ankle mechanisms), and it is the one that makes a walk look *committed*: at
  mid-stance the character's mass is under the planted foot, not between the feet.
- Why it exists: pelvic rotation **lengthens the effective leg** for the stride (more stride length
  per degree of hip flexion) and pelvic list **enhances the hip abductor mechanism**. Copying the
  rotation is copying free stride length.

Phase: the pelvis is in *backward* rotation at contact on the new stance side and keeps rotating
forward until just after the *contralateral* heel strike (~50% of the cycle) — so the extreme is a few
frames after each contact, and the rotation passes through neutral around mid-stance and mid-swing
(Lewis et al. 2017). The list drops fastest in the first 20% of the cycle after contact.

**What we implement:** pelvis **yaw ±9°, peaking 2 frames after each contact** (f3 and f19 of the
32-frame walk); pelvis **roll 9° down on the swing side**, minimum at passing; pelvis **X translate
±0.045 m**, peak under the stance leg at **mid-stance (f9/f25)**. Never rotate the pelvis and leave
the chest neutral — see §4.

---

## 4. Shoulder-girdle counter-rotation, and why the head does not move

The upper body does the opposite thing on purpose.

- **Shoulder girdle yaw: 7–11°, opposite in direction to the pelvis** (Gregersen & Lucas 1967; Stokes
  et al. 1989, via Burgess). "While the pelvis rotates in one direction 7–11 degrees the shoulder
  girdle rotates in the opposite direction 7–11 degrees."
- The rotation is **thoracic, not lumbar**: lumbar segments rotate only about **0.03°** each, while the
  pelvis and lumbar spine rotate ~8° in space — the mid-thoracic spine absorbs the whole counter
  rotation. If you distribute the twist evenly up the spine, the ribcage will not read as a rigid box
  and the silhouette loses its block.
- **Why the head stays fixed:** without counter rotation the head and shoulders would swing side to
  side with each step, and at higher walking speeds the person could not walk a straight line (Inman
  et al. 1981; Evans 1992). The counter rotation *is* the head-stabilisation mechanism — it keeps the
  visual and vestibular sensors quiet so they can look at the world. Losing trunk rotation costs about
  **10% more energy** (Ralston 1965).

Practical consequence for us: **the head is the anchor of the whole character**. If the head yaws with
the chest, everything above the hips reads as jelly. Lock the head in world space and let the pelvis,
then the chest, rotate under it.

**What we implement:** chest yaw **−9° against the pelvis yaw**, reaching its extreme **1 frame after**
the pelvis extreme; **60% of the counter-rotation on the two upper spine bones, 40% on the two lower**;
**head world yaw ≤ 2°** across the whole cycle, head pitch held level with the horizon (cancelling the
pelvis bob with neck counter-bob, amplitude ≈ pelvis bob ÷ 2).

---

## 5. Arms, elbow flex, and the weapon-aware carry

### 5.1 Counter-phase swing

Arms swing **opposite the legs**: right arm forward with left leg. Extremes are at the **contact**
poses, and the hands pass the hips at the **passing** pose. Arm swing is not decoration — it cancels
the angular momentum the legs generate. Holding the arms still costs **12% more metabolic energy** in
walking (Collins, Adamczyk & Kuo 2009), and in running the active-swing condition has the lowest cost
of transport (5.52 vs 5.82 J/kg·m for fixed arms, Koo, Ogihara & Koo 2025). Passively restricting the
arms raises VO₂ by **8–34%** and heart rate by 8–17% (Yizhar, Boulos, Inbar & Carmeli 2009, *The effect of restricted arm swing on energy expenditure in
healthy men*).

### 5.2 Elbow flex scales with speed

The arm gets shorter and more braced as speed rises, because the swing moment has to be controlled:

| Gait | Elbow flex (approx.) | Hand height at max forward swing |
|---|---|---|
| Walk | 20–35° | hip / lower rib |
| Jog | 70–85° | lower chest |
| Run | 85–95° | chest, hands to mid-line |
| Sprint | 90–110° | cheek height, hands cross the mid-line |

### 5.3 How a two-handed rifle hold kills arm swing

Both hands are committed to the weapon: rear hand at the wrist of the stock / pistol grip, front hand
on the handguard, elbows tucked inboard so the forearms brace against the ribcage (see
`images/cod-carry/rifle-two-handed-carry.jpg`). That geometry makes independent arm swing impossible —
the arms are one rigid linkage to the chest, and any swing has to come out of the **chest**, not the
shoulders.

So the momentum has to reappear somewhere else, and in a good carry it appears in three places:

1. **Shoulder-girdle yaw shrinks** from the 7–11° free-walk value to roughly **3–5°**, and it is now
   shared with the weapon, not the arms.
2. **A weapon bob ("pump")** — the muzzle and stock describe a small vertical-and-lateral figure that
   is driven by the pelvis, not by the hands.
3. **A weapon yaw lag** — the gun trails the chest.

### 5.4 The weapon pump is phase-lagged behind the steps

This is the single most useful craft note we have from Call of Duty. Infinity Ward animation director
**Mark Grigsby**, on Modern Warfare's "Active Idle":

> "Back in the day, we saw a lot of idle [animations] that moved more like you were on the deck of a
> ship, swaying back and forth. You don't usually stand still in Modern Warfare, but when you do, we
> wanted to make sure it looked natural; real quick movements using your muscles. We call this the
> 'Active Idle'. When you go up the stairs, we added a bit of movement on the weapon to make it look
> like it's not bolted to the camera. When you look around, we wanted to do a little bit of leading
> with the head, and then the gun travels behind."

Two rules to lift directly from that: **idle is active, not swaying**, and **the head leads, the gun
trails**. The same lag applies to locomotion: the weapon must peak *after* the body it is attached
to, never in sync with it. Grigsby also notes the mass read — an LMG is "a little stiffer, not as
flimsy" than an assault rifle — which maps straight onto the GUNNER vs the other WARDENs.

### 5.5 Apex Legends' movement feel

Apex Legends is the calibration set for *feel* because its numbers are public and its player base
polices them (Apex Legends Wiki, "Movement"):

- **Base walk 5.07 m/s** (199.53 hu/s), **sprint 7.59 m/s** (299 hu/s), **crouch walk 2.34 m/s**
  (92 hu/s).
- **Holding a weapon costs 13% speed** — 199.53 → 173.5 hu/s walking, 299 → 260 hu/s sprinting, 92 → 80
  hu/s crouch-walking. The weapon has a movement price, which is why a weapon-aware carry reads as
  "slower and heavier" even at the same base speed.
- **Acceleration is identical across walk / crouch-walk / sprint; only the top speed changes** (Apex
  Movement Wiki). Momentum is not reset between states, which is why the movement feels continuous
  rather than stepped — that is a design rule we copy into our blend trees: do not restart the cycle
  on gait change, keep the phase.

**What we implement:**

- Free-walk arm swing: **shoulder pitch ±22°, elbow 30°** (walk), **±38° / 80°** (jog),
  **±45° / 90°** (run), **±55° / 100°** (sprint).
- Rifle carry: **shoulder pitch reduced to ±6°** (the residual is weapon recoil-kick, not swing);
  **chest yaw 4°**; **weapon vertical bob 2 cm** on the stock, **muzzle 3 cm**; **weapon bob peaks 2
  frames after** the pelvis bob peak and **1 frame after** the chest yaw extreme.
- Every WARDEN and both rifle runners hold the "weapon-out" movement modifier: **sprint speed ×0.87**
  while the rifle is at the shoulder.

---

## 6. Duty factor, contact time, and the walk/run bob phase flip

**Duty factor (DF)** is the fraction of the stride each foot is on the ground. It is the number that
separates the gaits mechanically, and it decides how many frames of ground contact you have to draw.

| Gait | Duty factor | Source |
|---|---|---|
| Very slow walk | ~0.70 | Alexander, *Bipedal animals, and their differences from humans* |
| Fast walk | ~0.55–0.62 | Alexander (0.55); Lee, Comanescu & Butcher 2013, collision-based analysis at 1.2 m/s = 0.62 |
| Jog | ~0.45 | Collision-based analysis at 1.9 m/s = 0.45 |
| Run | ~0.35 | Univ. of Washington biomechanics lecture: "human walking 0.5–0.6, running 0.35" |
| Sprint | **0.25–0.29** | Alexander estimates DF ≈ 0.25 at 6 m/s; EPL soccer sprinting measured 0.289 (low-DF) to 0.320 (high-DF) |

Walk is defined by **DF > 0.5** (there is double support); run by **DF < 0.5** (there is flight).
That boundary is the whole difference in silhouette: a walk always has two feet down for a beat, and a
run always has neither.

**Elite sprint ground contact is 80–110 ms** — measured **96 ± 7 ms** (range 85–110 ms) across elite
sprinters at maximum velocity (Mattes, Wolff & Alizadeh 2021, *Kinematic Stride Characteristics of
Maximal Sprint Running of Elite Sprinters*). At 30 fps that is **3 frames**. A sprint contact that lasts 6 frames at
30 fps is a jog wearing a sprint pose.

### The phase flip

This is the detail that separates a real run from a fast walk, and it is a sign error in most rigs:

- **Walk:** the pelvis is **highest at mid-stance** and lowest during double support. The stance leg is
  relatively straight and the body vaults over it — an inverted pendulum. (Alexander 1991: gaits with
  DF > 0.5 have "the hip highest as it passes over the supporting foot".)
- **Run:** the pelvis is **lowest at mid-stance** and highest during flight. The stance leg deflects
  under the load — a spring-mass. (Novacheck 1998: "propelling oneself from a low point during the
  middle portion of stance to a peak during double float"; Alexander 1991: runs have DF < 0.5 "and the
  hip lowest as it passes over the foot".)

If you take the walk curve and speed it up, you get the bob **180° out of phase** — the character rises
when it should compress. Two more consequences of speed from the same sources: as speed rises the
pelvis and trunk **tilt further forward** and the centre of mass **lowers** (Novacheck 1998).

**What we implement:** (30 fps, 1.85 m character, cadence and stride derived from speed)

| Gait | Speed | Cadence | Stride frames | Step frames | DF | Contact frames | Flight frames |
|---|---|---|---|---|---|---|---|
| Walk | 1.5 m/s | 1.9 steps/s | 32 | 16 | 0.60 | 19 | 0 (double support 2×3) |
| Jog | 2.4 m/s | 2.7 steps/s | 22 | 11 | 0.45 | 10 | 2×1 |
| Run | 5.07 m/s | 2.9 steps/s | 21 | 10 | 0.35 | 7 | 2×3 |
| Sprint | 7.59 m/s | 4.4 steps/s | 14 | 7 | 0.29 | **4** | 2×3 |
| Crouch walk | 2.34 m/s | 2.2 steps/s | 27 | 13 | 0.65 | 18 | 0 |

Contact frames are **duty factor × stride frames** (per foot, per stride); flight is what is left over.
Pelvis bob: **highest at mid-stance in walk / jog (f9, f25 of 32; f5, f16 of 22)**, **lowest at
mid-stance in run / sprint (f10 of 21; f7 of 14)**. Same curve, flipped phase. Trunk pitch forward
from vertical: walk **3°**, jog **6°**, run **9°**, sprint **14°**.

---

## 7. Crouch posture

A crouch is **not** a scaled idle with the hips pushed down. A real crouch changes the leg geometry,
the base of support, the foot roll and the load path, and it changes what the arms are for.

- **Pelvis drops a real distance.** Derive it rather than eyeballing it: with Winter's anthropometric
  fractions (thigh **0.245 H**, shank **0.246 H**), a 1.85 m character has a 0.453 m thigh and a 0.455
  m shank, and the standing hip sits ≈ 0.908 m above the ankle. If the ankle stays under the hip (a
  planted crouch, not a lean), the thigh tilts forward by the same angle the shank tilts back, so
  **knee flexion is twice the thigh angle** and hip height is simply (0.453 + 0.455)·cos θ. A **90° knee**
  therefore means thigh **45°** forward of vertical and shank **45°** back: hip height = 0.908 × 0.707 =
  **0.642 m** — a **0.27 m drop**, **14.4% of body height**. That is how far down a trained shooter's
  hips actually go, and it is far more than "squash the root by 10 cm". (Sanity check: a 45° knee,
  i.e. 22.5° thigh, only drops 0.068 m — which is why shallow crouches read as a lean, not a crouch.)
- **Knee flexion 85–100° on the stance leg** (not the 15° of normal walking stance). Terminology check:
  in the clinical literature "crouch gait" means *excessive knee flexion in stance* — mild is 10–20°,
  moderate 25–45°, severe >45° mid-stance flexion (PMC, *Crouch Gait in Cerebral Palsy*). A tactical
  crouch sits at the far end of that scale **by choice**, which is exactly why it must not be treated
  as a variation of the idle.
- **Ankle dorsiflexion 20–25°**, heel stays **down** for stability; a crouch that rises onto the balls
  of the feet is a creep, not a crouch.
- **Trunk leans forward 15–25°** and the head counter-rotates to stay level — the eyes and the muzzle
  stay on the horizon while the pelvis goes down.
- **Base of support widens:** feet ~1.2–1.3× hip width, toes slightly out, and the step shortens to
  about **55% of the walk step** with a **higher duty factor (≈0.65)** — a crouch walk never has flight.
- **Arms come in:** elbows closer to the body, weapon closer to the centre line, shoulder swing reduced
  (see §5.3 — the same carry constraint applies, but now there is even less room for it).
- **Foot placement changes:** flatter, more mid-foot, less heel beat, because the step is short and the
  ankle is already dorsiflexed.

**What we implement:** pelvis **−0.27 m** at 1.85 m (scale by height), stance knee **90°**, ankle
**+22° dorsiflexion**, **trunk pitch 18°**, head pitch corrected to **0°**, foot spacing **1.25× hip
width**, step length **0.43 m** (55% of the 0.78 m walk step), **27-frame cycle**, **no flight phase**,
weapon bob amplitude **reduced to 1.2 cm** and lagged **2 frames**.

---

## Appendix — 30 fps keyframe tables per gait

### Walk — 32-frame stride (16 per step)

| Frame | Pose | Notes |
|---|---|---|
| 1 | Contact R | widest stride, sole −10°, pelvis mid |
| 3 | (roll) | foot flat, 2 frames after contact |
| 5 | Down | pelvis lowest, front knee 15–20° flex |
| 9 | Passing | stance leg straight under body, pelvis highest |
| 13 | Up | stance heel-off, ankle +9° dorsiflexed |
| 17 | Contact L | mirror of f1 |
| 19–31 | | mirror of f3–f15 |

### Jog — 22-frame stride

Contact f1 · down f3 · passing f5 · up f8 · contact f12 · mirror to f22. Contact 10 frames per foot,
so the feet overlap by 9 frames and there is only ~1 frame of flight per step — a jog is *nearly* a
walk in duty-factor terms, which is exactly why it must lose the walk's double-support silhouette
without gaining the run's flight. Landing on the ball, heel barely touches.

### Run — 21-frame stride

Contact f1 · down f3 · passing f5 · up f8 · flight f10 · contact f11 · mirror. Contact 7 frames,
pelvis **lowest at f6** (mid-stance), highest at f10 (flight). Trunk 9° forward.

### Sprint — 14-frame stride

Contact f1 · compress f2 · drive f3 · toe-off f4 · flight f5–f7 · contact f8 · mirror. **2 frames of
compression, 2 of drive, 3 of flight.** Trunk 14°, arms 100° at the elbow, hands to cheek height,
figure-of-eight hand path crossing the centre line.

### Crouch walk — 27-frame stride

Contact f1 · down f4 · passing f7 · up f11 · contact f14 · mirror. Pelvis **−0.27 m** throughout,
stance knee 90°, **no flight**, foot flat lands (heel beat removed), trunk 18° forward with the head
level.
