class_name ZomboidPlayer
extends CharacterBody3D

signal attack_performed(origin: Vector3, forward_dir: Vector3, attack_range: float, force: float, is_shove: bool)
signal state_updated(state_label: String)

@export var walk_speed: float = 2.65
@export var sprint_speed: float = 5.45
@export var crouch_speed: float = 1.45
@export var aim_speed: float = 1.65
@export var acceleration: float = 14.0
@export var deceleration: float = 16.0
@export var turn_speed: float = 12.0
@export var gravity: float = 20.0

@onready var character_model: ZomboidCharacterModel = $CharacterModel
@onready var flashlight_spot: SpotLight3D = $CharacterModel/FlashlightSpot
@onready var animator: ZomboidAnimator = $Animator
@onready var aim_indicator: Node3D = $AimIndicator

var camera_rig: ZomboidCamera

# Entradas virtuais vindas dos controles na tela
var virtual_move: Vector2 = Vector2.ZERO
var virtual_sprint: bool = false
var virtual_crouch: bool = false
var virtual_aim: bool = false

var is_crouching: bool = false
var is_aiming: bool = false
var is_sprinting: bool = false
var is_sitting: bool = false
var flashlight_on: bool = false

var _facing_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var _last_state_label: String = ""
var _using_touch_ui: bool = false
var _personal_aura: OmniLight3D


func _ready() -> void:
	animator.setup(character_model)
	animator.attack_hit_frame.connect(_on_attack_hit_frame)
	animator.shove_hit_frame.connect(_on_shove_hit_frame)
	if is_instance_valid(aim_indicator):
		aim_indicator.visible = false
	if is_instance_valid(flashlight_spot):
		flashlight_spot.visible = flashlight_on
	_personal_aura = OmniLight3D.new()
	_personal_aura.name = "PersonalAura"
	_personal_aura.position = Vector3(0.0, 1.38, 0.0)
	_personal_aura.light_color = Color(0.76, 0.84, 0.94)
	_personal_aura.light_energy = 0.0
	_personal_aura.visible = false
	_personal_aura.omni_range = 2.8
	_personal_aura.omni_attenuation = 1.55
	add_child(_personal_aura)
	_update_model_rotation(1.0)


func set_dark_aura(enabled: bool) -> void:
	if is_instance_valid(_personal_aura):
		_personal_aura.light_energy = 0.42 if enabled else 0.0
		_personal_aura.visible = enabled


func set_camera_rig(cam: ZomboidCamera) -> void:
	camera_rig = cam


func set_virtual_move(vec: Vector2) -> void:
	virtual_move = vec
	if vec.length_squared() > 0.02:
		_using_touch_ui = true


func request_attack() -> void:
	if is_sitting:
		is_sitting = false
	if character_model.weapon_type == ZomboidCharacterModel.WeaponType.UNARMED:
		animator.trigger_shove()
	else:
		animator.trigger_swing()


func request_shove() -> void:
	if is_sitting:
		is_sitting = false
	animator.trigger_shove()


func toggle_crouch() -> bool:
	is_crouching = not is_crouching
	if is_crouching:
		is_sitting = false
	return is_crouching


func toggle_sit() -> bool:
	is_sitting = not is_sitting
	if is_sitting:
		is_crouching = false
		is_aiming = false
		virtual_aim = false
	return is_sitting


func toggle_flashlight() -> bool:
	flashlight_on = not flashlight_on
	if is_instance_valid(flashlight_spot):
		flashlight_spot.visible = flashlight_on
	return flashlight_on


func set_virtual_aim(enabled: bool) -> void:
	virtual_aim = enabled
	if enabled:
		is_sitting = false


func set_virtual_sprint(enabled: bool) -> void:
	virtual_sprint = enabled
	if enabled:
		is_sitting = false
		is_crouching = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_using_touch_ui = false

	if event.is_action_pressed("crouch"):
		toggle_crouch()
	elif event.is_action_pressed("sit"):
		toggle_sit()
	elif event.is_action_pressed("shove"):
		request_shove()
	elif event.is_action_pressed("attack"):
		request_attack()


func _physics_process(delta: float) -> void:
	# 1. Ler entrada combinada (Teclado + Joystick Virtual na Tela)
	var kb_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var screen_input := kb_input
	if virtual_move.length_squared() > kb_input.length_squared():
		screen_input = virtual_move
	elif kb_input.length_squared() > 0.01:
		_using_touch_ui = false

	if screen_input.length() > 1.0:
		screen_input = screen_input.normalized()

	# Levantar automaticamente ao mover-se
	if is_sitting and screen_input.length() > 0.12:
		is_sitting = false

	# Estados de mira e corrida
	var input_aim := Input.is_action_pressed("aim") or virtual_aim
	is_aiming = input_aim and not is_sitting

	var input_sprint := Input.is_action_pressed("sprint") or virtual_sprint
	is_sprinting = input_sprint and not is_aiming and not is_crouching and not is_sitting and screen_input.length() > 0.15

	# 2. Converter movimento de tela para o plano XZ isométrico da câmera
	var world_move_dir := _screen_input_to_world(screen_input)

	# 3. Calcular velocidade alvo conforme postura (estilo Project Zomboid)
	var max_speed := walk_speed
	if is_sitting:
		max_speed = 0.0
	elif is_aiming:
		max_speed = aim_speed
	elif is_crouching:
		max_speed = crouch_speed
	elif is_sprinting:
		max_speed = sprint_speed

	var target_vel := world_move_dir * max_speed
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var accel := acceleration if world_move_dir.length_squared() > 0.01 else deceleration
	horiz_vel = horiz_vel.lerp(target_vel, 1.0 - exp(-accel * delta))

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# 4. Direção que o personagem olha (Mouse ao mirar no PC, ou direção do movimento)
	if is_aiming and not _using_touch_ui and is_instance_valid(camera_rig):
		var mouse_pos := get_viewport().get_mouse_position()
		var hit_point: Variant = camera_rig.screen_to_ground_point(mouse_pos, global_position.y)
		if hit_point is Vector3:
			var to_mouse := (hit_point as Vector3) - global_position
			to_mouse.y = 0.0
			if to_mouse.length_squared() > 0.04:
				_facing_dir = to_mouse.normalized()
	elif world_move_dir.length_squared() > 0.02:
		_facing_dir = world_move_dir.normalized()

	var rot_speed := turn_speed * (1.35 if is_aiming else 1.0)
	_update_model_rotation(1.0 - exp(-rot_speed * delta))

	# Look-ahead suave da câmera ao mirar
	if is_instance_valid(camera_rig):
		camera_rig.set_aim_look_ahead(_facing_dir, is_aiming)

	if is_instance_valid(aim_indicator):
		aim_indicator.visible = is_aiming
		if is_aiming:
			aim_indicator.rotation.y = character_model.rotation.y

	# 5. Atualizar animador Project Zomboid com velocidade local (para strafe/recuo em combate)
	var current_speed := Vector2(velocity.x, velocity.z).length()
	var denom := maxf(max_speed, 0.01)
	var move_ratio := clampf(current_speed / denom, 0.0, 1.0) if max_speed > 0.01 else 0.0

	var local_move := Vector2.ZERO
	if current_speed > 0.05:
		var flat_vel := Vector3(velocity.x, 0.0, velocity.z) / denom
		var model_fwd := -character_model.global_transform.basis.z
		model_fwd.y = 0.0
		model_fwd = model_fwd.normalized()
		var model_right := character_model.global_transform.basis.x
		model_right.y = 0.0
		model_right = model_right.normalized()
		local_move = Vector2(flat_vel.dot(model_right), flat_vel.dot(model_fwd))

	animator.update_animation(
		delta,
		move_ratio,
		local_move,
		is_sprinting,
		is_crouching,
		is_aiming,
		is_sitting
	)

	var label := animator.get_state_name()
	if label != _last_state_label:
		_last_state_label = label
		state_updated.emit(label)


func _screen_input_to_world(screen_input: Vector2) -> Vector3:
	if screen_input.length_squared() < 0.0004:
		return Vector3.ZERO

	var cam_right := Vector3(0.707107, 0.0, -0.707107)
	var cam_up := Vector3(-0.707107, 0.0, -0.707107)
	if is_instance_valid(camera_rig):
		cam_right = camera_rig.get_screen_right_xz()
		cam_up = camera_rig.get_screen_up_xz()

	# Input.get_vector retorna y negativo para "cima" (W/Up)
	var world_dir := cam_right * screen_input.x + cam_up * (-screen_input.y)
	world_dir.y = 0.0
	return world_dir


func _update_model_rotation(weight: float) -> void:
	if not is_instance_valid(character_model):
		return
	var target_yaw := atan2(-_facing_dir.x, -_facing_dir.z)
	character_model.rotation.y = lerp_angle(character_model.rotation.y, target_yaw, weight)


func _on_attack_hit_frame() -> void:
	var reach := 1.75
	var force := 1.0
	match character_model.weapon_type:
		ZomboidCharacterModel.WeaponType.BASEBALL_BAT:
			reach = 1.85
			force = 1.15
		ZomboidCharacterModel.WeaponType.CROWBAR:
			reach = 1.75
			force = 1.05
		ZomboidCharacterModel.WeaponType.SLEDGEHAMMER:
			reach = 2.05
			force = 1.65
		_:
			reach = 1.35
			force = 0.85
	attack_performed.emit(global_position, _facing_dir, reach, force, false)


func _on_shove_hit_frame() -> void:
	attack_performed.emit(global_position, _facing_dir, 1.55, 1.35, true)
