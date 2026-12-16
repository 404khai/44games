## Builds the transition clips a crossfade cannot stand in for.
##
## A blend is an average: at the halfway point it is half of the walk and half of the air, which is a
## pose neither clip ever holds. On a gait-to-air handover that reads as the body folding in the
## middle of its stride, and on crouch-to-slide as the rig standing up on its way down. The standard
## answer is an authored clip: a short one-shot that starts on the outgoing pose, ends on the incoming
## one, and in between carries the weight the way the body actually would.
##
## This builds that clip from the poses the shipped library already has — no hand keying, which is
## what keeps it regenerable: it samples the two real clips, continues both under the blend, and adds
## a vertical arc on the hips that neither source has (the push-off of a takeoff, the drop of a slide).
## Rebuild it whenever the source clips change; it composes with the sword and gun work because it
## only reads.
##
## The output is a plain `Animation` with the same track paths as its sources, so it drops into the
## runner's library and the graph can name it like any other clip.
class_name AnimTransitionClips
extends RefCounted

## Frames the hips are lifted by, at the middle of the transition, per kind of handover.
const AIR_ENTRY_ARC := 0.055
const SLIDE_ENTRY_ARC := -0.145


## The hips track's bone, used to find the channel the arc is applied to.
const HIPS := "Hips"


static func build(library: AnimationLibrary, from_clip: StringName, to_clip: StringName, frames: int,
		from_at: float, to_at: float, arc := 0.0, ease_name := &"ease_out") -> Animation:
	var a := _anim(library, from_clip)
	var b := _anim(library, to_clip)
	if a == null or b == null:
		return null
	var curve: Curve = AnimTransitionPlan.curve(ease_name)
	var anim := Animation.new()
	anim.length = float(frames - 1) / 30.0
	anim.step = 1.0 / 30.0
	anim.loop_mode = Animation.LOOP_NONE
	var paths := _paths(a)
	var other := _paths(b)
	for p: String in other:
		if not paths.has(p):
			paths[p] = other[p]
	for path: String in paths:
		var kind: int = paths[path]
		var ta := _find(a, path, kind)
		var tb := _find(b, path, kind)
		var track := anim.add_track(kind)
		anim.track_set_path(track, NodePath(path))
		anim.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		for i in frames:
			var p := float(i) / float(maxi(frames - 1, 1))
			var w: float = curve.sample(p)
			# both sources keep moving at their own rate under the blend: averaging two stills freezes
			# the stride, which is the artefact this clip exists to remove
			var va: Variant = _value(a, ta, kind, from_at + float(i) / 30.0)
			var vb: Variant = _value(b, tb, kind, to_at + float(i) / 30.0)
			if va == null:
				va = vb
			if vb == null:
				vb = va
			var mixed: Variant = _mix(kind, va, vb, w)
			if arc != 0.0 and path.ends_with(":" + HIPS) and kind == Animation.TYPE_POSITION_3D:
				mixed = (mixed as Vector3) + Vector3(0.0, arc * sin(PI * p), 0.0)
			anim.track_insert_key(track, float(i) / 30.0, mixed)
	return anim


static func _anim(library: AnimationLibrary, clip: StringName) -> Animation:
	if not library.has_animation(clip):
		return null
	return library.get_animation(clip)


static func _paths(anim: Animation) -> Dictionary:
	var out := {}
	for i in anim.get_track_count():
		var kind := anim.track_get_type(i)
		if kind == Animation.TYPE_POSITION_3D or kind == Animation.TYPE_ROTATION_3D \
				or kind == Animation.TYPE_SCALE_3D:
			out[String(anim.track_get_path(i))] = kind
	return out


static func _find(anim: Animation, path: String, kind: int) -> int:
	for i in anim.get_track_count():
		if anim.track_get_type(i) == kind and String(anim.track_get_path(i)) == path:
			return i
	return -1


static func _value(anim: Animation, track: int, kind: int, t: float) -> Variant:
	if track < 0:
		return null
	var at := clampf(t, 0.0, anim.length)
	match kind:
		Animation.TYPE_POSITION_3D:
			return anim.position_track_interpolate(track, at)
		Animation.TYPE_ROTATION_3D:
			return anim.rotation_track_interpolate(track, at)
		Animation.TYPE_SCALE_3D:
			return anim.scale_track_interpolate(track, at)
	return null


static func _mix(kind: int, a: Variant, b: Variant, w: float) -> Variant:
	match kind:
		Animation.TYPE_ROTATION_3D:
			return (a as Quaternion).slerp(b as Quaternion, w)
		Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D:
			return (a as Vector3).lerp(b as Vector3, w)
	return a
