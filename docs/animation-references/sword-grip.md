# The sword grip — how a longsword is actually held, carried and sheathed

The reference for Sentinel's sword hand, the WARDEN weapons' hands and the Neuromancer's dagger, and
the reasoning behind the numbers in `art/scripts/grip_solve.py`. This corpus follows
`locomotion-breakdown.md` and `weapon-hold.md` in form: measured numbers say where they come from,
a `[call]` marks a value that is ours rather than the source's, and every section ends with **Target:**
— the one value the pose is judged on.

Sources are cited inline (`S1`…`S20`) and listed in `sources.md`; images are in `images/sword-grip/`
and credited in `images/CREDITS.md`.

---

## 1. The sword this is written for

Measured off `art/blender/sentinel_sword.blend` and the shipped `game/assets/weapons/sword/sword.glb`:

| Part | Measure |
|---|---|
| Overall length | **1.26 m** |
| Blade | **0.94 m**, 47 mm wide at the ricasso tapering to 15 mm before the point |
| Hilt (grip) | **0.31 m** long, **22 × 25 mm** oval — a true two-handed hilt |
| Guard | a 76 mm disc at the ricasso plus a wing web that reaches **90 mm** down the front of the hilt |
| Knuckle bow | a loop on the knuckle side from the pommel to the guard, standing **up to 119 mm** out |

That guard is the constraint the hand has to live with. A hilt whose wing web comes 90 mm down the
front cannot be held with the fist just under the cross as a plain cruciform sword is: the index
finger would be inside the wing. The fist therefore sits **below the wing web**, at 30 mm up the
hilt from the pommel cap, which is where the render proof sheets put it.

**Target:** dominant fist centre **y = 0.030 m** up the hilt (marker `Grip`), index knuckle clear of
the wing web at y = 0.060, heel of the hand still on the hilt.

---

## 2. The orthodox grip, and what "closed" means

Twelve-hundred years of fencing manuals describe one grip, and the modern teaching versions agree
with them on the numbers (S1, S2, S3, S4, S5, S6):

> "To do the common grip, with your lead hand (usually the right hand), hold the sword just below the
> crossguard. Place your index finger close to the underside of the crossguard (nearly touching), but
> place the small of your thumb (the bit between your thumb and index finger) so it is 1 to 2 inches
> (2.5 - 5 cm) away from the crossguard." (S1)

> "Lead hand (typically right for right-handers) grips just below the crossguard, thumb lightly
> touching or overlapping the ricasso or guard for stability. Rear hand grips either directly on the
> pommel … Grip strongly with the last three fingers of each hand; keep index finger and thumb
> relaxed." (S2)

> "Grip most strongly with the last three fingers of the hand, with the index finger and thumb not
> gripping tightly at all this grip is slightly angled so that the wrist does not fall perpendicular
> to the grip, but instead allows a natural extension of the arm." (S4)

Four things come out of that, and all four are checkable in a rig:

1. **The fist closes on a cylinder, not on a point.** The fingers wrap the cross-section — proximal
   to the surface, intermediate along the curve, distal pad on the far side — and the hand's own
   diagonal decides the tilt of the hilt in the palm. This is the whole of `grip_solve.grasp()`.
2. **The index side is the guard side.** The hilt crosses the palm from the heel (ulnar, proximal)
   out through the thumb-index web, so the guard sits on the index side of the fist and the pommel
   against the heel. That fixes the roll of the hand about the blade, which is the number the old
   rig got wrong: its palm axis ran *along* the hilt, so the sword came out of the side of the fist.
3. **The wrists stay in line.** "If your wrist is bent at a sharp angle during a particular guard or
   cut, then chances are you're doing it wrong" (S4); "wrist alignment without sharp bends, as
   excessive flexion … weakens structure" (S2). The blade therefore reads as a continuation of the
   forearm's line, not as a hammer hanging off a fist.
4. **The edge has a name and a side.** "The edge closest to your second knuckles is the long edge …
   the edge closest to your forearm is the short edge" (S3). On this sword the true edge is the one
   under the wing guard's side of the blade, and the knuckle bow is on that side for the same
   reason: it protects the back of the hand holding it.

**Target:** every finger's bone centre 26–28 mm from the hilt axis (hilt 12.5 mm + finger 13.6 mm),
fingertips driven to the palm side, thumb opposed across the index; **no finger bone inside the hilt
or the guard, by 1 mm**.

---

## 3. The rear hand: pommel for the big cuts, blade for the half-sword

The rear hand has two homes and the manuals are explicit about which is which.

- **On the pommel** for the large cuts, so the pommel can swing and turn in the strike: "the off-hand
  can hold the grip either near the pommel or can grip the pommel itself" (S3); the Döbringer
  manuscript argues for the grip precisely because "with the pommel swinging itself and turning in
  the strike you will strike harder than if you were holding the pommel" (S3, quoted). S1 puts the
  rear hand "on or just in front of the pommel, held with your last three fingers, index finger
  forward".
- **On the blade's flat** for armour work — the half-sword, *mezza spada*, *halbschwert*: "gripping
  the central part of the sword blade with the left hand in order to execute more forceful thrusts"
  (S8); "the pressure of the hand should be on the flats, not the edges … hold the sword so that the
  thumb sides of the hands are facing each other, in the same way one would grasp a bar to lift
  weights. The dominant hand remains on the hilt" (S9). Fiore's own text for the strong guard: "I
  hold my blade at the middle with my left hand" (S11).

Both of those are stations on the same hilt axis, so the rig carries them as one parameter: the
`Grip_Support` marker at **−0.118 m** (rear hand on the pommel end of the hilt) and `Grip_Blade` at
**+0.520 m** (rear hand at the middle of the blade).

This is why `Sentinel_Block_Idle` is a half-sword brace and not a hilt guard: it is the close-quarters
answer to a blow, the rear hand on the flat with the point up and out, and it is the pose the corpus
can hold for a whole loop without the rear arm running out of reach.

**Target:** two-handed clips put the rear fist on a marker within **2 mm**; the rear hand's fingers
wrap the *flats*, never the edges.

---

## 4. Carrying a drawn sword while moving

There is no manual for running with a sword, but there is a period instruction for carrying one in
the street, and it is specific:

> "I suggest that at night, the montante is carried without a sheath, and the wielder without a cloak,
> and the montante in the left hand, tilted diagonally, and not on the back as many carry it."
> — Godinho, *Arte de Esgrima* (1599), p. 99 (S12)

Three properties of that carry are what matter for animation:

- **Tilted diagonally, low.** The blade hangs behind the hip at a diagonal, not vertically (which
  would drag) and not on the back (which cannot be drawn).
- **The tip is the hazard.** It has to clear the ground and the cape at every frame of every gait,
  and the edge has to face away from the leg.
- **The other arm is free.** The gait's arm swing is then only broken on one side, which is the
  cheapest way to keep the locomotion silhouette: the free arm still counter-swings the legs.

**Target:** carry hilt at the right hip, **tip ≥ 0.10 m** off the floor and **≥ 70 mm** clear of the
cape in every frame of `Sentinel_Combat_*`; the free arm keeps its counter-swing.

---

## 5. Sheathing and drawing: back or hip?

The honest answer from the sources is that **a blade longer than the arm cannot be drawn from a
closed scabbard on the back**:

> "While having a sword on the back has become very popular in the modern imagination, trying to draw
> a sword from such a sheath is a bio-mechanical nightmare … swords were sheathed just below the hip
> for a good reason - it is practical." (S13)

> "Period art is full of Landsknechten carrying their two-handers [braced over the shoulder] … but I
> have never seen a single period depiction of a sword scabbard actually worn on the back." (S14)

So the drawable mount is the hip, and the back mount is transport. Sentinel's design has no scabbard
mesh (his reference turnaround shows the caped figure and no sword furniture at all) and the mantle
owns the hip line, so this corpus makes a deliberate **design call**: the sheathed sword stays on the
back, hilt above the right shoulder and blade raked down across the mantle, and the draw is authored
as an over-the-shoulder pull with the hand meeting the hilt *in its sheathed orientation* and a short
"clear" beat before the sweep. The honest alternative — a left-hip cross-draw — is not available at
this sword's length (0.94 m of blade against a 0.55 m arm) without a throatless scabbard that the
model does not have.

**Target:** the draw's first key closes the hand on the sheathed hilt within **2 mm** of its
orientation; the sheathed blade never enters the body or the cape in any clip.

---

## 6. Anthropometry: why these hand and hilt numbers are right

The rig's hand is 0.182 m wrist-to-fingertip. Adult male hand length is **193 mm (50th), 177–210 mm
(5th–95th)** and hand breadth **88 mm (50th)**, from the ANSUR II survey (S15) — so Sentinel's hands
are a large-but-human 2 m figure, and the finger lengths in the build (index 38/28/21 mm, middle
42/30/23, ring 39/28/21, little 32/23/18) sit inside the human range for a hand that size.

Ergonomics fixes the grip diameter the fingers have to close on: **power-grip handles are 30–50 mm,
about 40 mm** (S16), and the most comfortable diameter is about **19.7 % of hand length** (S17), which
for a 193 mm hand is **38 mm**. This hilt is 22 × 25 mm — deliberately *slimmer* than a tool handle,
which is correct for a sword: a longsword's grip is built to be wrapped by a hand that is also
controlling an edge, and the survey swords this corpus looked at (S18, S19: the Brescia Spadona and a
Walters hand-and-a-half) are in the same range. A hilt that is comfortable in the tool sense (40 mm)
is a club to a fencer.

**Target:** hilt cross-section 22 × 25 mm; fingers sized so a full wrap is ~180° of arc, not a full
turn (0.87 m of finger over a 78 mm circumference would be 1.1 turns if the wrap radius were the
hilt's own, which is why the wrap radius is the hilt plus the finger's meat).

---

## 7. What the frames show

`images/sword-grip/` holds the plates and photographs this pass was built on. Each one establishes a
different thing:

| Frame | What it establishes |
|---|---|
| `fiore-guards-plate.jpg` — Fiore dei Liberi, *Flos Duellatorum*, Getty MS Ludwig XV 13, 23r | The guard set, and in the crossed-hands figure the fact that both hands share one hilt with the wrists stacked, not side by side. |
| `fiore-plays-plate.jpg` — same MS, 29v | Close play: hands stay on the hilt through the bind and the half-sword plays, the sword rotating about a two-handed grip rather than being re-gripped. |
| `meyer-1570-plate.jpg` — Joachim Meyer, *Gründtliche Beschreibung* (1570) | An engraving of the orthodox hold with the left hand at the pommel: the fist shapes, the index just under the cross, the wrists straight. |
| `talhoffer-halfsword-plate.jpg` — Codex Palatinus Germanicus 359, 46v | Half-sword: rear hand on the middle of the blade, thumb sides facing, used to thrust at armour. |
| `brescia-spadona-hilt.jpg` — the Brescia Spadona (Wikimedia Commons) | Hilt proportions on a real longsword: the grip's length-to-house and the oval cross-section. |
| `walters-hand-and-a-half.jpg` — Walters Art Museum 51.479 | The hand-and-a-half proportion: hilt long enough for two fists, guard small — the shape this sword's 0.31 m hilt is in. |

---

## 8. The grip contract, in numbers

Everything above collapses into these numbers, which are the ones `grip_solve.py` ships:

| Quantity | Value | Why |
|---|---|---|
| Hilt axis in the hand | the palm's transverse axis, tilted **20°** distally | the heel→web diagonal of the hand (S1, S2, S3) |
| Hand roll | back of the hand faces the knuckle bow | the bow exists to protect it (S3) |
| Grip point in the hand | 55 mm from the wrist, 38 mm off the metacarpals, palm side | a fist closes in front of the palm, not through it |
| `Grip` station | 30 mm up the hilt | under the wing web |
| `Grip_Support` station | −118 mm (pommel end) | S1, S3, S6 |
| `Grip_Blade` station | +520 mm (mid-blade) | S8, S9, S11 |
| Finger wrap stop radius | hilt half-width + finger radius + 1 mm | contact, not intrusion |
| Hand-on-marker tolerance | **2 mm** | the validator's gate |
| Finger penetration tolerance | **1 mm** | the validator's gate |
| Blade-to-body/cape clearance | **2 mm** | the validator's gate |

The tolerance numbers are the build's, not the sources': 2 mm is two orders of magnitude tighter than
a viewer can see at third-person distance and a few percent of the hilt's own thickness, so it fails a
real defect and not a wobble.
