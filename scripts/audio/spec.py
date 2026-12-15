"""The DROP audio catalogue and level discipline, as data.

Single source of truth for what the soundtrack contains. `build_audio.py` writes one file per
variant declared here, `measure_audio.py` checks the committed files against the family targets,
and `build_audio.py --manifest` emits the JSON the Godot audio manager reads at runtime.

Level discipline (documented in docs/audio-guide.md):
  * one-shots are peak-normalised (transients do not survive loudness normalisation) and must sit
    inside their family's LUFS window so variants stay consistent;
  * loops (music, ambience beds) are loudness-normalised, because a bed's job is to sit still;
  * nothing may exceed its family's true-peak ceiling.
"""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass(frozen=True)
class Family:
    label: str
    peak_dbtp: float          # ceiling for the file
    normalise: str            # "peak" | "lufs"
    target: float             # peak dBTP if peak, LUFS-I if lufs
    lufs_window: tuple[float, float] | None = None  # consistency gate for peak families
    note: str = ""
    ogg_quality: float = 6.0
    # Headroom kept under `peak_dbtp`. 0.15 dB covers 16-bit dither and Vorbis; a family of very
    # impulsive sounds (a twig snap, a bush push) needs more, because the inter-sample peak that
    # ffmpeg's oversampled meter sees sits up to a quarter of a decibel above ours.
    peak_margin: float = 0.15


FAMILIES: dict[str, Family] = {
    "weapons.shot": Family("Weapon shots", -1.0, "peak", -1.0, (-26.0, -8.0),
                           "the loudest transient in the mix; tail carries the space"),
    "weapons.foley": Family("Weapon foley", -3.0, "peak", -3.0, (-34.0, -10.0),
                            "reloads, bolts, dry fire, draw/holster"),
    "weapons.casing": Family("Casing tinkles", -5.0, "peak", -5.0, (-46.0, -16.0),
                             "dropped brass, decorative layer on concrete/metal"),
    "impacts.bullet": Family("Bullet impacts", -2.0, "peak", -2.0, (-34.0, -8.0), ""),
    "impacts.ricochet": Family("Ricochets", -2.5, "peak", -2.5, (-34.0, -8.0), ""),
    "impacts.whizzby": Family("Near-miss whizzbys", -2.0, "peak", -2.0, (-34.0, -8.0),
                              "doppler drop past the ear"),
    "impacts.sword": Family("Sword impacts", -2.0, "peak", -2.0, (-32.0, -6.0),
                            "blade on armour, concrete, parry"),
    "footsteps.player": Family("Player footsteps", -6.0, "peak", -6.0, (-46.0, -16.0), ""),
    "footsteps.enemy": Family("Enemy footsteps", -8.0, "peak", -8.0, (-50.0, -18.0),
                              "enemies sit under the player"),
    "contact": Family("Vegetation contact", -8.0, "peak", -8.0, (-52.0, -14.0),
                      "a body pushing through foliage: bush, branch, cape and grass brush",
                      peak_margin=0.4),
    "movement": Family("Jumps and landings", -3.0, "peak", -3.0, (-34.0, -8.0), ""),
    "takedown": Family("Takedowns", -2.0, "peak", -2.0, (-34.0, -8.0), ""),
    "ambience.loop": Family("Ambience beds", -6.0, "lufs", -28.0, None,
                            "loop length is a multiple of the bed period", ogg_quality=5.0),
    "ambience.oneshot": Family("Ambience one-shots", -6.0, "peak", -6.0, (-50.0, -12.0), ""),
    "ui": Family("UI and cinematics", -4.0, "peak", -4.0, (-36.0, -8.0), ""),
    "tech": Family("Tech devices", -3.0, "peak", -3.0, (-34.0, -8.0), ""),
    "music": Family("Music beds", -1.0, "lufs", -16.0, None,
                    "stems cross-fade against each other, so they share a loudness",
                    ogg_quality=7.0),
}

# Mixer. Bus volumes are the static balance; per-event `gain_db` trims the rest.
BUSES: dict[str, dict] = {
    "Master": {"volume_db": 0.0, "send": ""},
    "music": {"volume_db": -6.0, "send": "Master"},
    "sfx": {"volume_db": -1.0, "send": "Master"},
    "ambience": {"volume_db": -6.0, "send": "Master"},
    "ui": {"volume_db": -3.0, "send": "Master"},
    "voice": {"volume_db": 0.0, "send": "Master"},
    "sfx_occluded_1": {"volume_db": -2.0, "send": "sfx"},
    "sfx_occluded_2": {"volume_db": -5.0, "send": "sfx"},
    "sfx_occluded_3": {"volume_db": -8.0, "send": "sfx"},
}

MUSIC_TEMPOS = {"menu": 72.0, "explore": 84.0, "combat": 84.0}
MUSIC_BARS = {"menu": 16, "explore": 16, "combat": 16}


def bars_to_seconds(bpm: float, bars: int, beats_per_bar: int = 4) -> float:
    return bars * beats_per_bar * 60.0 / bpm


def _ev(family: str, path: str, variants: int, *, bus: str = "sfx", gain_db: float = 0.0,
        pitch: tuple[float, float] = (1.0, 1.0), spatial: bool = True, max_distance: float = 60.0,
        unit_size: float = 4.0, loop: bool = False, ext: str = "wav", note: str = "",
        attenuate_db: float = 0.0) -> dict:
    return {
        "family": family, "path": path, "variants": variants, "bus": bus, "gain_db": gain_db,
        "pitch": list(pitch), "spatial": spatial, "max_distance": max_distance,
        "unit_size": unit_size, "loop": loop, "ext": ext, "note": note,
        "attenuation_db": attenuate_db,
    }


EVENTS: dict[str, dict] = {}


def _add(name: str, **kw) -> None:
    if name in EVENTS:
        raise KeyError(f"duplicate event {name}")
    EVENTS[name] = _ev(**kw)


# ---------------------------------------------------------------------------------------------
# 1. Weapons
# ---------------------------------------------------------------------------------------------

@dataclass(frozen=True)
class Weapon:
    id: str
    label: str
    shots: int = 3
    max_distance: float = 110.0
    unit_size: float = 7.0
    gain_db: float = 0.0     # presence in the mix, on top of the family peak target


WEAPONS: tuple[Weapon, ...] = (
    Weapon("pistol", "PISTOL // BLANK SLATE V11", shots=3, max_distance=90.0, unit_size=6.0),
    Weapon("rifle", "RIFLE // QDC LONGARM", shots=3, max_distance=130.0, unit_size=8.0,
           gain_db=-1.0),
    Weapon("enemy_rifle", "WARDEN RIFLE", shots=2, max_distance=110.0, unit_size=7.0,
           gain_db=-1.5),
    Weapon("enemy_heavy", "WARDEN HEAVY", shots=2, max_distance=120.0, unit_size=8.0),
    Weapon("enemy_marksman", "WARDEN MARKSMAN", shots=2, max_distance=160.0, unit_size=9.0,
           gain_db=-2.0),
)

for _w in WEAPONS:
    _p = f"weapons/{_w.id}"
    _add(f"weapon.{_w.id}.fire", family="weapons.shot", path=f"{_p}_fire", variants=_w.shots,
         gain_db=_w.gain_db, pitch=(0.96, 1.04), max_distance=_w.max_distance,
         unit_size=_w.unit_size)
    _add(f"weapon.{_w.id}.fire_distant", family="weapons.shot", path=f"{_p}_fire_distant",
         variants=1, gain_db=-7.0 + _w.gain_db, pitch=(0.95, 1.02), max_distance=260.0, unit_size=14.0,
         note="reverb-drenched tail for shooters outside the player's room")
    _add(f"weapon.{_w.id}.mag_out", family="weapons.foley", path=f"{_p}_mag_out", variants=1,
         gain_db=-2.0, pitch=(0.97, 1.03), max_distance=22.0, unit_size=2.0)
    _add(f"weapon.{_w.id}.mag_in", family="weapons.foley", path=f"{_p}_mag_in", variants=1,
         gain_db=-2.0, pitch=(0.97, 1.03), max_distance=22.0, unit_size=2.0)
    _add(f"weapon.{_w.id}.bolt", family="weapons.foley", path=f"{_p}_bolt", variants=2,
         gain_db=-2.0, pitch=(0.97, 1.03), max_distance=22.0, unit_size=2.0)
    _add(f"weapon.{_w.id}.dry", family="weapons.foley", path=f"{_p}_dry", variants=1,
         gain_db=-3.0, pitch=(0.98, 1.02), max_distance=20.0, unit_size=2.0)
    _add(f"weapon.{_w.id}.draw", family="weapons.foley", path=f"{_p}_draw", variants=1,
         gain_db=-3.0, pitch=(0.98, 1.02), max_distance=20.0, unit_size=2.0)
    _add(f"weapon.{_w.id}.holster", family="weapons.foley", path=f"{_p}_holster", variants=1,
         gain_db=-4.0, pitch=(0.98, 1.02), max_distance=20.0, unit_size=2.0)
    _add(f"weapon.{_w.id}.shell", family="weapons.casing", path=f"{_p}_shell", variants=2,
         gain_db=-4.0, pitch=(0.92, 1.10), max_distance=14.0, unit_size=1.5,
         note="casing on concrete; ground tinkle for VFX to trigger")

_add("weapon.sword.draw", family="weapons.foley", path="weapons/sword_draw", variants=2,
     gain_db=-3.0, pitch=(0.97, 1.03), max_distance=18.0, unit_size=2.0)
_add("weapon.sword.sheathe", family="weapons.foley", path="weapons/sword_sheathe", variants=1,
     gain_db=-4.0, pitch=(0.97, 1.03), max_distance=18.0, unit_size=2.0)
_add("weapon.sword.swoosh", family="impacts.sword", path="weapons/sword_swoosh", variants=3,
     gain_db=-3.0, pitch=(0.94, 1.06), max_distance=26.0, unit_size=3.0)
_add("weapon.sword.loop_guard", family="impacts.sword", path="weapons/sword_guard", variants=1,
     gain_db=-6.0, pitch=(1.0, 1.0), max_distance=8.0, unit_size=1.0)

# ---------------------------------------------------------------------------------------------
# 2. Impacts, bodies, footsteps
# ---------------------------------------------------------------------------------------------

for _surface, _n in (("metal", 3), ("concrete", 3), ("glass", 3), ("water", 2), ("foliage", 2),
                     ("body", 3)):
    _add(f"impact.{_surface}", family="impacts.bullet", path=f"impacts/impact_{_surface}",
         variants=_n, gain_db=-1.0, pitch=(0.9, 1.1), max_distance=45.0, unit_size=3.0)

_add("impact.ricochet", family="impacts.ricochet", path="impacts/ricochet", variants=3,
     gain_db=-1.0, pitch=(0.9, 1.12), max_distance=55.0, unit_size=4.0)
_add("impact.whizzby", family="impacts.whizzby", path="impacts/whizzby", variants=3,
     gain_db=-2.0, pitch=(0.92, 1.08), max_distance=30.0, unit_size=2.5)

_add("sword.armour", family="impacts.sword", path="impacts/sword_armour", variants=2,
     gain_db=-1.0, pitch=(0.95, 1.05), max_distance=35.0, unit_size=3.0)
_add("sword.concrete", family="impacts.sword", path="impacts/sword_concrete", variants=2,
     gain_db=-1.0, pitch=(0.95, 1.05), max_distance=35.0, unit_size=3.0)
_add("sword.parry", family="impacts.sword", path="impacts/sword_parry", variants=2,
     gain_db=0.0, pitch=(0.97, 1.03), max_distance=45.0, unit_size=4.0)

PLAYER_RUNNERS = ("killshot", "sentinel")
FOOT_SURFACES = ("concrete", "metal", "soil")
# Vegetation surfaces (docs/vegetation-interaction.md). `grass` and `leaf` are tall cover the player
# walks *through*; `gravel`, `water` and `mud` are ground the island paints but the old resolver
# could only call "soil". Enemy sets stay to the three the WARDENs actually patrol in.
VEG_SURFACES = ("grass", "leaf", "gravel", "water", "mud")
ENEMY_VEG_SURFACES = ("grass", "leaf", "mud")
for _runner in PLAYER_RUNNERS:
    for _surface in FOOT_SURFACES:
        _add(f"footstep.{_runner}.{_surface}", family="footsteps.player",
             path=f"footsteps/{_runner}_{_surface}", variants=3,
             gain_db=0.0 if _runner == "killshot" else -3.0,
             pitch=(0.94, 1.06), max_distance=18.0, unit_size=1.6)
    for _surface in VEG_SURFACES:
        _add(f"footstep.{_runner}.{_surface}", family="footsteps.player",
             path=f"footsteps/{_runner}_{_surface}", variants=3,
             gain_db=(-1.5 if _surface in ("grass", "leaf") else 0.0)
                     + (0.0 if _runner == "killshot" else -3.0),
             pitch=(0.93, 1.07), max_distance=18.0, unit_size=1.6,
             note="vegetation swallows the step, so it carries less than concrete")

ENEMY_ARCHETYPES = ("scout", "gunner", "marksman", "officer")
for _arch in ENEMY_ARCHETYPES:
    for _surface in FOOT_SURFACES:
        _add(f"footstep.{_arch}.{_surface}", family="footsteps.enemy",
             path=f"footsteps/enemy_{_arch}_{_surface}", variants=2,
             gain_db={"scout": -4.0, "gunner": -2.0, "marksman": -3.0, "officer": -1.0}[_arch],
             pitch=(0.94, 1.06), max_distance=22.0, unit_size=1.8)
    for _surface in ENEMY_VEG_SURFACES:
        _add(f"footstep.{_arch}.{_surface}", family="footsteps.enemy",
             path=f"footsteps/enemy_{_arch}_{_surface}", variants=2,
             gain_db={"scout": -5.0, "gunner": -3.0, "marksman": -4.0, "officer": -2.0}[_arch],
             pitch=(0.92, 1.08), max_distance=22.0, unit_size=1.8)

for _runner in PLAYER_RUNNERS:
    _add(f"movement.{_runner}.jump", family="movement", path=f"movement/{_runner}_jump",
         variants=1, gain_db=-2.0, pitch=(0.96, 1.04), max_distance=20.0, unit_size=2.0)
    _add(f"movement.{_runner}.land", family="movement", path=f"movement/{_runner}_land",
         variants=2, gain_db=-1.0, pitch=(0.94, 1.06), max_distance=24.0, unit_size=2.5)
_add("movement.player.land_hard", family="movement", path="movement/player_land_hard", variants=2,
     gain_db=0.0, pitch=(0.92, 1.05), max_distance=30.0, unit_size=3.0,
     note="high fall speed; Killshot and Sentinel share this one")
for _arch in ENEMY_ARCHETYPES:
    _add(f"movement.{_arch}.land", family="movement", path=f"movement/enemy_{_arch}_land",
         variants=1, gain_db=-3.0, pitch=(0.94, 1.06), max_distance=24.0, unit_size=2.5)

_add("takedown.drop", family="takedown", path="takedown/body_drop", variants=2, gain_db=-1.0,
     pitch=(0.94, 1.06), max_distance=30.0, unit_size=3.0)
_add("takedown.impact", family="takedown", path="takedown/takedown_impact", variants=2, gain_db=0.0,
     pitch=(0.94, 1.06), max_distance=26.0, unit_size=2.5)

# ---------------------------------------------------------------------------------------------
# 2b. Vegetation contact: what foliage does when a body leans on it
#
# These are the sounds a mover makes *because* it is inside a bush or a stand of grass, as opposed
# to the footfalls above which are the ground under the boot. VegetationMovers picks them by cover
# kind and by speed, so a sprint through reeds is a different event from a crouched creep.
# ---------------------------------------------------------------------------------------------

_add("contact.grass_brush", family="contact", path="contact/grass_brush", variants=3,
     gain_db=-2.0, pitch=(0.92, 1.08), max_distance=14.0, unit_size=1.4,
     note="a cape or coat dragging through tall grass; the long loop-like swish")
_add("contact.bush_light", family="contact", path="contact/bush_light", variants=3,
     gain_db=-2.0, pitch=(0.9, 1.1), max_distance=16.0, unit_size=1.6,
     note="shoulder into a shrub at a walk")
_add("contact.bush_heavy", family="contact", path="contact/bush_heavy", variants=3,
     gain_db=-1.0, pitch=(0.9, 1.1), max_distance=20.0, unit_size=2.0,
     note="sprint through a shrub: leaves, twigs, the whole branch moving")
_add("contact.branch", family="contact", path="contact/branch", variants=2,
     gain_db=-3.0, pitch=(0.94, 1.06), max_distance=20.0, unit_size=2.2,
     note="a low branch taking a body and springing back")
_add("contact.twig_snap", family="contact", path="contact/twig_snap", variants=3,
     gain_db=-4.0, pitch=(0.92, 1.08), max_distance=14.0, unit_size=1.4,
     note="one dead twig going under a boot, layered occasionally on leaf litter")
_add("movement.land_vegetation", family="movement", path="movement/land_vegetation", variants=3,
     gain_db=-1.0, pitch=(0.93, 1.07), max_distance=26.0, unit_size=2.6,
     note="an arrival into foliage: soft body impact, then the stand shedding it")

# ---------------------------------------------------------------------------------------------
# 3. Ambience
# ---------------------------------------------------------------------------------------------

AMBIENCE_LOOPS = {
    "island.wind": dict(path="ambience/island_wind_loop", seconds=60.0),
    "island.surf": dict(path="ambience/island_surf_loop", seconds=48.0),
    "island.rain": dict(path="ambience/island_rain_loop", seconds=36.0),
    "facility.hvac": dict(path="ambience/facility_hvac_loop", seconds=30.0),
    "facility.buzz": dict(path="ambience/facility_buzz_loop", seconds=24.0),
    "facility.machinery": dict(path="ambience/facility_machinery_loop", seconds=36.0),
    "dropship.engine": dict(path="ambience/dropship_engine_loop", seconds=12.0),
    "freefall.wind": dict(path="ambience/freefall_wind_loop", seconds=12.0),
}
for _name, _cfg in AMBIENCE_LOOPS.items():
    _add(f"ambience.{_name}", family="ambience.loop", path=_cfg["path"], variants=1,
         bus="ambience", gain_db=0.0, spatial=False, loop=True, ext="ogg")

for _i in range(4):
    _add(f"ambience.island.rustle_{_i + 1}", family="ambience.oneshot",
         path=f"ambience/island_rustle_{_i + 1:02d}", variants=1, bus="ambience", gain_db=-5.0,
         pitch=(0.9, 1.1), max_distance=26.0, unit_size=4.0)
for _i in range(3):
    _add(f"ambience.island.gust_{_i + 1}", family="ambience.oneshot",
         path=f"ambience/island_gust_{_i + 1:02d}", variants=1, bus="ambience", gain_db=-6.0,
         pitch=(0.95, 1.05), max_distance=60.0, unit_size=10.0)
for _i in range(2):
    _add(f"ambience.island.rain_hit_{_i + 1}", family="ambience.oneshot",
         path=f"ambience/island_rain_hit_{_i + 1:02d}", variants=1, bus="ambience", gain_db=-12.0,
         pitch=(0.9, 1.1), max_distance=18.0, unit_size=3.0)
for _i in range(4):
    _add(f"ambience.facility.drip_{_i + 1}", family="ambience.oneshot",
         path=f"ambience/facility_drip_{_i + 1:02d}", variants=1, bus="ambience", gain_db=-4.0,
         pitch=(0.92, 1.08), max_distance=30.0, unit_size=3.0)
for _i in range(3):
    _add(f"ambience.facility.moan_{_i + 1}", family="ambience.oneshot",
         path=f"ambience/facility_moan_{_i + 1:02d}", variants=1, bus="ambience", gain_db=-6.0,
         pitch=(0.95, 1.05), max_distance=48.0, unit_size=6.0)
for _i in range(2):
    _add(f"ambience.facility.rumble_{_i + 1}", family="ambience.oneshot",
         path=f"ambience/facility_rumble_{_i + 1:02d}", variants=1, bus="ambience", gain_db=-8.0,
         pitch=(0.9, 1.1), max_distance=70.0, unit_size=12.0)

# ---------------------------------------------------------------------------------------------
# 4. UI and cinematics
# ---------------------------------------------------------------------------------------------

_UI = {
    "ui.move": ("ui/ui_move", 2, -6.0, (0.98, 1.02)),
    "ui.back": ("ui/ui_back", 1, -4.0, (1.0, 1.0)),
    "ui.confirm": ("ui/ui_confirm", 1, -3.0, (1.0, 1.0)),
    "ui.objective": ("ui/ui_objective", 1, -2.0, (1.0, 1.0)),
    "ui.pickup": ("ui/ui_pickup", 1, -3.0, (0.99, 1.01)),
    "ui.chip": ("ui/ui_chip", 1, -1.0, (1.0, 1.0)),
    "ui.clearance_granted": ("ui/ui_clearance_granted", 1, 0.0, (1.0, 1.0)),
    "ui.clearance_denied": ("ui/ui_clearance_denied", 1, 0.0, (1.0, 1.0)),
    "ui.checkpoint": ("ui/ui_checkpoint", 1, -2.0, (1.0, 1.0)),
    "ui.damage": ("ui/ui_damage", 2, -2.0, (0.96, 1.04)),
    "ui.extraction_tick": ("ui/ui_extraction_tick", 1, -4.0, (1.0, 1.0)),
    "ui.countdown": ("ui/ui_countdown", 1, -1.0, (1.0, 1.0)),
    "ui.mission_complete": ("ui/ui_mission_complete", 1, 0.0, (1.0, 1.0)),
    "ui.mission_fail": ("ui/ui_mission_fail", 1, 0.0, (1.0, 1.0)),
}
for _name, (_path, _n, _gain, _pitch) in _UI.items():
    _add(_name, family="ui", path=_path, variants=_n, bus="ui", gain_db=_gain, pitch=_pitch,
         spatial=False)

_add("ui.heartbeat", family="ui", path="ui/ui_heartbeat_loop", variants=1, bus="sfx",
     gain_db=-2.0, spatial=False, loop=True)

# ---------------------------------------------------------------------------------------------
# 5. Music
# ---------------------------------------------------------------------------------------------

MUSIC = {
    "menu": dict(path="music/music_menu", bpm=MUSIC_TEMPOS["menu"], bars=MUSIC_BARS["menu"],
                 note="menu theme: slow harmonic pad, FM bell motif, sub pulse"),
    "explore": dict(path="music/music_explore_bed", bpm=MUSIC_TEMPOS["explore"],
                    bars=MUSIC_BARS["explore"],
                    note="exploration bed: industrial percussion, drone bass, sparse motif"),
    "combat": dict(path="music/music_combat_layer", bpm=MUSIC_TEMPOS["combat"],
                   bars=MUSIC_BARS["combat"],
                   note="combat layer: same grid as the bed, 16th pulse and dissonant stabs"),
}
for _name, _cfg in MUSIC.items():
    _cfg["seconds"] = bars_to_seconds(_cfg["bpm"], _cfg["bars"])
for _name, _cfg in MUSIC.items():
    _add(f"music.{_name}", family="music", path=_cfg["path"], variants=1, bus="music",
         gain_db=0.0, spatial=False, loop=True, ext="ogg")


def family_of(name: str) -> Family:
    return FAMILIES[EVENTS[name]["family"]]


def files_for(name: str) -> list[str]:
    e = EVENTS[name]
    if e["variants"] == 1:
        return [f"{e['path']}.{e['ext']}"]
    return [f"{e['path']}_{i + 1:02d}.{e['ext']}" for i in range(e["variants"])]


def total_variants() -> int:
    return sum(e["variants"] for e in EVENTS.values())


def summary() -> dict:
    by_family: dict[str, int] = {}
    by_bus: dict[str, int] = {}
    for e in EVENTS.values():
        by_family[e["family"]] = by_family.get(e["family"], 0) + e["variants"]
        by_bus[e["bus"]] = by_bus.get(e["bus"], 0) + e["variants"]
    return {"events": len(EVENTS), "files": total_variants(), "by_family": by_family,
            "by_bus": by_bus}

# ---------------------------------------------------------------------------------------------
# 10. Tech devices
# ---------------------------------------------------------------------------------------------
# The Neuromancer's gadgets. The tendril lash is the loudest: a wind-up whine, the launch, the
# discharge, a dead wire on a wall, the winch reeling in and the solenoid failing to fire.

_add("tech.tendril.whine", family="tech", path="tech/tendril_whine", variants=1, gain_db=-1.0,
     max_distance=26.0, unit_size=2.0)
_add("tech.tendril.fire", family="tech", path="tech/tendril_fire", variants=2, gain_db=0.0,
     max_distance=34.0, unit_size=3.0)
_add("tech.tendril.crackle", family="tech", path="tech/tendril_crackle", variants=3, gain_db=0.5,
     max_distance=44.0, unit_size=4.0)
_add("tech.tendril.ground", family="tech", path="tech/tendril_ground", variants=2, gain_db=-2.0,
     max_distance=26.0, unit_size=2.0)
_add("tech.tendril.retract", family="tech", path="tech/tendril_retract", variants=1, gain_db=-3.0,
     max_distance=22.0, unit_size=2.0)
_add("tech.tendril.dry", family="tech", path="tech/tendril_dry", variants=1, gain_db=-2.0,
     max_distance=20.0, unit_size=1.8)
