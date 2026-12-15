## The visor's cell: one battery behind both sensor modes and the scan pulse.
##
## This is the "cost" the brief asks for. Thermal costs 6 a second, night vision 4, a pulse costs a
## flat 25, and the cell refills at 7 a second once nothing has drawn on it for a moment. So the
## modes are not free, they cannot both run forever, and a runner who scans three times in a row has
## to put the visor away to get his charge back. The numbers are stated on the HUD.
class_name VisionPower
extends RefCounted

const CAPACITY := 100.0

var capacity := CAPACITY
var charge := CAPACITY
## Units per second while a mode is on.
var thermal_drain := 6.0
var night_drain := 4.0
## Units per second recovered, and the pause before recovery starts.
var regen := 7.0
var regen_delay := 1.1

var _idle := 0.0


func fraction() -> float:
	return clampf(charge / maxf(1.0, capacity), 0.0, 1.0)


func can_spend(amount: float) -> bool:
	return charge >= amount


## A flat cost (the pulse). False when the cell cannot pay it; nothing is deducted then.
func spend(amount: float) -> bool:
	if charge < amount:
		return false
	charge -= minf(amount, charge)
	_idle = 0.0
	return true


## A per-frame draw (a mode). If the cell empties, the mode is what has to end — the caller reads
## `empty()` and shuts the sensor down.
func drain(amount: float) -> void:
	charge = maxf(0.0, charge - maxf(0.0, amount))
	_idle = 0.0


func empty() -> bool:
	return charge <= 0.0


func tick(delta: float) -> void:
	_idle += delta
	if _idle < regen_delay:
		return
	charge = minf(capacity, charge + regen * delta)


## Enough for one more pulse, for the HUD's affordability state.
func can_afford(amount: float) -> bool:
	return charge >= amount
