class_name Spring
extends RefCounted
## Damped spring on a Vector3: gives the gun weight (it lags, overshoots a
## little and settles) for recoil, look sway and landing.

var value := Vector3.ZERO
var velocity := Vector3.ZERO
var stiffness: float
var damping: float


func _init(p_stiffness: float, p_damping: float) -> void:
	stiffness = p_stiffness
	damping = p_damping


func step(delta: float, target := Vector3.ZERO) -> Vector3:
	# Small fixed steps keep stiff springs stable at low frame rates.
	var n := maxi(1, ceili(delta / 0.004))
	var h := delta / n
	for _i in n:
		velocity += ((target - value) * stiffness - velocity * damping) * h
		value += velocity * h
	return value
