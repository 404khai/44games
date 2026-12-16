## The optical frame of a weapon that is already in someone's hand.
##
## A weapon model built for a sight picture carries two empties, `Sight_Rear` and `Sight_Front`: the
## rear aperture/optic the shooter looks through and the front element it is aligned with (front
## post, front blade, or the front element of a screen optic). This class reads them back and answers
## the three questions the aim camera needs:
##
##   [b]where is the eye?[/b] the point on the sight line `eye_relief` behind the rear element,
##   [b]which way is the weapon pointing?[/b] rear to front, which is the optical axis the round
##   follows, and
##   [b]how far off is the sight picture?[/b] the angle between that axis and whatever the player's
##   look direction is, which is what the aim camera is allowed to correct and the smoke suite
##   measures.
##
## A model without both markers (the WARDEN carbines, the melee weapons) has no sight picture; the
## camera keeps the shoulder framing and nothing else changes.
class_name WeaponSights
extends RefCounted

const REAR := &"Sight_Rear"
const FRONT := &"Sight_Front"

var rear: Node3D
var front: Node3D
var model: Node3D


static func find(weapon: Node3D) -> WeaponSights:
	var out := WeaponSights.new()
	if weapon == null or not is_instance_valid(weapon):
		return out
	out.model = weapon
	out.rear = weapon.find_child(String(REAR), true, false) as Node3D
	out.front = weapon.find_child(String(FRONT), true, false) as Node3D
	return out


func valid() -> bool:
	## A weapon being swapped or torn down has its markers detached for a frame, and reading a
	## global transform off a node that is not in the tree is an engine error every frame it lasts.
	return rear != null and front != null and is_instance_valid(rear) and is_instance_valid(front) \
			and rear.is_inside_tree() and front.is_inside_tree() \
			and (front.global_position - rear.global_position).length() > 0.05


## The optical axis: from the rear element through the front one.
func axis() -> Vector3:
	if not valid():
		return Vector3.ZERO
	return (front.global_position - rear.global_position).normalized()


func rear_point() -> Vector3:
	return rear.global_position if valid() else Vector3.ZERO


func front_point() -> Vector3:
	return front.global_position if valid() else Vector3.ZERO


## Sight radius, metres between the two elements.
func radius() -> float:
	return (front.global_position - rear.global_position).length() if valid() else 0.0


## Where the shooter's eye has to be to see the sights aligned: on the axis, `relief` behind the
## rear element.
func eye_point(relief: float) -> Vector3:
	if not valid():
		return Vector3.ZERO
	return rear.global_position - axis() * relief


## Yaw of the optical axis in the controller's convention (forward is -Z).
func yaw() -> float:
	var a := axis()
	return atan2(-a.x, -a.z)


## Pitch of the optical axis, positive up.
func pitch() -> float:
	return asin(clampf(axis().y, -1.0, 1.0))


## Angle between the optical axis and a look direction, in degrees. This is the number the aim
## camera drives down: at zero the crosshair, the sights and the bore all agree.
func error_against(look: Vector3) -> float:
	if not valid() or look.length() < 0.001:
		return 0.0
	return rad_to_deg(axis().angle_to(look.normalized()))
