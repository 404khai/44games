## One weapon's data: how it fires, how hard it hits, how it kicks, how it reloads, how it moves.
## Guns and the blade share this resource so the state machines and the animation layer can treat
## a swap, a reload and a swing the same way.
class_name WeaponDefinition
extends Resource

enum Kind { GUN, BLADE }
enum FireMode { SINGLE, BURST, AUTO }

@export var id: StringName = &""
@export var display_name := ""
@export var kind := Kind.GUN
@export var fire_mode := FireMode.AUTO
@export var model_scene: PackedScene
## Scale applied to the weapon model when it is mounted in the hand.
@export var model_scale := 1.0
@export_group("Ballistics")
@export var damage := 18.0
@export var stagger := 8.0
@export var rpm := 600.0
@export var burst_count := 3
@export var burst_rpm := 900.0
## Metres per second; 0 fires a hitscan round.
@export var projectile_speed := 0.0
@export var range_m := 140.0
@export var falloff_start := 28.0
@export var falloff_end := 70.0
@export var falloff_minimum := 0.6
@export_group("Spread (degrees)")
@export var hip_spread := 2.4
@export var ads_spread := 0.25
@export var moving_spread := 2.6
@export var bloom_per_shot := 0.45
@export var max_bloom := 2.6
@export var bloom_settle := 5.0
@export_group("Recoil")
## Camera kick per shot, in degrees: pitch climbs, yaw is randomised within its band.
@export var recoil_pitch := 0.55
@export var recoil_yaw := 0.22
@export var recoil_recovery := 7.0
@export var view_kick := 0.02
@export_group("Ammo")
@export var magazine_size := 12
@export var reserve_start := 72
@export var reserve_max := 180
@export var reload_time := 1.25
@export var reload_empty_time := 1.75
@export var ammo_type: StringName = &"light"
@export_group("Handling")
@export var ads_time := 0.16
## Metres behind the rear sight the player's eye sits when aiming down this weapon. A screen optic is
## looked through from further back than a notch and post; 0 means "whatever the camera's default is".
@export var sight_relief := 0.0
@export var swap_time := 0.42
@export_group("Blade")
@export var light_damage := 26.0
@export var heavy_damage := 48.0
@export var light_stagger := 22.0
@export var heavy_stagger := 42.0
@export var reach := 2.2
@export var cone_degrees := 75.0
@export var max_targets := 2
@export var parry_window := 0.22
@export var guard_absorb := 0.8
@export var finisher_damage := 120.0
@export_group("Butt-stroke")
## A gun's close-range strike: the rifle butt or the pistol whip. It costs no ammunition, so it is
## the answer to an empty magazine or a WARDEN inside the muzzle.
@export var butt_damage := 24.0
@export var butt_stagger := 30.0
@export var butt_reach := 1.75
@export var butt_cone_degrees := 60.0
@export var butt_max_targets := 1
## Authored clip for the strike (the character's own animation set).
@export var butt_clip: StringName = &""


func shot_interval() -> float:
	return 60.0 / maxf(rpm, 1.0)


func burst_interval() -> float:
	return 60.0 / maxf(burst_rpm, 1.0)


func is_blade() -> bool:
	return kind == Kind.BLADE
