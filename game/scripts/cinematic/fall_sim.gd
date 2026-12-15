## The dive's own physics: a head-down freefall with drag, steering and an air-brake flare.
##
## It is deliberately a small, deterministic model of its own rather than the character controller's
## gravity, because the opening needs three things the ground controller must never do: a 78 m/s
## terminal speed, steering that changes the fall's heading and steepness instead of walking, and a
## flare whose whole point is that the player chooses when to spend it. Every number here is a
## game number, not a simulation one — they are tuned so the dive reads fast and the flare reads
## like a parachute opening.
class_name FallSim
extends RefCounted

## Straight-line acceleration a head-down body pulls, as a multiple of g: the suit is dense and the
## pose is the fastest one there is.
const PULL := 2.0
const GRAVITY := 9.81
const TERMINAL_SHALLOW := 46.0
const TERMINAL_STEEP := 78.0
const TERMINAL_SHALLOW_DEG := 30.0
const TERMINAL_STEEP_DEG := 88.0
## Air brakes: the flare drops the fall to this speed and holds it there while it is held.
const FLARE_SPEED := 18.0
const FLARE_BRAKE := 56.0
## What the HUD shows the suit pulling down to while the brake is held.
const FLARE_TERMINAL_FACTOR := 0.28
const STEEP_MIN_DEG := 24.0
const STEEP_MAX_DEG := 88.0
const YAW_RATE := 58.0
const STEEP_RATE := 36.0

var position := Vector3.ZERO
## Speed along the dive direction, m/s.
var speed := 0.0
## Heading in radians: the direction the runner travels over the ground.
var yaw := 0.0
## Dive angle below the horizon, radians. 88 degrees is straight down.
var steep := deg_to_rad(52.0)
var flared := false
var elapsed := 0.0

var _flared_since := -1.0


func direction() -> Vector3:
	var horizontal := cos(steep)
	return Vector3(sin(yaw) * horizontal, -sin(steep), cos(yaw) * horizontal)


## Speed the body converges on at the current steepness and air-brake state.
func target_speed() -> float:
	var terminal := lerpf(TERMINAL_SHALLOW, TERMINAL_STEEP,
			smoothstep(TERMINAL_SHALLOW_DEG, TERMINAL_STEEP_DEG, rad_to_deg(steep)))
	if flared:
		return terminal * FLARE_TERMINAL_FACTOR
	return terminal


## `steer` is (yaw intent, steepness intent): +x turns right, +y dives steeper.
func step(delta: float, steer := Vector2.ZERO) -> void:
	elapsed += delta
	yaw = wrapf(yaw + steer.x * deg_to_rad(YAW_RATE) * delta, -PI, PI)
	steep = clampf(steep + steer.y * deg_to_rad(STEEP_RATE) * delta,
			deg_to_rad(STEEP_MIN_DEG), deg_to_rad(STEEP_MAX_DEG))
	var target := target_speed()
	if flared:
		# The brake is a flare, not a canopy: it bleeds speed hard and then holds a fast descent.
		speed = maxf(speed - FLARE_BRAKE * delta, FLARE_SPEED)
	else:
		speed = minf(speed + GRAVITY * sin(steep) * PULL * delta, target)
	position += direction() * speed * delta


func flare() -> bool:
	if flared or speed <= FLARE_SPEED:
		return false
	flared = true
	_flared_since = elapsed
	return true


## Vertical speed, which is what altitude and impact care about.
func fall_speed() -> float:
	return speed * sin(steep)


## What the impact would be from here if nothing changed. Used by the HUD's flare prompt and by
## the smoke suite to prove the flare changes the landing.
func predict_impact(ground_y: float, with_flare: bool) -> float:
	var probe := FallSim.new()
	probe.position = position
	probe.speed = speed
	probe.yaw = yaw
	probe.steep = steep
	probe.flared = flared
	var guard := 0
	while probe.position.y > ground_y and guard < 6000:
		probe.step(1.0 / 60.0)
		if with_flare and probe.position.y < ground_y + 30.0:
			probe.flare()
		guard += 1
	return maxf(probe.fall_speed(), 0.0)


func reset(at: Vector3, heading: float, steepness_deg := 52.0) -> void:
	position = at
	yaw = heading
	steep = deg_to_rad(steepness_deg)
	speed = 0.0
	flared = false
	elapsed = 0.0
	_flared_since = -1.0
