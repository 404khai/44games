# Weapon hold — how a person actually holds a rifle and a pistol

The pose references for every weapon-carrying character in SECTOR 44: the three RUNNERS (Killshot,
Sentinel, Neuromancer), the four WARDEN enemies (SCOUT, GUNNER, MARKSMAN, ID OFFICER), and the
first-person view model. This document is the **reference** — the measured hold, not a plan for the
rig. It covers what the body does; `ads-sight-picture.md` covers what the camera sees through the
sights.

**Units and conventions**

- Lengths in millimetres and centimetres on a **1.85 m reference character**, scaled linearly by rig
  height like the locomotion corpus (a 1.78 m rig ×0.962, a 2.10 m rig ×1.135).
- Where a number is **measured** it says where from. Where it is **derived** the arithmetic is shown.
  Where it is **our direction call** — the pose decision this corpus makes where the literature gives
  a range — the line says `[call]` and stands on the reasoning given.
- "Sight height over bore" (HOB) is the vertical distance from the centre of the bore to the centre of
  the sighting plane. It is the single number that decides whether a hold reads as a real cheek weld
  or as a head tilted onto a prop.
- Every section ends with **Target:** the one value the pose is judged on. Targets are this corpus's
  own pose decisions by definition; `[call]` marks a number in the prose or tables that is ours rather
  than the source's.

Sources are cited inline by id (`W1`…`W29`) and listed in the appended section of `sources.md`.
Photographic references live in `images/weapon-hold/`.

---

## 1. The shoulder pocket: where the stock actually sits

The butt does not sit on the shoulder joint, and it does not sit on the biceps. It sits in the
**pocket** — the small hollow between the clavicle and the deltoid, over the pectoral shelf, roughly
two finger-widths medial to the acromion (the bony point of the shoulder) and one finger-width below
the clavicle. Army doctrine names this the "shoulder pocket" and repeats it for every firing position,
standing to prone: *"Place the weapon's butt stock high in the firer's shoulder pocket"* (W1, §6-40);
*"the butt stock is placed high enough in the shoulder to allow for an upright head position"* (W1,
Stock Weld / Butt Stock, §6-3).

Two rules come out of that doctrine and both are visible in the reference photographs:

1. **High, not outboard.** The butt goes high enough in the pocket that the head can stay upright. A
   stock carried out on the deltoid ball — "putting the gun out on their shoulders" — is the classic
   cause of a head tipped down and sideways into the stock (W4).
2. **Directly under the eye.** Retired Navy SEAL instructor Chris Sajnog teaches the buttstock "into
   your chest… directly below your eyeball", precisely because "if you place the buttstock right below
   your eye, you don't have to tilt your head, you can just look straight into the sights" (W4). This
   is the anatomical version of the doctrine rule above.

**How much of the butt plate contacts.** A standard collapsible carbine butt plate is on the order of
**100 × 50 mm** `[call]`, read off the reference photographs and the standard stock's proportions. In
the shoulder pocket the plate's **upper half to two-thirds** takes the contact against the pectoral
shelf, and the **toe** (the bottom edge) commonly stands a few millimetres clear
of the shoulder — which is exactly why doctrine can describe the "ready" position as *"the toe of the
butt stock is in the Soldier's shoulder"* (W1, §6-27) while still calling for a high pocket in the
firing position: at the ready the rifle is deliberately parked on the toe, and on presentation it
rolls up and in until the plate is flat in the pocket. With a plate carrier on, the contact area drops
to the plate's upper third and moves medially; doctrine accepts this — *"Side to side placement will
vary depending on equipment worn while firing"* (W1).

**In the reference photograph** (`images/weapon-hold/rifle-stock-shoulder-cheek-weld.jpg`) the butt
plate is fully seated in the pocket below the clavicle, the shooter's shoulder is squared to the
muzzle, and the stock's toe is flush — no daylight under the plate.

**Target:** butt plate in the pocket **20–40 mm below the clavicle, 20–40 mm medial to the
acromion**, plate flat against the pectoral shelf with the top edge level with the collarbone; on a
1.85 m rig this puts the stock's centre line about **70 mm below the shoulder joint centre** and
**35–50 mm inboard of it**. At the ready, the same rifle sits on the **toe** of the stock only, and
the pose must show that difference — a ready that is flat in the pocket has no presentation beat to
animate.

---

## 2. Cheek weld, head position, and the sight line

"Cheek weld" (Army: "stock weld") is the placement of the head on the stock, and doctrine is explicit
that its whole purpose is repeatability of the sight line: *"Stock weld is the placement of the
firer's head on the stock of the weapon. Correct stock weld is critical to sight alignment. The firer
rests the full weight of the head on the stock. The head position is as upright as possible"* (W1,
§6-3).

Four rules, all from that paragraph and its neighbours:

- **Inside of the cheekbone or the jaw, never the chin, never the temple.** Doctrine says "the bony
  portion of the cheek placed on the stock is the basic starting point" and leaves the detail to the
  shooter's face (W1). On an AR-pattern carbine the comb is low enough that the contact is usually the
  **mandible/lower cheek**, not the zygomatic arch — see the arithmetic below.
- **Full weight of the head on the stock.** Not a light touch: the correct frame shows the skin of the
  face pushed up by the head's weight, and the incorrect one shows the head hovering (W1, Figure 6-1,
  reproduced at `images/weapon-hold/rifle-stock-weld-correct-incorrect.png`).
- **Bring the rifle to the head, not the head to the rifle** (W1). This is the single line that
  separates a soldier's mount from an animator's. The neck stays long and the head stays level.
- **Head upright and behind the sights, not canted round them.** *"Hold your head upright and in a
  natural position… Hold your head level (not tilted to the left or right or forward)… Bring the
  weapon sights to your head so that your head moves very little or not at all"* (W2, §7-12). A head
  canted 10–15° to the side to reach a low-mounted optic is a real failure mode, and it reads on
  screen instantly as a prop rather than a weapon.

### Sight height over bore, and how much cheek you give up

The eye must sit **on the sight line**, so the vertical gap between the stock comb and the eye is
decided by the HOB, not by taste:

> **eye-above-comb = HOB − comb-height-above-bore**

Measured anchors:

- **AR-pattern iron sights: HOB = 66 mm (2.6 in)** — the standard, universally quoted figure for the
  mil-spec AR sight plane, centre of bore to the tip of the front post (W7, W8). A lower-third
  red-dot mount sits at about **71 mm (2.8 in)**; a tall "1.93 in" mount puts the optic centre at
  about **80 mm** (W8).
- **Rail top to bore centre: 31 mm (1.24 in)** (W8).
- **The carbine buffer-tube top (the comb) sits a few millimetres below that rail**, so
  `comb ≈ 25–30 mm above bore` `[call]`, derived from the rail figure and the stock drawings.

So for a bare carbine with irons: **66 − 27 ≈ 39 mm of gap between the comb and the eye centre.** The
eye centre is about **30 mm above the top of the cheekbone** in a typical adult face, which means a
66 mm HOB *cannot* put the cheekbone on the comb — the contact lands on the **jaw/lower cheek**, and
that is what the real photographs show (`rifle-stock-shoulder-cheek-weld.jpg`: the comb is under the
mandible, not under the eye socket). Every 10 mm of extra optic height pushes the contact a further
10 mm down the face:

| Setup | HOB | Eye-above-comb (comb ≈ 27 mm) | Contact point |
|---|---|---|---|
| AR irons | 66 mm | 39 mm | lower cheek / mandible |
| lower-1/3 red dot | 71 mm | 44 mm | mandible |
| tall mount (1.93 in) | 80 mm | 53 mm | jaw line, "chin weld" |
| 30 mm-tube optic on low rings | ≈ 70 mm | 43 mm | mandible |
| bolt-action with a raised comb | 40–45 mm | 13–18 mm | true cheekbone |

This is the honest version of "how much cheek is given up": on an AR-pattern rifle with irons you give
up the cheekbone entirely and weld on the jaw; the head is *more* upright as a result, not less. A rig
that welds the zygomatic bone onto a 66 mm-HOB weapon has to tilt the head down ~10–12° to get the eye
on the sight line, and that tilt is the tell.

**Target:** contact patch = the **mandible and lower cheek**, 25–35 mm of stock length under the
contact, head **level in roll (0° ±2°)**, neck long; the eye's vertical distance to the comb **39 mm
for irons and 44–53 mm for an optic**; the head does not move between shots, so any head bob in idle
is **≤1°** and phase-lagged behind the chest, never leading it.

---

## 3. The firing hand

Army doctrine is the best description available and it is worth quoting at length, because it is
already written as a rig instruction (W1, §6-3, "Firing Hand"):

> "Place the pistol grip in the 'V' formed between the thumb and index finger. The pressure applied is
> similar to a firm handshake grip… the Soldier places the back strap of the weapon's pistol grip high
> in the web of his firing side hand between his thumb and index (trigger) finger. The Soldier's
> trigger finger is indexed on the lower receiver, well outside the trigger guard and off the magazine
> release to prevent inadvertent release of the magazine. The firing hand thumb (or trigger finger for
> left-handed firers) is indexed on top of the safety selector switch. The Soldier grasps the pistol
> grip with his remaining three fingers ensuring there is no gap between his middle finger and the
> trigger guard."

Decomposed into what the rig has to show:

- **Web of the hand high under the tang.** The backstrap's top edge presses into the web between thumb
  and index, so the hand sits as high on the grip as the tang allows — this is what stops the wrist
  from having to cock to reach the trigger, and it is the "high grip" that TC 3-23.35 also demands for
  the pistol (W2, §6-23: grip "high on the grip as close as possible to the line of bore").
- **Wrist straight.** The forearm line continues through the back of the hand; no ulnar deviation
  toward the little finger, no wrist cocked up to reach the trigger. A straight wrist is what lets the
  recoil impulse travel down the forearm instead of folding the hand.
- **Trigger finger straight, indexed on the receiver.** Current doctrine, quoted above: the finger is
  **straight along the receiver, outside the trigger guard**, and specifically *off the magazine
  release* (a real failure mode on the AR: an indexed finger that rests on the mag catch drops
  magazines). This is "trigger discipline" / the "finger register point".
- **Thumb on the selector.** The firing thumb rests on top of the safety selector — which is the
  correct idle for a weapon on safe, and it makes the safety flick read in animation without a hand
  leaving the grip.
- **Three-finger wrap, no gap.** Middle, ring and little fingers wrap the grip with no daylight
  between the middle finger and the trigger guard.

The register point is visible and measurable in the reference photograph: in
`rifle-stock-shoulder-cheek-weld.jpg` the gloved index finger lies straight along the receiver above
the trigger guard, roughly parallel to the bore, with its tip short of the magazine release.

**Target:** web contact **at the top of the backstrap**, within **5 mm** of the tang; wrist
**0° ±3° of forearm line**; trigger finger **straight (MCP/PIP ≈ 0°/5°) along the receiver, 5–10 mm
above the trigger guard's top edge** when not firing; only the **distal phalanx** on the trigger when
firing, contact at the pad's centre, and the finger **clears the trigger guard on the way out** (never
slides out through it).

---

## 4. The support hand

The support hand is the aiming hand. Doctrine is direct about all three of its jobs — position,
pressure, and how far forward (W1, §6-3, "Nonfiring Hand"):

> "The non-firing hand is placed as far forward as comfortable… it should be as close to the handguard
> as naturally possible to aid in recoil management… the firer should strive to have the thumb of the
> nonfiring hand provide downward force on the handguard. The pressure will provide the necessary
> force to assist in the management of the muzzle rise from recoil."

And in the standing supported position: *"The nonfiring hand will hold the hand guards firmly and push
against the artificial support"* (W1, §6-38) — the handguard, never the barrel, because a hand on the
barrel deflects shots.

### How far forward, in centimetres

Three independent ways of arriving at the same number:

1. **Doctrine:** "as far forward as comfortable", "as close to the end of the handguard as naturally
   possible" (W1). Not a measurement, but it fixes the intent.
2. **Derived from AR-pattern part dimensions.** Trigger to the front face of the magazine well is
   about **25 mm** and the magazine well about **65 mm** deep front-to-back (both `[call]`, read off
   AR-pattern drawings), so the front of the well is **~90 mm** ahead of the trigger. Magpul MOE handguards mount at **168 mm (carbine)** and
   **218 mm (mid-length)** (W10), and full-length M16A4 rails run ~300 mm. With the support hand on
   the front half of the handguard:
   - carbine handguard, hand at its front: **≈ 260 mm** ahead of the trigger;
   - mid-length, hand at its front: **≈ 310 mm**;
   - rifle-length (M16A4) rail: **≈ 390 mm**.
   That is the **26–40 cm** band for a 0.7–1.0 m rifle.
3. **Measured on the reference photograph.** In `rifle-stock-shoulder-cheek-weld.jpg` (6000 × 3376
   original) the trigger sits at ≈ x 4030 px and the support hand's centre at ≈ x 2300 px, with the
   muzzle at ≈ x 360 px: the hand is **555 px ahead of the trigger out of a 1175 px trigger-to-muzzle
   span, i.e. 47% of the way to the muzzle**. Applying that ratio to a bare 16-inch carbine
   (trigger-to-muzzle ≈ 510 mm) gives **≈ 240 mm**; to the suppressed rifle in the photo
   (≈ 660 mm) it gives **≈ 310 mm**.

The three methods agree inside **45–60% of the trigger-to-muzzle distance**, which for the 0.7–1.0 m
rifles in this project is **26–40 cm forward of the trigger guard**.

### Thumb over bore or thumb under

Both are used, and the choice is a trade:

- **Thumb over the bore ("C-clamp", high grip)** — the thumb lies along the top of the handguard with
  the web over the 12 o'clock rail. It gives **downward pressure directly over the bore**, which is
  the force doctrine asks for against muzzle rise (W1), and it lets the support arm *drive* the
  weapon onto the next target: "your other hand is used to drive the gun… you want to have some part
  of your hand on top of the gun because it will go up when it goes bang" (W4). This is the grip the
  reference photograph shows: `rifle-support-hand-handguard.jpg` is a straight-down-the-rail view of
  the web wrapping the rail with the thumb forward over the top and the fingers curled round the side.
- **Thumb under / thumb along the side** — the older field grip and the grip on a magazine-well hold
  or on an AK-pattern fore-end with no rail. Less muzzle control, better wrist neutrality.

The craft note that matters for animation is that the originator of the popular C-clamp, Travis Haley,
has publicly walked it back: at maximum wrist rotation with the shoulder rotated up, *"your wrist is
locked, your shoulder's at max rotation, guess what's left in the middle? Your elbow"*, and clinicians
are seeing "a combination of both golf and tennis elbow in shooters from doing this" (W5). So the
thumb-over-bore grip is legitimate but it must not be posed at *maximum* wrist rotation: the web sits
on the rail, the wrist is rolled over by **≈60–80°, not 90°+**, and the elbow drops rather than being
driven up.

**Target:** support hand centre **26–40 cm forward of the trigger guard** (≈45–60% of
trigger-to-muzzle); **web of the support hand on the handguard, fingers wrapping the sides, thumb
forward along the rail (thumb-over) for a rail-equipped carbine**; the hand never on the barrel; the
wrist rolled over by **60–80°** with the forearm's long axis angled **10–25° up** from the bore line,
so the arm is a straight push, not a folded brace.

---

## 5. The elbows

Both failure modes are named in doctrine and in training material, and they are opposite errors.

- **Crushed into the ribs.** Elbows pinned to the body make a hinge: "a lot of people will have their
  elbows down… what you're doing if your elbow is down is creating a hinge point to actually help the
  gun go up when you shoot" (W4). The rifle then rotates about the elbow instead of recoiling into the
  shoulder, and the muzzle climbs between shots.
- **Flared (chicken-winged).** The support elbow driven up and out at maximum shoulder rotation locks
  the elbow joint as the only shock absorber in the chain and is the injury mechanism described above
  (W5); visually it also opens the silhouette and lifts the support hand off the top of the rail.

The working range `[call]`, from the geometry of a squared-up standing stance with the support hand at
26–40 cm:

| Joint | Angle | Notes |
|---|---|---|
| Support elbow flexion | **95–125°** (i.e. 55–85° from straight) | a straight support arm on a rifle is only seen on a pistol or a foregrip further back |
| Support upper arm, from the torso's vertical | **30–50° out** | elbow visible outside the ribcage silhouette, not above the shoulder line |
| Firing elbow flexion | **60–90°** | the grip hand's elbow hangs; on a standing rifle it is the lowest point of the arm |
| Firing upper arm, from the torso's vertical | **10–30° out** | close to the ribs but not touching; with body armour it rests on the plate |
| Support elbow below the bore line | **1–2 hand widths** | the support wrist is under the handguard, so the elbow is below the muzzle line by construction |

In a kneeling or prone supported position the support elbow goes *under* the rifle (W1, §6-41
"Place the non-firing elbow directly underneath the rifle") and the numbers no longer apply — that is
a different pose, not a variation of this one.

**Target:** support elbow **95–125° of flexion, 30–50° out from the torso**, two hand-widths below
the bore line; firing elbow **hangs at 60–90°**, 10–30° off the ribs; **no elbow touches the ribcage**
and **no elbow rises to shoulder height**.

---

## 6. The line of the barrel relative to the gaze

Three separate alignments are being solved at once and it helps to name them because an animator can
get two right and the third wrong:

1. **Eye → rear sight → front sight** (sight alignment). In first person this is fixed by the camera;
   in third person it is what the head and weapon must agree on. See `ads-sight-picture.md` §3–4.
2. **Sight line → bore** — the HOB and the zero. A 66 mm HOB rifle zeroed at 25 m shoots *low* inside
   that distance — the line of sight is 66 mm above the bore and the trajectory has not climbed to it
   yet — by about 40 mm at 10 m (the arithmetic is in `ads-sight-picture.md` §4f). The M16's own
   documentation calls this the weapon's inherent close-range parallax and notes the shooter must aim
   high inside 15–20 m (W6).
3. **Barrel → gaze** — where the muzzle points relative to where the character is looking. In the
   firing position, but *not* in ADS, the head is turned onto the weapon; the gaze and the bore
   coincide only within the few degrees the neck can hold. This is why a third-person carry never has
   the head looking down the barrel: the *eyes* track the threat while the *head* sits behind the
   stock.

For a held weapon at the shoulder, the barrel is **level to slightly elevated (0° to +2°)** relative
to the sight line for a target at eye height, and the shoulder line stays square to the muzzle within
**±10°** — a bladed stance (30–45°) belongs to the bolt-gun/competition tradition, not to a carbine
carried for room clearing, and it changes the whole silhouette.

**Target:** shoulder line within **±10°** of the muzzle's azimuth in a combat carry; head roll **0°
±2°**; head yaw **≤2°** off the weapon's azimuth in the firing position (the head is behind the
sights, not beside them); trunk lean **3–8° forward** in standing; the muzzle stays on the character's
aim line and never drifts with the idle.

---

## 7. The pistol

Two-handed, thumbs forward, wrists locked, arms extended without locking the elbows. Every element of
that sentence is doctrine:

- **Grip.** The support hand goes on first, high, with its heel against the grip and the "palm of the
  nonfiring hand … in full contact with the pistol grip and links perfectly with firing hand"; the
  support hand "provides most grip pressure" and must not touch the slide; the firing hand's three
  lower fingers pull the pistol straight back into the support hand (W2, §6-23, §6-26).
- **Thumbs.** Doctrine's version is stacked along the frame: "place the nonfiring thumb alongside the
  firing thumb. The firing thumb should sit above the nonfiring thumb. Both thumbs sit parallel to
  the pistol frame to avoid interfering with the pistol's slide" (W2, §6-26). The modern training
  consensus has both thumbs pointing forward along the frame out of the same reasoning — "thumbs
  forward… widely considered the most stable two-handed grip for recoil management" (W9). Either reads
  correctly on screen; the **thumb must be forward of the slide's travel**, never behind the slide.
- **Wrist lock.** Doctrine separates the elbow from the wrist explicitly: "Soldiers must not completely
  lock out their arms when firing the pistol. Having a slight bend in their elbows will aid in managing
  recoil… Soldiers will lock out their wrists to assist in recoil management" (W2, §6-34). Locked
  wrists, unlocked elbows. The support wrist "rolls forward" to lock against the grip (W2, §5-1e,
  §6-16).
- **Extension.** "Fully extend the arms, without locking out the elbows… Extend your arms without
  pushing them past their natural range of motion. Do not lock your elbows. Center your arms on your
  chest or hold them slightly offset on your dominant eye side, forming a triangle between your chest
  and arms" (W2, §6-35, §7-13).
- **Sights on the eye line.** "Bring the pistol up to your sight line (sight line is when your sights
  and target are aligned)" (W2, §5-1e); the head stays level and the weapon comes to the head, not
  the reverse (W2, §7-12). In the finished pose the arms and the gaze make a shallow triangle: the
  sights sit **at eye height**, a hand's width below the horizon of the head, with the head looking
  over them rather than down onto them.

`images/weapon-hold/pistol-two-handed-grip.jpg` is doctrine's own photograph of the grip (TC 3-23.35
Figure 6-4) with the three callouts: thumbs stacked (1), support fingers over the firing fingers (2),
support palm high on the grip (3). `pistol-arms-extended-wrist-lock.jpg` shows the extension and wrist
lock from the side. `pistol-sight-alignment.jpg` shows what "sights aligned" looks like from behind
the gun — equal light either side of the post, tops level.

**Target:** support-hand palm **fully on the grip, heel under the beavertail, no contact with the
slide**; both thumbs **forward along the frame, below the slide line**; firing wrist **0° ±3°
deviation**; elbows **10–25° of flexion** (bent, not locked); arms extended so the pistol's **rear sight
sits 0.55–0.65 m from the eye** at full presentation (the muzzle then sits about 0.20 m further out); sights **at eye height**, head level and
behind the gun rather than over it.

---

## 8. How AAA shooters pose a held weapon — the published statements

This is the part of the corpus that is about game craft rather than anatomy, so it is short and
quoted. It is organised by what each studio actually said, not by what the finished game looks like.

### 8.1 First person and third person are different poses, and that is correct

Ryan Duffin (Senior Animator, EA/Danger Close — first-person weapon animation on *Battlefield 3*,
*Killzone 2*, *Medal of Honor: Warfighter*), GDC 2013 Animation Bootcamp:

> "Animations that look good in third-person typically do not work in first-person. They are heavily
> distorted by perspective, low detail, and poorly staged. We almost always need very different
> animations for first person and for third person." (W11)

and on how the frame is blocked:

> "You can think of the different first-person elements as actors on a stage, and figure out how to
> block them to be most visible and communicative to the player, while occluding as little of the game
> world as possible." (W11)

He also reports that when surveying gun placement across shipped games for *MoH: Warfighter*, "the
most pleasing weapon location corresponded to the spiral formed by the Golden Ratio as applied to the
screen", and that lining all the weapons up on that rule gave "a consistent and intentional look,
instead of just placing them arbitrarily on the screen" (W11). That is a blocking rule, not a
measurement, and `ads-sight-picture.md` turns it into screen coordinates.

The same talk names the compromise that our third-person poses have to live with: *"Nobody would
really reload right in front of their face like that, and the first-person camera FOV would not be
able to see a weapon that is fired from the hip, but we have to compromise on realism to keep all the
important action on screen"* (W11). Third person does not get to cheat this way; the third-person hold
is the honest one, because the whole body is visible. That is why the 3P hold in this document is the
doctrinal hold, and the 1P hold is the blocked one.

### 8.2 The weapon is not bolted to the camera, and the head leads

Mark Grigsby (Animation Director, Infinity Ward), on *Modern Warfare*'s "Active Idle":

> "We wanted to make sure it looked natural; real quick movements using your muscles… When you look
> around, we wanted to do a little bit of leading with the head, and then the gun travels behind."
> (W12, quoted in full in `locomotion-breakdown.md` §5.4)

and on mass:

> "Different calibers and different classes have different weights to them… An LMG here; it's a little
> stiffer, not as flimsy as an [assault rifle]." (W12)

The mass note is the reason our WARDEN GUNNER's hold should read *stiffer*: less pitch, less lag, a
heavier settle — the same pose with a different response curve.

Grigsby also describes the ADS-specific rule that most directly constrains our ADS animation:

> "One other thing we added this year is the ADS reload. In the past, if you're ADS, and you're
> shooting and you reload, the weapon would go off to the side, and you'd have to retrain to get to
> your target. This time if you reload, it stays on the target, so you can stay in the battle." (W12)

Khoa Le (Infinity Ward's Animation Director of Weapons, *MWII*) gives the scale of the work and the
method: about **six weeks per weapon** and "instances where there were over 100 unique custom
animations per weapon", starting from "research, research, research… I've got to know how the weapon
functions", and—the line that matters for this corpus—"I enjoy learning about tactical shooting and
then applying it with an animator's eye" (W13).

### 8.3 The carried weapon is a state machine, not a single pose

Ground Branch's design notes list **eight carry positions** excluding sprint, each defined as
"on target / off target / obstructed" with finger and safety state, and separate them into a **Ready**
(full extension, no sights) and an **Engaged** (full extension, sights) pose:

> "Ready: Full extension, sights not engaged. Aside from change of head angle, no different in
> animation from engaged. Distinction made between ready and engaged because you don't always use the
> weapons sights, especially in snap shooting / CQB." (W14)

That is the single most useful structural statement in this section: **ADS is a head-angle change plus
a small weapon translation, not a different arm pose.** Escape from Tarkov is now building the same
idea in the other direction — High Ready and Low Ready as distinct, stamina-priced stances, with the
animator noting that "it'll add immersion for players themselves, and make bots feel more human and
believable", while the studio keeps "a bit of theatrical flair" in the weapon animations (W15).

Ground Branch is also the clearest published description of how the ADS view is assembled: the camera
is **blended between the eye position and a dedicated "aim bone"** when the sights are engaged, "to
control what animations affect the players aim", to support multiple sights and ready positions, and
"to help the sight picture" — with the final camera view "fudged slightly to ensure a perfect sight
picture" (W16).

### 8.4 Weapon animation is authored at high rate and layered procedurally

Ready or Not's dev update: "every animation is created at 240FPS, and the weapons models have been
rigged so that they loosely shake and jolt in the appropriate locations during gunfire. This is
inspired heavily by Killing Floor 2"; the shake is "layered with a randomized node-based system",
adjustable per weapon, weight, attachment and officer condition (W17). In interview the studio adds
that the procedural layer "affects the visual aspects of the firing, and the direction of the fired
rounds" (W18) — i.e. the weapon's wobble is not decoration, it is the same signal the player reads as
accuracy. Ready or Not also ships "the ability to set the weapon field-of-view independently from the
world / scene field-of-view" (W19), which is the standard fix for ADS framing.

### 8.5 What this means for a third-person held weapon

Put together, the published craft rules reduce to four, and they are what the 3P hold in this document
is for:

1. **The 3P hold is the doctrinal hold** (§§1–7 above), because nothing hides it.
2. **The 1P hold is a blocked, distorted version of the same hold** (W11) — arms closer to the camera
   axis, hands rotated slightly to show more grip, stock shortened out of frame.
3. **ADS is a head-angle change**, not a new arm pose (W14).
4. **The weapon's motion is layered and lagged** behind the body, with mass setting the amplitude
   (W12, W17).

**Target:** one canonical 3P hold per weapon class (rifle at the shoulder, pistol at full extension),
two carry variants off it (high ready, low ready) plus sprint; the ADS pose shares the arm angles and
differs only in head pitch, weapon translation and camera blend.

---

## 9. Gaps — what this corpus does not have

- **No measured anthropometry of the shoulder pocket.** The 20–40 mm offsets in §1 are a `[call]`
  derived from anatomy atlases and the reference photographs, not from a study measuring where trained
  shooters seat the butt. The doctrine source (W1) says "high in the pocket" and nothing more precise.
- **No published elbow-angle study.** The 95–125° support-elbow band in §5 is our own geometry, sized
  from the support hand's position and the arm's segment lengths. No military manual or training
  school in this corpus states an elbow angle in degrees; they state the *rule* ("elbows down"—W1, "rotate
  the elbow out"—W4) and expect the range.
- **No frame-study or animation-direction statement from Naughty Dog or Ubisoft on weapon handling.**
  Both were searched for; the GDC material that exists from those studios is about character and
  locomotion animation, not weapon handling. The specific, quotable weapon-animation craft statements
  in this corpus come from Infinity Ward (W12, W13), EA/Danger Close via the GDC 2013 Animation
  Bootcamp summary (W11), and the independent studios Ground Branch, VOID Interactive and Battlestate
  (W14–W19); New World Interactive's picture-in-picture scope is cited in `ads-sight-picture.md`
  (W29). No Call of Duty, Battlefield, Tarkov or Ready or Not *frame*
  is reproduced in this repo — all of them are copyrighted, and the corpus is cited as text plus
  freely-licensed photography, per the policy in `sources.md`.
- **No third-person screenshot of any of those games** in `images/weapon-hold/`. Same reason. The
  photographs of real soldiers holding real rifles are the substitute, and they are better reference
  for the pose anyway.
