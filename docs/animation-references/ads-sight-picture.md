# ADS sight picture — what the eye sees down the sights

Everything needed to build a correct first-person aim-down-sights frame: where the eye sits, what
"sights aligned" means geometrically, how much a wrong eye position costs at game ranges, how the
frame is composed, and what the transition from hip fire looks like in milliseconds and frames.

Companion to `weapon-hold.md` (which holds the body) and to `locomotion-breakdown.md` (which holds the
gait). Sources are cited as `W1`…`W29` and listed in `sources.md`; images are in
`images/weapon-hold/`.

**Units and conventions**

- Screen coordinates are **normalised**: `(0,0)` top-left, `(1,1)` bottom-right, on a **16:9** frame.
  Pixel examples assume **1920 × 1080**; multiply by the frame's width and height for other sizes.
- Angles in degrees unless marked mrad (milliradians). **1 mrad ≈ 1 m at 1000 m**; at 100 m, 1 mrad =
  **10 cm**; at 25 m, 1 mrad = **2.5 cm**. 1 MOA ≈ 0.291 mrad ≈ 2.9 cm at 100 m.
- Ranges at **25 m and 100 m**, because those are the two distances a shooter can actually check a
  zero at and the two the parent brief asks for.
- `[call]` marks a number that is this corpus's own direction, with the reasoning shown. Everything
  else is measured or derived, and says from where.
- Every section ends with **Target:** the value a rendered frame is checked against.

---

## 1. Eye relief: how far behind the sight the eye actually sits

Four sight types, four different answers, and they matter differently.

| Sight | Eye relief | Source |
|---|---|---|
| Iron sights, AR-pattern rifle | **30–50 mm** behind the rear aperture | `[call]`, from the nose-to-charging-handle convention below |
| Red dot / holographic | **40–100 mm**; maker spec "unlimited" | W24 (Aimpoint: "Unlimited eye relief", 18 mm clear aperture) |
| Magnified prism (ACOG TA31/RCO) | **38.1 mm (1.5 in)** | W23 (Trijicon spec) |
| Pistol irons at full extension | **550–650 mm** (eye to rear sight) | `[call]`, from arm length ≈ 0.30 × height on a 1.85 m character |

### Iron sights and "nose to charging handle"

The historical Army training method put the eye **as close behind the rear sight as the shooter's
face allows**: the older FM 3-22.9 (§4-41) instructed the soldier "to begin by trying to touch the
charging handle with his nose when assuming a firing position" and to be "mindful of how the nose
touches the charging handle" so the head position repeats (W27). On an AR-pattern rifle the charging
handle sits **≈ 30–40 mm behind the rear sight aperture**, which is where the 30–50 mm figure comes
from. The current TC 3-22.9 dropped that instruction and asks only for a repeatable stock weld with
the head "as upright as possible" (W1, §6-3) — but the geometry of a fixed-head-position iron-sight
mount is unchanged, and it is why a 1960s-vintage ACOG eye relief of 38 mm works with it (W27).

The practical animation consequence: **iron-sight ADS has the smallest eye relief of any sight type**,
so the optic's rear body is closest to the eye and therefore largest on screen (§5).

### The eye-relief figure doctrine gets wrong

TC 3-22.9 states the RCO's eye relief as "**70-mm (millimeter) or 1.5 inches**" (W1, §3-38). Those two
figures disagree by 32 mm — 70 mm is 2.76 in, and 1.5 in is 38 mm. Trijicon's own spec for the
TA31/RCO is **1.5 in / 38.1 mm** (W23), so the manual's second figure is the right one and the 70 mm
is a typo or an eyepiece dimension. Our rig should use **38 mm**, and the >38 mm consequence is the
manual's own, which is correct: "if the eye relief is not correct, the image size will be reduced"
(W1) — i.e. the sight picture shrinks and the tube's shadow creeps in.

### Red dots are genuinely different

Aimpoint specifies "unlimited eye relief" and an **18 mm clear aperture** for the Micro T-2 (W24). The
dot does not grow or shrink with eye distance, which is why the same optic can be mounted forward on a
scout rail and shot at arm's length. What *does* change is the window's apparent size and the parallax
budget (§4).

**Target:** eye **38 mm** behind the rear lens of a magnified optic, **30–50 mm** behind a rear
aperture, **40–100 mm** behind a red-dot window, **550–650 mm** behind a pistol's rear sight at full
extension. For the view model this is the distance from the camera's near plane to the sight's rear
surface — the number that decides how big the optic is on screen.

---

## 2. Sight radius: how much a mistake at the sight costs at the target

Sight radius is the distance between the front and rear sights. It is *the* sensitivity constant of an
iron-sight system: a longer radius "produces smaller angular errors when aiming" (W3) because the same
physical slop at the sight subtends a smaller angle.

| Weapon | Sight radius | Source |
|---|---|---|
| M16A2 / M16A4 | **502 mm (19.75 in)** | W6 |
| M4 / M4A1 carbine | **≈ 368 mm (14.5 in)** | W20 — owner measurements 374 mm and an Appleseed figure of "about 14 inches"; cross-check: 502 mm − 139.7 mm (the 5.5 in barrel difference) = 362 mm. Use **365 ± 5 mm** |
| Glock 17 | **165 mm (6.50 in)** — maker calls it "line of sight" | W21 |
| Beretta M9 | **155 mm (6.1 in)** | W22 |

### The arithmetic of a misaligned front post

If the shooter centres the front post in the rear aperture with a physical error of `d`, the angular
error is

> **θ = d / R** (radians)

| Sight radius | d = 0.25 mm | d = 0.5 mm | d = 1.0 mm |
|---|---|---|---|
| M16A4, R = 502 mm | 0.50 mrad → **5.0 cm @100 m** | 1.00 mrad → **10 cm @100 m** | 1.99 mrad → **20 cm @100 m** |
| M4, R = 368 mm | 0.68 mrad → **6.8 cm @100 m** | 1.36 mrad → **13.6 cm @100 m** | 2.72 mrad → **27 cm @100 m** |
| Glock 17, R = 165 mm | 1.52 mrad → **3.8 cm @25 m** | 3.03 mrad → **7.6 cm @25 m** | 6.06 mrad → **15 cm @25 m** |

Read that table as a scale. For the same 0.5 mm of error the pistol misses by 7.6 cm at 25 m, and the
carbine does not reach that error until **56 m** — a 2.2× shorter radius buys a 2.2× larger error at
equal range. It is also why the carbine's short radius relative to the rifle matters in-game: the same
slop is **36% worse on an M4 than on an M16A4** (13.6 cm vs 10.0 cm at 100 m).

Army doctrine puts the same point in one sentence, without the arithmetic: *"Small changes matter –
1/1000 of an inch deviation at the weapon can result in up to an 18 inch deviation at 300 meters"*
(W1, §7-4 note). Their figure is a warning rather than a computation — 0.025 mm over a 368 mm radius
is 0.07 mrad, which is 2 cm at 300 m, not 45 cm — so treat the quoted line as doctrine's way of
saying "this is a knife-edge system" and use the table above for the actual numbers.

**Target:** the front post's top edge **centred in the rear aperture to within ±0.25 mm** in the rig's
sight geometry (0.5 mrad on a 500 mm radius). On screen that is the difference between "the post
touches the left inside wall of the aperture" and "equal light".

---

## 3. What "sights aligned" means, geometrically

The definition is one line, and both manuals word it the same way: sight alignment is *"the
relationship between the aiming device and the firer's eye"*; for iron sights, *"the relationship
between the front sight post, rear sight aperture, and the firer's eye. The firer aligns the tip of the
front sight post in the center of the rear aperture and his or her eye"* (W1, §7-4). Wikipedia's
version names the result: when "the shooter's line of sight, the iron sights, and target are all
aligned", the sight axis and the point of aim are created (W3).

So **"sights aligned" is a single straight line through four points**:

1. the centre of the pupil,
2. the centre of the rear aperture (or the notch's centre, at the notch floor),
3. the **top edge** of the front post,
4. the target.

Three checks an animator can make on a rendered frame, in order of how often they fail:

- **Equal light.** The front post sits with the same amount of visible aperture either side of it. This
  is the horizontal half of the line and it is the one that goes wrong when the weapon is modelled with
  the sights off-centre or the camera rolls.
- **Level tops.** The post's top edge is level with the top of the rear aperture/notch — the vertical
  half. `images/weapon-hold/pistol-sight-alignment.jpg` is doctrine's own photograph of both the
  correct picture (top panel) and a misaligned one (bottom panel).
- **Focus.** "The human eye can only focus clearly on one object at a time… the focus of the firer's
  eye needs to be on the front sight post or reticle" (W1, §7-5); the pistol manual adds "the front
  sight will be the Soldier's primary focus and it should be seen in clear detail. The target and rear
  notched sight will be out of focus" (W2, Figure 7-3 note). A game camera is pin-sharp everywhere;
  if any depth of field is applied in ADS, the **sight stays sharpest and the world softens**, never
  the reverse.

Two sight types relax different parts of this:

- **Aperture (peep) rear sights** constrain the eye by occlusion — the pupil can only see through the
  hole, so the eye self-centres on the aperture and the picture is repeatable. What remains is the
  front post's centring (§2).
- **A red dot / holographic sight** removes points 2 and 3 from the line: the reticle is collimated, so
  "the visible dot remains parallel to the bore of your weapon no matter what angle your eye is in
  relation to the sight" (W24). "Aligned" then means only *the reticle is on the target*, plus the
  softer constraint that the dot stays inside the window, because near the window's edge the parallax
  budget gets spent (§4).

**Target:** in ADS the camera's forward axis **is** the sight axis. On screen this means the post's top
edge or the dot's centre sits at **exactly (0.500, 0.500)** — zero tolerance, because that pixel is
where the bullet is drawn from — with the aperture's visible disc centred on the same point.

---

## 4. Parallax: what a wrong eye position costs at 25 m and 100 m

Four separate error sources, four different magnitudes. Do not mix them up; they are what the
implementer needs to know to decide how much care the rig's head placement deserves.

### (a) Eye offset behind a notch sight — the dominant error, and it is huge

If the eye is displaced laterally by `x` at a distance `e` behind the rear sight, the line from the eye
through the notch is rotated by

> **θ = x / e**

| Case | e | x = 1 mm | x = 2 mm |
|---|---|---|---|
| Pistol at full extension | 550 mm | 1.82 mrad → **4.5 cm @25 m**, **18 cm @100 m** | 3.64 mrad → **9.1 cm @25 m**, **36 cm @100 m** |
| Rifle notch sight at NTCH | 40 mm | 25 mrad → **2.5 m @100 m** | 50 mrad → 5 m @100 m |

Two conclusions follow, and both are things the animation must encode:

1. **At pistol-eye-relief distances the eye position is worth a few centimetres, not metres** — 2 mm
   of head movement is 9 cm at 25 m, which is the difference between a hit and a miss on a head.
2. **At rifle-eye-relief distances a notch sight is unusable unless the eye is locked**, which is
   exactly why (i) the cheek weld is the sight-alignment mechanism in a rifle pose, and (ii) rifle
   iron sights are apertures, not notches. This is the physical reason behind `weapon-hold.md` §2's
   "head does not move between shots".

### (b) Front-post centring error

Covered in §2: θ = d/R, and it is the term that dominates once the eye is constrained.

### (c) The rear aperture's occlusion bound

The aperture is a small hole a few millimetres across, a few tens of millimetres from the eye. The eye
**physically cannot see through it from far off axis**, so `x` in case (a) is bounded to a fraction of
a millimetre — the sight constrains the head instead of the head constraining the sight. Modelling
consequence: for a rifle iron-sight ADS frame the post-in-aperture picture is stable across reasonable
head positions, and it is the *post's* placement that must be modelled accurately (compare
`pistol-sight-alignment.jpg`, where the same optic is shown aligned and misaligned).

### (d) Red dot and holographic parallax — the published budget

- **Aimpoint**: red dots are "operationally parallax free – no centering required" (W24).
- **EOTech** is more candid, and its own figures are the best available published budget: *"if the user
  is looking through the sight at the outer edge of the sight window – an off-axis view – the parallax
  error might be up to **4 ± 3 MOA** (or a total of **14 MOA** across the viewing window)… 7 MOA equates
  to 1.75 inches at 25 yards or 7 inches at 100 yards"* (W25), plus up to another 4 MOA at temperature
  extremes.

Put on the game's ranges:

| Off-axis position | Error | @25 m | @100 m |
|---|---|---|---|
| Reticle centred (zeroing position) | ~0 | 0 | 0 |
| Mid-window | ~4 MOA | **2.9 cm** | **11.6 cm** |
| Window edge | 7 MOA | **5.1 cm** | **20.3 cm** |
| Worst case, both axes + heat | 14–18 MOA | 10–13 cm | 41–52 cm |

That is the arithmetic the brief asks for, and its takeaway for us is counter-intuitive but important:
**for a 1× optic the reticle must be centred in the window for the simulation to be honest**, but at
100 m the *whole* budget is only ~20 cm, so a CoD-style "dot floats at screen centre, window drifts
around it" is inside the real error budget as long as the dot is not modelled at the window's rim.

### (e) The in-game case: zero parallax by construction

A first-person camera looks through the same point the reticle is drawn at, so a game ADS view has
**no parallax at all** — the aim point is the camera axis by definition. The whole job of §1–§4 in a
game is therefore *geometric fidelity*: get the eye relief, the sight radii and the alignment right,
and the player's parallax problems disappear. What is left is the thing the eye reads as wrong: an eye
that is visibly not behind the sights (a sight line that misses the eye by 10 mm looks like nothing;
one that misses by 40 mm looks like a rifle held at the hip with a magnified image painted on).

### (f) Sight height over bore, at short range

Geometric, ignoring bullet drop: with a 66 mm HOB (W7) and a zero at 25 m, the round is
`66 × (1 − range/25)` mm **below** the point of aim inside the zero distance:

| Range | Offset (pure geometry) |
|---|---|
| 5 m | 53 mm low |
| 10 m | 40 mm low |
| 15 m | 26 mm low |
| 25 m | 0 (the zero) |

This is the "inherent parallax problem" the M16's own documentation flags inside 15–20 m (W6), and
it is why a game that models ballistics needs the sight line above the bore, not coincident with it.

**Target:** model the sight line **66 mm above the bore** for AR-pattern irons and **71–80 mm** for
optic mounts; keep the red dot's reticle **within the central 50% of its window** in ADS; and place the
camera so the eye is on the sight axis **within 5 mm**.

---

## 5. The composition of the ADS frame

### 5.1 The rule the aim point imposes

The sight's optical axis must be the camera's forward axis, so **the reticle or front-post top edge is
at the exact centre of the frame** — `(0.500, 0.500)`. Everything else in the composition is arranged
around that fixed point, and nothing may move it.

This is also why the ADS reticle **replaces** the hip-fire crosshair rather than sitting inside it.
The hip-fire crosshair is a HUD stand-in for a bore direction the camera cannot see; in ADS the
weapon's own sight now *is* the aim indicator, and it is physically at the point of aim. Keeping the
crosshair would put a second, redundant mark on the same pixel and, worse, a mark that cannot track the
weapon's own parallax and sight-picture errors. Shipped implementations do exactly this: the dot is
"just an alternate crosshair existing in the HUD blended based on the ADS alpha", cross-faded with the
transition (W28), and the point of shipping an ADS reload that "stays on the target" (W12) is that the
sight, not the HUD, owns the aim point.

### 5.2 How big the optic should be on screen

An aperture of diameter `d` at eye distance `e` subtends `2·atan(d / 2e)`. Divided by the camera's
**vertical** FOV, that gives the fraction of frame height the sight occupies:

> **fraction of frame height = 2·atan(d / 2e) / vFOV**

| Sight | d | e | Subtense | Fraction of a 55° vFOV frame |
|---|---|---|---|---|
| Rifle rear aperture (peep) | ~2 mm hole `[call]`, ~14 mm housing | 40 mm | 19.8° (housing) | **36%** |
| 30 mm red-dot tube | 30 mm | 65 mm | 26.0° | **47%** |
| Holographic window (22 × 30 mm) | 30 mm tall | 75 mm | 22.6° | **41%** |
| ACOG eyepiece (34 mm) | 34 mm | 38 mm | 48.2° | **88%** |

Those numbers are why magnified ADS reads as a black ring with a bright circle (the tube fills most of
the frame), why a rifle with irons in ADS has the sight housing filling the lower third, and why a red
dot looks "roomy". They also give the rig a single dial: **the optic's on-screen size is a pure
function of eye relief and aperture**, so if the frame looks wrong, the eye relief is wrong.

### 5.3 What is visible, and where

Composition conventions, consistent with the stage-blocking rule "most visible and communicative to
the player, while occluding as little of the game world as possible" (W11) and the golden-ratio
placement of the hip-fire weapon (W11):

| Element | Where it sits in ADS | Why |
|---|---|---|
| Aim point (dot / post top / reticle) | (0.500, 0.500) | it is the camera axis |
| Sight aperture (the bright circle or the peep's field) | centred on the aim point; diameter **36–47% of frame height**, so its top edge lands at y ≈ 0.26–0.33 | §5.2: size is a pure function of eye relief and aperture |
| Sight housing / optic body below it | centred horizontally, continuing from the aperture's lower edge down to y ≈ 0.72–0.88 where the hands cut it off | the housing's shadow falls below the reticle |
| Rear of the receiver / stock | **not visible** | it is behind the camera at 38–65 mm eye relief |
| Support forearm | enters from the **bottom-left**, x ≈ 0.05–0.35, angled 20–40° above horizontal | the support hand is on the handguard, forward and left of the sight |
| Firing hand + knuckles | **bottom-right**, x ≈ 0.60–0.85, y ≈ 0.78–1.0 | the grip is under and right of the receiver |
| Magazine | bottom-centre-right, often clipped by the frame edge | it hangs below the receiver, which is below the camera |
| Muzzle | **not visible** for irons/red dots; a sliver at the bottom-left for long barrels | the barrel is below and ahead of the sight line |

Two further conventions worth copying:

- **The world keeps its field of view; the weapon gets its own.** Shipped games set "the weapon
  field-of-view independently from the world / scene field-of-view" (W19) precisely because a weapon
  rendered at the world FOV looks stretched and distant in ADS (W28). If the view model is rendered at
  `FOV_w` while the world is at `FOV_c`, apparent sizes scale by
  **`tan(FOV_c/2) / tan(FOV_w/2)`** — a 65° world against a 50° weapon FOV enlarges the sight by
  **1.37×**, which is the difference between a tube that fills the frame and one that floats in it.
- **A magnified optic does not zoom the whole screen.** Insurgency: Sandstorm's "picture-in-picture"
  scope magnifies only the sight's own circle while the surrounding view stays at 1× (W29), which is
  the physically correct behaviour and the reason its ADS frames read as real.

**Target:** reticle at (0.500, 0.500) exactly; optic body spanning **≈ 35–50% of frame height** for a
1× sight on a 55° vertical FOV; support forearm entering below-left, firing hand below-right; no stock,
no receiver rear, no muzzle in frame.

---

## 6. The transition: hip fire → ADS in time, and in frames

### 6.1 Published ADS times

Community-measured weapon data from *Modern Warfare II*/*III*, the only mainstream shooters with
consistently published numbers (W26):

| Class | Example | ADS time | Frames @30 fps |
|---|---|---|---|
| SMG | Rival-9, WSP Swarm | **190 ms** | 6 |
| SMG | Striker | 230 ms | 7 |
| Assault rifle | MCW, M4 (MW2) | **220–240 ms** | 7 |
| Assault rifle | (AR average, MW2) | 249 ms | 7–8 |
| LMG | Holger 26 | 300 ms | 9 |
| LMG | RPK / RAAL | 380 ms | 11–12 |
| LMG | Pulemyot 762 | **450 ms** | 13–14 |

Two design facts sit in that table: the spread from fastest SMG to slowest LMG is **2.4×**, and the
value tracks mass, which is the same variable Grigsby describes for animation weight — "an LMG… a
little stiffer, not as flimsy as an assault rifle" (W12). Slack in the transition is also a mass cue:
`sprint-to-fire` in the same data set is **88–110 ms** for SMGs, so the total cost of "stop sprinting
and get the sights up" is under 300 ms for a light weapon and over half a second for a heavy one.

The band the brief asks about — **190–250 ms** — is where every SMG and rifle in that data set sits;
nothing in the corpus runs faster than 190 ms, and the heavy end is 450 ms. (150 ms is quoted in
shooter circles as the fast edge of the genre, but no source in this corpus documents a weapon at that
speed, so it is not used as a target here.)

### 6.2 What the transition should look like frame by frame

At our pipeline's 30 fps, a 240 ms rifle ADS is **7 frames** (7.2). The shape `[call]`, built from the
published timings plus the "head leads, gun trails" rule (W12) and the presentation steps in the pistol
manual — "bring the pistol up to your sight line… as you are pushing the pistol out, prepare the
trigger" and "at full presentation… a high, firm grip, correct sight alignment, correct sight picture"
(W2, §5-1e):

| Frame | What happens |
|---|---|
| 0 | hip fire; weapon at the low-ready or hip offset |
| 1–2 | the weapon **rotates** its sight onto the eye line before it translates (pitch first, then yaw); the camera's FOV blend begins |
| 3–5 | main weapon translation, 70–80% of the distance; support hand drives backward/up; sights arrive grossly aligned by frame 5 |
| 6 | sight picture achieved — reticle within a few pixels of centre, **2–4 mm of overshoot** on a real presentation, settled by the next frame |
| 7 | camera and weapon both at rest; sight picture exact; trigger finger moves from register to trigger only now |

Two failure modes to avoid. First, the **camera finishing before the weapon starts** — a full FOV
blend on frame 1 with the gun still at the hip reads as the world zooming rather than the weapon
rising; the camera may lead by one or two frames and no more. Second, the **sights arriving while the
weapon is still yawing**, which is the misaligned post in `pistol-sight-alignment.jpg`'s bottom panel
translated into 3D.

**Target:** rifle ADS **7 frames (233 ms)** at 30 fps; SMG **6 frames (200 ms)**; LMG **13 frames
(433 ms)**; camera blend leads the weapon translation by **1–2 frames and no more** (within 5% of its ADS value
by the time the sights are grossly aligned); overshoot **≤4 mm at the muzzle**, settled by the frame
after arrival; reticle within **±2 px** of centre at the settle frame.

---

## 7. The dimensioned sketch: a frame to check a render against

Normalised 16:9 coordinates. Check a rendered ADS frame against this list in order. **1–4 are the sight
picture** and fail hard; **9–11 are geometry** and fail as "this reads as a prop, not a weapon";
**5–8 and 12 are framing tolerance** — the frame can be a few percent off and still read.

| # | Check | Value | Tolerance |
|---|---|---|---|
| 1 | Reticle / post-top / dot centre | (0.500, 0.500) | ±2 px at 1920 × 1080 |
| 2 | Optic body's vertical centre line | x = 0.500 | ±0.005 (9 px) |
| 3 | Equal light either side of the front post | symmetric to within 3% of aperture width | ±3% |
| 4 | Post top level with rear aperture/notch tops | 0 px of step | ±1 px |
| 5 | Aperture circle: top edge | y = 0.26 (1× red dot) / y = 0.32 (irons) | ±0.03 |
| 6 | Housing bottom edge (where it is cut by the hands) | y = 0.72–0.88 | ±0.05 |
| 7 | Support forearm entering frame | from the bottom edge between x = 0.05 and 0.35, angle 20–40° | ±0.05 / ±5° |
| 8 | Firing hand knuckles | x = 0.60–0.85, y = 0.78–1.0 | ±0.05 |
| 9 | Stock / receiver rear visible behind the rear sight | **none** | must be zero |
| 10 | Muzzle visible | **none** for irons/red dots | must be zero |
| 11 | Weapon roll | vertical (no cant) | ±1° |
| 12 | FOV blend complete | world FOV = ADS FOV | exact at the settle frame |

Written as a sentence, so it can be read aloud while looking at a render:

> **A 1× sight picture is a centred circle. The dot or post top is on the centre pixel, dead centre of
> the frame both ways. The housing is a dark ellipse filling the lower-centre third — its top edge a
> third of the way down, its bottom lost behind the hands around four-fifths of the way down. The
> support forearm comes in from the bottom-left at about 30°, the firing hand's knuckles sit at the
> bottom-right, and there is nothing above them but the optic, and nothing below the frame but the
> magazine. No stock, no receiver rear, no muzzle, no cant, no crosshair.**

**Target:** all twelve checks pass on the settle frame before any ADS animation is judged on feel.

---

## 8. Gaps — what this corpus does not have

- **No published ADS *animation* curve.** The industry numbers above are *total* time to a usable
  sight picture, measured by players from video. No studio in this corpus publishes the easing, the
  overshoot, or the camera-vs-weapon lead; §6.2's frame table is our `[call]`, built from the published
  totals plus the head-leads/gun-trails rule (W12) and the pistol presentation steps (W2).
- **No measured eye relief for iron sights.** The 30–50 mm band is derived from the charging handle's
  position relative to the rear aperture plus the historical nose-to-charging-handle instruction
  (W27); no manual states a millimetre figure, because on irons the "right" eye relief is whatever the
  shooter's cheek weld produces.
- **No first-party FPS ADS frame to measure.** Every screenshot of *Modern Warfare*, *Battlefield*,
  *Tarkov* and *Ready or Not* is copyrighted, so none is in this repo and none of the screen
  percentages in §5.3 were measured off one. They are derived from the sight subtense arithmetic
  (§5.2), the blocking rule from the GDC 2013 talk (W11), and the requirement that the reticle be at
  frame centre. The photographic references in `images/weapon-hold/` show the *optics* at real eye
  relief, which is the input to that arithmetic.
- **No parallax measurement of our own.** EOTech's spec (W25) is used as published; we did not test an
  optic. Since a game camera has no parallax by construction (§4e), that budget is a design bound, not
  a simulation requirement.
- **No data on 1.5×/3× magnified ADS framing** beyond the subtense arithmetic. Insurgency's
  picture-in-picture scope (W29) is cited as the correct behaviour, not measured.
