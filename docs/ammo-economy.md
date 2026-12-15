# The ammunition economy

Killshot is the only runner whose damage is finite, so the mission has to answer three questions:
what does a round cost, where does more come from, and what does a dry gunner do? This is the
contract for all three. The numbers below are the shipped ones; the resources named next to each
row are the only place a level thread needs to look to move them.

## 1. The pouch

| Weapon | Ammo type | Magazine | Start reserve | Reserve cap | Reload (tactical / empty) |
|---|---|---|---|---|---|
| QDC LONGARM (`combat/weapons/rifle.tres`) | `heavy` | 30 | 60 | **120** | 1.7 s / 2.2 s |
| BLANK SLATE V11 (`combat/weapons/pistol.tres`) | `light` | 12 | 24 | 60 | 1.2 s / 1.6 s |

A runner therefore lands with 90 rifle rounds (30 loaded + 60 in the pouch) and 36 pistol rounds.
The cap is the whole point of the change: `WeaponInventory.add_reserve()` clamps to the weapon's
`reserve_max`, so ammunition is something the runner *carries*, not a stockpile. Four rifle
magazines in the pouch is the ceiling; a full pouch refuses a pickup the way a full belt refuses a
medkit (`POUCH FULL // …`).

## 2. Placed magazines

`resources/mission/ammo_plan.tres` holds one `AmmoPlacement` per pickup — loadout, rounds, anchor and
offset — and `CampaignLevel._build_ammo_pickups()` instantiates a `MagazinePickup` for each entry at
the anchor the level kit publishes. Moving a magazine is an edit to the plan, never to level code.

| Anchor | Where | Magazine | Rounds |
|---|---|---|---|
| `drop` | insertion apron, beside the drop plate | rifle | 30 |
| `compound_gate` | inside the service gate | pistol | 12 |
| `entrance` | SEC-02 atrium landing | rifle | 30 |
| `sector_b` | SEC-02 corridor | pistol | 12 |
| `industrial` | industrial hall, on the descent | rifle | 30 |
| `deep_service` | U1 service deck, pump hall | pistol | 12 |
| `chamber` | U2 bomb chamber | rifle | 30 |
| `extraction` | extraction pad approach | rifle | 30 |

Total placed: **150 rifle, 36 pistol**. The first magazine sits at the drop so the pickup language
(orange glint, `+`, prompt line, belt/ammo HUD update) is taught before the first fight, and the last
one sits on the extraction pad because that is where the mission spends its rounds.

## 3. Drops

A WARDEN killed **by gunfire** can shed a magazine of the player's own calibre. Anything else — the
blade, a butt-stroke, a takedown, a fall — leaves the ammunition on the body, which is what stops a
melee run from farming rounds. The table lives on the archetype (`ammo_drop_type`,
`ammo_drop_rounds`, `ammo_drop_chance`):

| Archetype | Weapon it carries | Drops | Chance | Expected rounds per kill |
|---|---|---|---|---|
| SCOUT | Warden rifle | rifle mag, 30 | 30% | 9.0 |
| GUNNER | Warden heavy | rifle mag, 40 (heavy variant) | 20% | 8.0 |
| MARKSMAN | Warden marksman rifle | pistol mag, 12 (sidearm) | 25% | 3.0 |
| ID OFFICER | Warden rifle | rifle mag, 30 | 50% | 15.0 |

A drop lands under the body with an orange glint, a `30 RDS` tag for its first three seconds, and a
45-second life (`AmmoDrop.DEFAULT_LIFETIME`); it blinks for its last six seconds and then goes. A
cleared room therefore tidies itself instead of filling the deck with litter.

## 4. Butt-stroke

`GunMelee` (`scripts/combat/melee/gun_melee.gd`) gives both guns a close-range strike on the same
`melee` action the blade uses. It costs no ammunition, resolves on the animation's hit frame through
`CombatAnimation` (`melee_butt`), and is a short cone in front of the runner, nearest target first.

| Weapon | Clip | Damage (torso) | Stagger | Reach | Cone |
|---|---|---|---|---|---|
| QDC rifle | `KS_Rifle_Melee` | 27 | 34 | 1.85 m | 55° |
| BLANK SLATE pistol | `KS_Pistol_Melee` | 19 | 24 | 1.60 m | 65° |

Killshot's own clips are the ones the strike plays: the shared state machine does not name them, so
`CombatAnimation.visual_clips` plays the authored clip on the model's `AnimationPlayer` while the
tree is held, then hands back. A hit stops the world for 45 ms and kicks the camera exactly as the
blade's light swing does. Total cycle is 0.83 s of clip plus 0.12 s of recovery, so it is a panic and
stealth tool, not a damage rotation.

## 5. Why these numbers

- **A torso round costs 17 and a WARDEN needs 6–19 of them.** Scout 100 hp + 45 chest plate,
  marksman 85 + 30, officer 150 + 80, gunner 210 + 110. A chest hit eats the plate first and a low
  torso or limb hit skips it, so the range is real: 6 rounds for a scout hit low, 19 for a gunner
  through the plate.
- **The mission's health pool is ≈4,465 points.** 15 scouts (8 posted plus the 7 pressure units,
  which spawn as scouts), 5 gunners, 4 marksmen and the ID officer. At 17 per round that is
  **≈262 rifle rounds at 100% accuracy and ≈350 at 75%** — the number a competent run actually needs.
- **Placed magazines alone are not enough.** 90 rounds in hand plus 150 placed is 240 rounds: a run
  that never touches a drop runs dry during the extraction wave. That is the intended squeeze.
- **Drops are the difference.** The expected flow — 15 scouts × 0.30, 5 gunners × 0.20, the officer
  × 0.50 — is **≈190 rifle rounds**, bringing supply to ≈430 against ≈350 needed: about 20% of slack
  for a bad fight, with ≈84 pistol rounds and the butt-stroke behind it. Collect half the drops and
  the run is tight; collect none and it fails. Ammunition stays a thing the runner walks over and
  takes, without a competent run being stranded.
- **The cap is the scarcity.** 120 rounds is four magazines; the HUD reserve line (`x120`) is the
  pouch and the Saira `30` is the magazine, so "full" is visible before the next pickup refuses.
- **The butt-stroke is worth less than a burst.** A rifle burst (3 × 17) is 51 damage in 0.3 s; a
  butt-stroke is 27 in 0.83 s with a stagger, so it buys a stagger and a way out, not a kill. It has
  to be usable dry, so it is deliberately not a damage source a player would farm.

## 6. Where to look

| Piece | File |
|---|---|
| Reserve, caps and the pickup hand-off | `scripts/combat/weapon_inventory.gd`, `scripts/mission/mission_director.gd` |
| Pickup actor, TTL and mesh | `scripts/mission/magazine_pickup.gd`, `scenes/mission/pickup_magazine.tscn` |
| Placement data | `scripts/mission/ammo_plan.gd`, `scripts/mission/ammo_placement.gd`, `resources/mission/ammo_plan.tres` |
| Dropped magazines | `scripts/mission/ammo_drop.gd`, `scripts/ai/enemy_agent.gd` `_drop_magazine()` |
| Butt-stroke | `scripts/combat/melee/gun_melee.gd`, `scripts/combat/player_combat.gd` |
| Debug readout | `scripts/mission/mission_debug_panel.gd` (F3) |
| Proof | `tests/ammo_economy_test.tscn`, `scenes/levels/ammo_lab.tscn` |
