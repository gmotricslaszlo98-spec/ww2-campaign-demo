extends CharacterBody3D
## First-person player: walk, sprint, crouch, jump and mouse look.
## Weapons arrive in Step 2; for now the rifle model is only held in view.

@export var walk_speed := 4.0
@export var sprint_speed := 6.5
@export var crouch_speed := 2.2
@export var jump_velocity := 4.2
@export var mouse_sensitivity := 0.0022
@export var stand_height := 1.8
@export var crouch_height := 1.1

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var shape: CollisionShape3D = $CollisionShape3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _height := 1.8


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_height = stand_height


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-85), deg_to_rad(85))
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	var crouching := Input.is_action_pressed("crouch")
	if Input.is_action_just_pressed("jump") and is_on_floor() and not crouching:
		velocity.y = jump_velocity

	var speed := walk_speed
	if crouching:
		speed = crouch_speed
	elif Input.is_action_pressed("sprint") and Input.is_action_pressed("move_forward"):
		speed = sprint_speed

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var accel := 12.0 if is_on_floor() else 3.0
	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(accel * delta, 0, 1))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(accel * delta, 0, 1))

	# Smooth crouch: shrink the capsule and lower the camera.
	var target := crouch_height if crouching else stand_height
	_height = lerpf(_height, target, clampf(10.0 * delta, 0, 1))
	var capsule := shape.shape as CapsuleShape3D
	capsule.height = _height
	shape.position.y = _height / 2.0
	head.position.y = _height - 0.15

	move_and_slide()
