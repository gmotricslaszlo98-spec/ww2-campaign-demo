extends CharacterBody3D
## First-person player: walk, sprint, crouch, jump, mouse look and the camera's
## share of weapon recoil. The weapons themselves are in weapon_holder.gd.

@export var walk_speed := 4.0
@export var sprint_speed := 6.5
@export var crouch_speed := 2.2
@export var aim_speed := 2.4
@export var jump_velocity := 4.2
@export var mouse_sensitivity := 0.0022
@export var stand_height := 1.8
@export var crouch_height := 1.1
## Share of the recoil that settles back by itself; the rest is yours to pull down.
@export var recoil_return := 0.65

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var shape: CollisionShape3D = $CollisionShape3D
@onready var weapons: Node3D = $Head/Camera3D/WeaponHolder

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var is_sprinting := false
var is_crouching := false
## Set by the weapons: slower mouse and walking while aiming (0 to 1).
var look_scale := 1.0
var aim_slowdown := 0.0
## False while Esc has freed the mouse.
var has_control := true
## True from the click that recaptures the mouse until it is released, so that
## click doesn't fire.
var capturing_click := false

var _height := 1.8
var _recoil_todo := Vector2.ZERO    # climb still to be applied (radians)
var _recoil_back := Vector2.ZERO    # climb that will settle back


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_height = stand_height


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: Vector2 = -event.relative * mouse_sensitivity * look_scale
		# Pulling the mouse down against the recoil uses up what would settle back.
		if turn.y < 0.0:
			_recoil_back.x = maxf(_recoil_back.x + turn.y, 0.0)
		_turn_view(turn.y, turn.x)
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		has_control = false
	elif event is InputEventMouseButton:
		if event.pressed and not has_control:
			has_control = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			capturing_click = true
		elif not event.pressed:
			capturing_click = false


## Kicks the view up and sideways (degrees).
func add_recoil(up: float, side: float) -> void:
	_recoil_todo += Vector2(deg_to_rad(up), deg_to_rad(side))


func _process(delta: float) -> void:
	var now := _recoil_todo * (1.0 - exp(-delta * 28.0))
	_recoil_todo -= now
	_recoil_back += now * recoil_return
	var back := Vector2.ZERO
	if _recoil_todo.length() < 0.002:
		back = _recoil_back * (1.0 - exp(-delta * 7.0))
		_recoil_back -= back
	_turn_view(now.x - back.x, now.y - back.y)


func _turn_view(up: float, side: float) -> void:
	rotate_y(side)
	head.rotation.x = clampf(head.rotation.x + up, deg_to_rad(-85), deg_to_rad(85))


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	is_crouching = Input.is_action_pressed("crouch")
	if Input.is_action_just_pressed("jump") and is_on_floor() and not is_crouching:
		velocity.y = jump_velocity

	is_sprinting = Input.is_action_pressed("sprint") and Input.is_action_pressed("move_forward") \
			and not is_crouching and not weapons.blocks_sprint()
	var speed := walk_speed
	if is_crouching:
		speed = crouch_speed
	elif is_sprinting:
		speed = sprint_speed
	speed = lerpf(speed, minf(speed, aim_speed), aim_slowdown)

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var accel := 12.0 if is_on_floor() else 3.0
	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(accel * delta, 0, 1))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(accel * delta, 0, 1))

	# Smooth crouch: shrink the capsule and lower the camera.
	var target := crouch_height if is_crouching else stand_height
	_height = lerpf(_height, target, clampf(10.0 * delta, 0, 1))
	var capsule := shape.shape as CapsuleShape3D
	capsule.height = _height
	shape.position.y = _height / 2.0
	head.position.y = _height - 0.15

	move_and_slide()
