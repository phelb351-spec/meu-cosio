class_name ZomboidCamera
extends Node3D

@export var target_path: NodePath
@export var follow_smoothness: float = 8.0
@export var zoom_smoothness: float = 10.0
@export var default_zoom: float = 11.2
@export var closeup_zoom: float = 3.8
@export var min_zoom: float = 3.2
@export var max_zoom: float = 22.0
@export var zoom_step: float = 1.4
@export var aim_look_ahead_distance: float = 2.0
@export var target_height_offset: float = 0.90

@onready var yaw_pivot: Node3D = $YawPivot
@onready var pitch_pivot: Node3D = $YawPivot/PitchPivot
@onready var camera: Camera3D = $YawPivot/PitchPivot/Camera3D

var follow_target: Node3D
var target_zoom: float = 11.2
var is_closeup: bool = false

var _look_ahead_offset: Vector3 = Vector3.ZERO
var _shake_intensity: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	target_zoom = default_zoom
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = target_zoom
	if target_path != NodePath():
		follow_target = get_node_or_null(target_path) as Node3D
	if is_instance_valid(follow_target):
		global_position = follow_target.global_position + Vector3(0.0, target_height_offset, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		zoom_by(-zoom_step)
	elif event.is_action_pressed("zoom_out"):
		zoom_by(zoom_step)


func _process(delta: float) -> void:
	if is_instance_valid(follow_target):
		var zoom_scale := clampf(camera.size / default_zoom, 0.15, 1.3)
		var eff_ahead := _look_ahead_offset * (0.12 if is_closeup else zoom_scale)
		var desired_pos := follow_target.global_position + Vector3(0.0, target_height_offset, 0.0) + eff_ahead
		var weight := 1.0 - exp(-follow_smoothness * delta)
		global_position = global_position.lerp(desired_pos, weight)

	var zoom_weight := 1.0 - exp(-zoom_smoothness * delta)
	camera.size = lerpf(camera.size, target_zoom, zoom_weight)

	if _shake_intensity > 0.001:
		camera.h_offset = _rng.randf_range(-_shake_intensity, _shake_intensity)
		camera.v_offset = _rng.randf_range(-_shake_intensity, _shake_intensity)
		_shake_intensity = maxf(0.0, _shake_intensity - delta * 1.4)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func set_aim_look_ahead(aim_dir: Vector3, active: bool) -> void:
	if active and aim_dir.length_squared() > 0.01:
		var flat := Vector3(aim_dir.x, 0.0, aim_dir.z).normalized()
		_look_ahead_offset = flat * aim_look_ahead_distance
	else:
		_look_ahead_offset = Vector3.ZERO


func zoom_by(delta_size: float) -> void:
	is_closeup = false
	target_zoom = clampf(target_zoom + delta_size, min_zoom, max_zoom)


func toggle_closeup() -> bool:
	is_closeup = not is_closeup
	target_zoom = closeup_zoom if is_closeup else default_zoom
	return is_closeup


func add_shake(amount: float) -> void:
	_shake_intensity = maxf(_shake_intensity, amount)


func get_screen_right_xz() -> Vector3:
	var right := camera.global_transform.basis.x
	right.y = 0.0
	return right.normalized()


func get_screen_up_xz() -> Vector3:
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	return forward.normalized()


func screen_to_ground_point(screen_pos: Vector2, plane_y: float = 0.0) -> Variant:
	var ray_origin := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	var ground_plane := Plane(Vector3.UP, plane_y)
	return ground_plane.intersects_ray(ray_origin, ray_dir)
