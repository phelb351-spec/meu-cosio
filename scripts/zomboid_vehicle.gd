@tool
class_name ZomboidVehicle
extends CharacterBody3D

signal noise_emitted(origin: Vector3, radius: float)
signal vehicle_impact(impact_force: float)

enum VehicleStyle {
	SEDAN_BLUE,
	PICKUP_RED,
	POLICE_CRUISER,
	DELIVERY_VAN,
	SEDAN_BURGUNDY,
	MUSCLE_GOLD,
	SUV_WHITE,
	SUV_TAN,
}

@export var style: VehicleStyle = VehicleStyle.SEDAN_BLUE:
	set(value):
		style = value
		if is_inside_tree():
			_build_vehicle()

@export var max_forward_speed: float = 13.5
@export var max_reverse_speed: float = 4.8
@export var acceleration_rate: float = 7.8
@export var brake_rate: float = 12.5
@export var drag_rate: float = 3.2
@export var steer_speed: float = 2.35

var is_occupied: bool = false
var headlights_on: bool = false
var siren_on: bool = false
var fuel: float = 78.0
var current_speed: float = 0.0
var has_key: bool = true
var hotwired: bool = false
var alarm_active: bool = false
var cruise_control: bool = false
var parts: Dictionary = {
	"engine": 88.0,
	"battery": 84.0,
	"tires": 92.0,
	"brakes": 86.0,
	"hood": 90.0,
	"windshield": 95.0,
}

var _visual_root: Node3D
var _body_tilt: Node3D
var _front_wheels: Array[Node3D] = []
var _all_wheels: Array[Node3D] = []
var _headlight_spots: Array[SpotLight3D] = []
var _headlight_meshes: Array[MeshInstance3D] = []
var _taillight_meshes: Array[MeshInstance3D] = []
var _siren_red: OmniLight3D
var _siren_blue: OmniLight3D
var _siren_timer: float = 0.0
var _engine_noise_timer: float = 0.0
var _steer_angle: float = 0.0
var _engine_smoke: CPUParticles3D = null
var net_id: int = -1


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 4
	# Variedade realista PZ: alguns carros começam sem chave / condição usada
	var seed_v := int(abs(position.x * 19.0 + position.z * 31.0))
	has_key = (seed_v % 3 != 0)
	parts["engine"] = clampf(62.0 + float((seed_v * 7) % 38), 35.0, 100.0)
	parts["battery"] = clampf(55.0 + float((seed_v * 11) % 44), 30.0, 100.0)
	parts["tires"] = clampf(68.0 + float((seed_v * 13) % 32), 45.0, 100.0)
	parts["hood"] = clampf(65.0 + float((seed_v * 5) % 35), 40.0, 100.0)
	_build_vehicle()
	_attach_engine_smoke()


func get_display_name() -> String:
	match style:
		VehicleStyle.SEDAN_BLUE:
			return "Chevalier Nyala (Sedan)"
		VehicleStyle.PICKUP_RED:
			return "Chevalier Dart (Hatchback)"
		VehicleStyle.POLICE_CRUISER:
			return "Viatura Polícia Knox"
		VehicleStyle.DELIVERY_VAN:
			return "Franklin Valuline (Van)"
		VehicleStyle.SEDAN_BURGUNDY:
			return "Chevalier Cerise (Sedan Vinho)"
		VehicleStyle.MUSCLE_GOLD:
			return "Chevalier Cossette (Muscle)"
		VehicleStyle.SUV_WHITE:
			return "Franklin All-Terrain (SUV Branco)"
		VehicleStyle.SUV_TAN:
			return "Dash Rancher 4x4 (SUV Bege)"
	return "Veículo"


func can_start_engine() -> bool:
	return (has_key or hotwired) and float(parts["engine"]) > 10.0 and float(parts["battery"]) > 5.0 and fuel > 0.2


func try_hotwire(mechanics_skill: int) -> Dictionary:
	if has_key or hotwired:
		return {"ok": true, "msg": "Carro já tem chave ou ligação direta!"}
	var chance := clampf(0.45 + float(mechanics_skill) * 0.20, 0.45, 0.96)
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("spark", -4.0, 0.14)
	if randf() <= chance:
		hotwired = true
		return {"ok": true, "msg": "Ligação direta (Hotwire) feita! Motor pronto!"}
	alarm_active = true
	noise_emitted.emit(global_position, 32.0)
	return {"ok": false, "msg": "Falhou o hotwire — ALARME DISPAROU!", "alarm": true}


func siphon_fuel(max_amount: float = 35.0) -> float:
	var take := minf(fuel, max_amount)
	fuel = maxf(0.0, fuel - take)
	return take


func repair_part(part_name: String, amount: float = 28.0) -> void:
	if parts.has(part_name):
		parts[part_name] = minf(100.0, float(parts[part_name]) + amount)
	_refresh_engine_smoke()


func toggle_alarm() -> bool:
	alarm_active = not alarm_active
	if alarm_active:
		noise_emitted.emit(global_position, 32.0)
	return alarm_active


func toggle_cruise() -> bool:
	cruise_control = not cruise_control
	return cruise_control


func apply_collision_damage(impact: float) -> void:
	parts["hood"] = maxf(0.0, float(parts["hood"]) - impact * 12.0)
	parts["engine"] = maxf(0.0, float(parts["engine"]) - impact * 7.5)
	parts["windshield"] = maxf(0.0, float(parts["windshield"]) - impact * 5.0)
	parts["tires"] = maxf(0.0, float(parts["tires"]) - impact * 3.0)
	_refresh_engine_smoke()


func _attach_engine_smoke() -> void:
	if is_instance_valid(_engine_smoke):
		_engine_smoke.queue_free()
	_engine_smoke = CPUParticles3D.new()
	_engine_smoke.name = "EngineSmoke"
	_engine_smoke.amount = 10
	_engine_smoke.lifetime = 1.6
	_engine_smoke.direction = Vector3(0.0, 1.0, 0.25)
	_engine_smoke.spread = 22.0
	_engine_smoke.gravity = Vector3(0.0, 0.35, 0.0)
	_engine_smoke.initial_velocity_min = 0.55
	_engine_smoke.initial_velocity_max = 1.05
	_engine_smoke.scale_amount_min = 0.6
	_engine_smoke.scale_amount_max = 1.8
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.22, 0.22, 0.22, 0.0), Color(0.26, 0.26, 0.26, 0.42), Color(0.35, 0.35, 0.35, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	_engine_smoke.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.32, 0.32)
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.material = sm
	_engine_smoke.mesh = qm
	_engine_smoke.position = Vector3(0.0, 0.92, -1.55)
	add_child(_engine_smoke)
	_refresh_engine_smoke()


func _refresh_engine_smoke() -> void:
	if is_instance_valid(_engine_smoke):
		_engine_smoke.emitting = float(parts.get("engine", 100.0)) < 55.0


func get_net_state() -> Dictionary:
	return {
		"i": net_id,
		"x": global_position.x,
		"z": global_position.z,
		"y": rotation.y,
		"s": current_speed,
		"f": fuel,
		"hl": headlights_on,
		"hw": hotwired,
		"al": alarm_active,
		"en": float(parts.get("engine", 80.0)),
	}


func apply_net_state(st: Dictionary) -> void:
	if is_occupied:
		return
	var tp := Vector3(float(st.get("x", global_position.x)), global_position.y, float(st.get("z", global_position.z)))
	global_position = global_position.lerp(tp, 0.45)
	rotation.y = lerp_angle(rotation.y, float(st.get("y", rotation.y)), 0.45)
	current_speed = float(st.get("s", 0.0))
	fuel = float(st.get("f", fuel))
	hotwired = bool(st.get("hw", hotwired))
	alarm_active = bool(st.get("al", alarm_active))
	parts["engine"] = float(st.get("en", parts["engine"]))
	var want_hl := bool(st.get("hl", false))
	if want_hl != headlights_on:
		toggle_headlights()
	_refresh_engine_smoke()


func get_speed_kmh() -> int:
	return int(round(absf(current_speed) * 4.8))


func get_exit_position() -> Vector3:
	var left_dir := -global_transform.basis.x
	left_dir.y = 0.0
	return global_position + left_dir.normalized() * 1.65 + Vector3(0.0, 0.08, 0.0)


func get_forward_dir() -> Vector3:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized()


func set_occupied(occupied: bool) -> void:
	is_occupied = occupied
	if not occupied:
		_steer_angle = 0.0
		cruise_control = false
		_set_brake_lights(false)


func toggle_headlights() -> bool:
	headlights_on = not headlights_on
	for sp in _headlight_spots:
		if is_instance_valid(sp):
			sp.visible = headlights_on
	for hm in _headlight_meshes:
		if is_instance_valid(hm):
			var mat := hm.material_override as StandardMaterial3D
			if mat:
				mat.emission_enabled = headlights_on
	if style == VehicleStyle.POLICE_CRUISER:
		siren_on = headlights_on
		if not siren_on:
			if is_instance_valid(_siren_red):
				_siren_red.light_energy = 0.0
				_siren_red.visible = false
			if is_instance_valid(_siren_blue):
				_siren_blue.light_energy = 0.0
				_siren_blue.visible = false
	return headlights_on


func honk_horn() -> void:
	noise_emitted.emit(global_position, 28.0)


func refuel(amount: float) -> void:
	fuel = clampf(fuel + amount, 0.0, 100.0)


func drive_step(delta: float, throttle: float, steer: float, handbrake: bool) -> void:
	var engine_ok := can_start_engine()
	var has_fuel := fuel > 0.1
	var braking := false

	if not is_occupied:
		throttle = 0.0
		steer = 0.0
		handbrake = true
	elif not engine_ok:
		throttle = 0.0
	elif cruise_control and absf(throttle) < 0.05 and not handbrake:
		throttle = 0.52

	if handbrake:
		current_speed = move_toward(current_speed, 0.0, brake_rate * 1.35 * delta)
		braking = absf(current_speed) > 0.2
	elif throttle > 0.05 and has_fuel:
		if current_speed < -0.2:
			current_speed = move_toward(current_speed, 0.0, brake_rate * delta)
			braking = true
		else:
			current_speed = move_toward(current_speed, max_forward_speed * throttle, acceleration_rate * delta)
	elif throttle < -0.05 and has_fuel:
		if current_speed > 0.2:
			current_speed = move_toward(current_speed, 0.0, brake_rate * delta)
			braking = true
		else:
			current_speed = move_toward(current_speed, -max_reverse_speed * absf(throttle), acceleration_rate * 0.72 * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, drag_rate * delta)

	if is_occupied and has_fuel and absf(current_speed) > 0.25:
		fuel = maxf(0.0, fuel - delta * (0.28 + absf(current_speed) * 0.06))
		_engine_noise_timer += delta
		if _engine_noise_timer >= 0.65:
			_engine_noise_timer = 0.0
			noise_emitted.emit(global_position, 11.0 + absf(current_speed) * 1.1)

	_steer_angle = lerpf(_steer_angle, -steer * 0.52, 1.0 - exp(-10.0 * delta))
	if absf(current_speed) > 0.22:
		var dir_sign := 1.0 if current_speed >= 0.0 else -1.0
		var speed_factor := clampf(absf(current_speed) / 4.5, 0.25, 1.0)
		rotation.y += (-steer) * steer_speed * speed_factor * dir_sign * delta

	var fwd := get_forward_dir()
	velocity.x = fwd.x * current_speed
	velocity.z = fwd.z * current_speed
	velocity.y = 0.0

	var prev_speed := current_speed
	move_and_slide()

	if get_slide_collision_count() > 0 and absf(prev_speed) > 3.2:
		var new_horiz := Vector2(velocity.x, velocity.z).length()
		if new_horiz < absf(prev_speed) * 0.55:
			var imp := clampf(absf(prev_speed) / 10.0, 0.2, 1.0)
			apply_collision_damage(imp)
			vehicle_impact.emit(imp)
			current_speed *= 0.35

	for fw in _front_wheels:
		if is_instance_valid(fw):
			fw.rotation.y = _steer_angle
	for w in _all_wheels:
		if is_instance_valid(w):
			w.rotation.x -= current_speed * delta * 2.6

	if is_instance_valid(_body_tilt):
		var target_roll := clampf(steer * current_speed * 0.012, -0.08, 0.08)
		var target_pitch := clampf(-throttle * 0.032, -0.04, 0.04)
		_body_tilt.rotation.z = lerpf(_body_tilt.rotation.z, target_roll, 1.0 - exp(-8.0 * delta))
		_body_tilt.rotation.x = lerpf(_body_tilt.rotation.x, target_pitch, 1.0 - exp(-8.0 * delta))

	_set_brake_lights(braking)

	if siren_on and style == VehicleStyle.POLICE_CRUISER:
		_siren_timer += delta * 9.0
		var red_on := sin(_siren_timer) > 0.0
		if is_instance_valid(_siren_red):
			_siren_red.light_energy = 2.6 if red_on else 0.0
			_siren_red.visible = red_on
		if is_instance_valid(_siren_blue):
			_siren_blue.light_energy = 0.0 if red_on else 2.6
			_siren_blue.visible = not red_on


func _set_brake_lights(active: bool) -> void:
	for tm in _taillight_meshes:
		if is_instance_valid(tm):
			var mat := tm.material_override as StandardMaterial3D
			if mat:
				mat.emission_enabled = active or headlights_on
				mat.emission_energy_multiplier = 2.2 if active else 0.7


func _build_vehicle() -> void:
	var existing := get_node_or_null("VehicleVisual")
	if existing:
		existing.free()
	var old_col := get_node_or_null("VehicleCol")
	if old_col:
		old_col.free()

	_front_wheels.clear()
	_all_wheels.clear()
	_headlight_spots.clear()
	_headlight_meshes.clear()
	_taillight_meshes.clear()
	_siren_red = null
	_siren_blue = null

	var body_len := 4.30
	var body_w := 1.76
	var paint_prefix := "car_blue"
	var wheel_z_front := -1.30
	var wheel_z_rear := 1.32
	var mirror_z := -0.62

	match style:
		VehicleStyle.PICKUP_RED:
			# Hatchback esportivo anos 80 (EXATO como o carro vermelho da foto tg7l36.jpg!)
			paint_prefix = "car_red"
			body_len = 4.10
			body_w = 1.72
			wheel_z_front = -1.24
			wheel_z_rear = 1.24
			mirror_z = -0.52
		VehicleStyle.SEDAN_BLUE:
			paint_prefix = "car_blue"
			body_len = 4.46
			body_w = 1.78
			wheel_z_front = -1.36
			wheel_z_rear = 1.34
			mirror_z = -0.58
		VehicleStyle.POLICE_CRUISER:
			paint_prefix = "car_police"
			body_len = 4.48
			body_w = 1.80
			wheel_z_front = -1.36
			wheel_z_rear = 1.34
			mirror_z = -0.58
		VehicleStyle.DELIVERY_VAN:
			paint_prefix = "car_van"
			body_len = 4.70
			body_w = 1.94
			wheel_z_front = -1.42
			wheel_z_rear = 1.46
			mirror_z = -1.10
		VehicleStyle.SEDAN_BURGUNDY:
			paint_prefix = "car_burgundy"
			body_len = 4.52
			body_w = 1.80
			wheel_z_front = -1.36
			wheel_z_rear = 1.36
			mirror_z = -0.58
		VehicleStyle.MUSCLE_GOLD:
			paint_prefix = "car_gold"
			body_len = 4.68
			body_w = 1.88
			wheel_z_front = -1.38
			wheel_z_rear = 1.32
			mirror_z = -0.32
		VehicleStyle.SUV_WHITE:
			paint_prefix = "car_suv_white"
			body_len = 4.54
			body_w = 1.86
			wheel_z_front = -1.38
			wheel_z_rear = 1.38
			mirror_z = -0.52
		VehicleStyle.SUV_TAN:
			paint_prefix = "car_suv_tan"
			body_len = 4.58
			body_w = 1.86
			wheel_z_front = -1.38
			wheel_z_rear = 1.38
			mirror_z = -0.52

	# Colisor do veículo
	var col := CollisionShape3D.new()
	col.name = "VehicleCol"
	var shape := BoxShape3D.new()
	shape.size = Vector3(body_w, 1.45, body_len)
	col.shape = shape
	col.position = Vector3(0.0, 0.76, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VehicleVisual"
	add_child(_visual_root)

	# Sombra suave de contato no chão (sempre ancorada sob o carro — EXATO 89zxyi.png & blljb9.jpg!)
	var shadow := MeshInstance3D.new()
	var squad := QuadMesh.new()
	squad.size = Vector2(body_w + 0.85, body_len + 0.82)
	shadow.mesh = squad
	shadow.rotation_degrees.x = -90.0
	shadow.position = Vector3(0.0, 0.018, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = PBRMaterials.load_tex("car_shadow.png")
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = smat
	_visual_root.add_child(shadow)

	_body_tilt = Node3D.new()
	_body_tilt.name = "BodyTilt"
	_visual_root.add_child(_body_tilt)

	# Materiais realistas calibrados em 89zxyi.png, blljb9.jpg e j83gxx.jpg
	var paint_mat := PBRMaterials.make_pbr(paint_prefix, Vector3(1.0, 1.0, 1.0), 0.35, 0.0)
	paint_mat.metallic = 0.18
	var trim_mat := PBRMaterials.make_solid(Color(0.09, 0.09, 0.10), 0.82, 0.12)
	var rubber_mat := PBRMaterials.make_solid(Color(0.06, 0.06, 0.07), 0.90, 0.05)

	# Vidro automotivo fumê com reflexo diagonal de céu (ZERO azul cartoon!)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_texture = PBRMaterials.load_tex("car_glass.png")
	glass_mat.roughness = 0.14
	glass_mat.metallic = 0.28
	glass_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var chrome_mat := PBRMaterials.make_solid(Color(0.72, 0.75, 0.78), 0.22, 0.78)
	var plate_mat := PBRMaterials.make_solid(Color(0.86, 0.86, 0.82), 0.58)
	var amber_mat := PBRMaterials.make_solid(Color(0.82, 0.44, 0.08), 0.25)
	var tire_mat := PBRMaterials.make_solid(Color(0.08, 0.085, 0.09), 0.92)

	var rim_face_mat := StandardMaterial3D.new()
	rim_face_mat.albedo_texture = PBRMaterials.load_tex("wheel_rim.png")
	rim_face_mat.roughness = 0.36
	rim_face_mat.metallic = 0.58
	rim_face_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	rim_face_mat.alpha_scissor_threshold = 0.5
	rim_face_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	# === CARROCERIA ESCULPIDA CONTÍNUA (LOFTED HULL + VIDROS CONFORMAIS 100% ENCAIXADOS!) ===
	var stations: Array = []
	var glass_quads: Array = []

	match style:
		VehicleStyle.PICKUP_RED:
			stations = [
				[-2.04, 0.28, 0.56, 0.60, 0.78, 0.80, 0.72],
				[-1.92, 0.26, 0.72, 0.75, 0.84, 0.86, 0.79],
				[-0.86, 0.26, 0.84, 0.87, 0.85, 0.86, 0.82],
				[-0.22, 0.26, 0.86, 1.38, 0.85, 0.86, 0.67],
				[ 1.06, 0.26, 0.87, 1.38, 0.85, 0.86, 0.67],
				[ 1.88, 0.26, 0.88, 0.92, 0.84, 0.85, 0.80],
				[ 2.04, 0.28, 0.74, 0.78, 0.79, 0.81, 0.74],
			]
			glass_quads = [
				[_st_pt(stations[2], "lt"), _st_pt(stations[2], "rt"), _st_pt(stations[3], "rt"), _st_pt(stations[3], "lt"), 0.08, 0.07],
				[_st_pt(stations[4], "lt"), _st_pt(stations[4], "rt"), _st_pt(stations[5], "rt"), _st_pt(stations[5], "lt"), 0.09, 0.08],
			]
			_add_side_window_strip(stations, 2, 3, 4, 5, 0.42, glass_mat, rubber_mat)

		VehicleStyle.SEDAN_BLUE, VehicleStyle.POLICE_CRUISER, VehicleStyle.SEDAN_BURGUNDY:
			stations = [
				[-2.22, 0.28, 0.56, 0.60, 0.80, 0.83, 0.76],
				[-2.10, 0.26, 0.74, 0.78, 0.86, 0.89, 0.83],
				[-0.92, 0.26, 0.84, 0.88, 0.87, 0.89, 0.85],
				[-0.30, 0.26, 0.86, 1.39, 0.87, 0.89, 0.69],
				[ 0.92, 0.26, 0.86, 1.39, 0.87, 0.89, 0.69],
				[ 1.44, 0.26, 0.86, 0.90, 0.87, 0.89, 0.84],
				[ 2.16, 0.26, 0.80, 0.83, 0.85, 0.87, 0.81],
				[ 2.24, 0.28, 0.64, 0.68, 0.80, 0.82, 0.75],
			]
			glass_quads = [
				[_st_pt(stations[2], "lt"), _st_pt(stations[2], "rt"), _st_pt(stations[3], "rt"), _st_pt(stations[3], "lt"), 0.08, 0.07],
				[_st_pt(stations[4], "lt"), _st_pt(stations[4], "rt"), _st_pt(stations[5], "rt"), _st_pt(stations[5], "lt"), 0.09, 0.08],
			]
			_add_side_window_strip(stations, 2, 3, 4, 5, 0.26, glass_mat, rubber_mat)

		VehicleStyle.MUSCLE_GOLD:
			# Muscle car fastback anos 70 (1973 Falcon XB / Cossette — EXATO 89zxyi.png!):
			# Capô longo, teto fastback dourado-bronze maciço com coluna C larga, vidro lateral único e fenda traseira estreita!
			stations = [
				[-2.32, 0.24, 0.56, 0.60, 0.86, 0.89, 0.82],
				[-2.18, 0.22, 0.75, 0.78, 0.90, 0.94, 0.88],
				[-0.56, 0.22, 0.85, 0.88, 0.91, 0.94, 0.90],
				[ 0.12, 0.22, 0.87, 1.31, 0.91, 0.94, 0.72],
				[ 1.08, 0.22, 0.87, 1.29, 0.91, 0.94, 0.72],
				[ 2.08, 0.22, 0.87, 0.92, 0.89, 0.92, 0.84],
				[ 2.34, 0.24, 0.74, 0.78, 0.85, 0.88, 0.80],
			]
			glass_quads = [
				[_st_pt(stations[2], "lt"), _st_pt(stations[2], "rt"), _st_pt(stations[3], "rt"), _st_pt(stations[3], "lt"), 0.08, 0.07],
				# Fenda traseira estreita recessada estilo fastback anos 70 (NÃO tampa gigante de vidro!)
				[_st_pt(stations[4], "lt"), _st_pt(stations[4], "rt"), _st_pt(stations[5], "rt"), _st_pt(stations[5], "lt"), 0.24, 0.34],
			]
			# Vidro lateral único trapezoidal esportivo (EXATO 89zxyi.png — sem triângulo estranho atrás!)
			for sx_m in [-1.0, 1.0]:
				var xb_f: float = sx_m * float(stations[2][5])
				var xt_f: float = sx_m * float(stations[3][6])
				var yb_m: float = float(stations[3][2]) + 0.04
				var yt_m: float = float(stations[3][3]) - 0.065
				var p_b0 := Vector3(xb_f, yb_m, -0.40)
				var p_t0 := Vector3(xt_f, yt_m, 0.16)
				var p_t1 := Vector3(xt_f, yt_m, 0.94)
				var p_b1 := Vector3(xb_f, yb_m, 0.74)
				if sx_m > 0.0:
					_add_flush_glass_quad(p_b1, p_t1, p_t0, p_b0, glass_mat, rubber_mat, 0.02, 0.02)
				else:
					_add_flush_glass_quad(p_b0, p_t0, p_t1, p_b1, glass_mat, rubber_mat, 0.02, 0.02)
			for sx_sc in [-0.33, 0.33]:
				_add_part("HoodScoop", _body_tilt, Vector3(sx_sc, 0.86, -1.34), Vector3(0.28, 0.065, 0.66), paint_mat)
				_add_part("HoodScoopIntake", _body_tilt, Vector3(sx_sc, 0.865, -1.67), Vector3(0.22, 0.045, 0.04), trim_mat)
				_add_part("SideFenderVent", _body_tilt, Vector3(signf(sx_sc) * 0.935, 0.64, 0.96), Vector3(0.03, 0.14, 0.24), trim_mat)
				# Tampa redonda cinza de combustível no para-lama traseiro superior (EXATO 89zxyi.png!)
				var fc := CylinderMesh.new()
				fc.top_radius = 0.095
				fc.bottom_radius = 0.095
				fc.height = 0.03
				fc.radial_segments = 14
				var fci := MeshInstance3D.new()
				fci.mesh = fc
				fci.position = Vector3(signf(sx_sc) * 0.83, 0.89, 1.56)
				fci.rotation_degrees.z = signf(sx_sc) * -46.0
				fci.material_override = PBRMaterials.make_solid(Color(0.36, 0.36, 0.34), 0.48, 0.40)
				_body_tilt.add_child(fci)
			_add_part("CowlVent", _body_tilt, Vector3(0.0, 0.885, -0.66), Vector3(1.18, 0.02, 0.11), trim_mat)
			_add_part("RearSpoilerLip", _body_tilt, Vector3(0.0, 0.90, 2.16), Vector3(1.58, 0.055, 0.14), trim_mat)

		VehicleStyle.SUV_WHITE, VehicleStyle.SUV_TAN:
			# SUV 4x4 clássico quadrado dos anos 90 com teto reto até a coluna D + 3 janelas laterais (EXATO ndfhdb.jpg!)
			stations = [
				[-2.14, 0.32, 0.72, 0.76, 0.80, 0.83, 0.78],
				[-2.02, 0.30, 0.88, 0.91, 0.83, 0.86, 0.82],
				[-0.86, 0.30, 0.92, 0.96, 0.84, 0.86, 0.83],
				[-0.38, 0.30, 0.94, 1.62, 0.84, 0.86, 0.74],
				[ 1.98, 0.30, 0.94, 1.62, 0.84, 0.86, 0.74],
				[ 2.12, 0.32, 0.92, 1.54, 0.82, 0.84, 0.73],
			]
			glass_quads = [
				[_st_pt(stations[2], "lt"), _st_pt(stations[2], "rt"), _st_pt(stations[3], "rt"), _st_pt(stations[3], "lt"), 0.08, 0.07],
				[_st_pt(stations[4], "lt"), _st_pt(stations[4], "rt"), _st_pt(stations[5], "rt"), _st_pt(stations[5], "lt"), 0.08, 0.08],
			]
			# 3 janelas laterais retangulares nítidas (porta dianteira, porta traseira, porta-malas!)
			for sx_s in [-1.0, 1.0]:
				var xb_s: float = sx_s * float(stations[3][5])
				var xt_s: float = sx_s * float(stations[3][6])
				var yb_s: float = float(stations[3][2]) + 0.04
				var yt_s: float = float(stations[3][3]) - 0.07
				var panes := [
					[-0.74, -0.32, 0.28, 0.28],
					[ 0.38,  0.38, 1.06, 1.06],
					[ 1.16,  1.16, 1.88, 1.88],
				]
				for pn in panes:
					var q0 := Vector3(xb_s, yb_s, pn[0])
					var q1 := Vector3(xt_s, yt_s, pn[1])
					var q2 := Vector3(xt_s, yt_s, pn[2])
					var q3 := Vector3(xb_s, yb_s, pn[3])
					if sx_s > 0.0:
						_add_flush_glass_quad(q3, q2, q1, q0, glass_mat, rubber_mat, 0.02, 0.02)
					else:
						_add_flush_glass_quad(q0, q1, q2, q3, glass_mat, rubber_mat, 0.02, 0.02)
			if style == VehicleStyle.SUV_WHITE:
				for rx in [-0.48, 0.48]:
					_add_part("RoofRail", _body_tilt, Vector3(rx, 1.65, 0.96), Vector3(0.04, 0.04, 1.48), trim_mat)
				for rz in [0.36, 0.96, 1.56]:
					_add_part("RoofBar", _body_tilt, Vector3(0.0, 1.66, rz), Vector3(1.00, 0.035, 0.04), trim_mat)
				_add_part("Sunroof", _body_tilt, Vector3(0.0, 1.63, -0.02), Vector3(0.76, 0.02, 0.42), glass_mat)
			else:
				var cream_m := PBRMaterials.make_solid(Color(0.86, 0.84, 0.74), 0.48)
				_add_part("TanSideStripe", _body_tilt, Vector3(0.0, 0.68, 0.02), Vector3(1.75, 0.14, 3.85), cream_m)

		VehicleStyle.DELIVERY_VAN:
			# Van comercial Franklin Valuline (frente curta inclinada + teto alto limpo)
			stations = [
				[-2.34, 0.28, 0.62, 0.66, 0.88, 0.92, 0.86],
				[-2.22, 0.26, 0.86, 0.90, 0.94, 0.96, 0.90],
				[-1.62, 0.26, 0.94, 0.98, 0.95, 0.97, 0.93],
				[-1.16, 0.26, 0.96, 1.94, 0.95, 0.97, 0.85],
				[ 2.22, 0.26, 0.96, 1.94, 0.95, 0.97, 0.85],
				[ 2.34, 0.28, 0.92, 1.84, 0.91, 0.94, 0.82],
			]
			glass_quads = [
				[_st_pt(stations[2], "lt"), _st_pt(stations[2], "rt"), _st_pt(stations[3], "rt"), _st_pt(stations[3], "lt"), 0.08, 0.08],
			]
			# Janelas dianteiras da cabine da van
			for sx in [-1.0, 1.0]:
				var s2: Array = stations[2]
				var s3: Array = stations[3]
				var b0 := Vector3(sx * float(s2[5]), float(s2[2]) + 0.05, float(s2[0]) + 0.14)
				var b1 := Vector3(sx * float(s3[5]), float(s3[2]) + 0.05, -0.35)
				var t1 := Vector3(sx * float(s3[6]), float(s3[3]) - 0.10, -0.35)
				var t0 := Vector3(sx * float(s3[6]), float(s3[3]) - 0.10, float(s3[0]) + 0.04)
				if sx > 0.0:
					_add_flush_glass_quad(b1, t1, t0, b0, glass_mat, rubber_mat, 0.04, 0.05)
				else:
					_add_flush_glass_quad(b0, t0, t1, b1, glass_mat, rubber_mat, 0.04, 0.05)

	# Constrói malha única contínua SUAVE (12 pontos curvados + smooth normals — ZERO origami chapado!)
	var hull := MeshInstance3D.new()
	hull.name = "SculptedHull"
	hull.mesh = _build_lofted_hull(stations)
	hull.material_override = paint_mat
	_body_tilt.add_child(hull)

	# Para-brisa trincado no Muscle Car (EXATO 89zxyi.png!) e vidro fumê suave nos demais — 100% conformais à curvatura do teto!
	var cracked_glass_mat := StandardMaterial3D.new()
	cracked_glass_mat.albedo_texture = PBRMaterials.load_tex("car_glass_cracked.png")
	cracked_glass_mat.roughness = 0.14
	cracked_glass_mat.metallic = 0.26
	cracked_glass_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for gq_idx in range(glass_quads.size()):
		var gq: Array = glass_quads[gq_idx]
		var use_gmat: Material = cracked_glass_mat if (style == VehicleStyle.MUSCLE_GOLD and gq_idx == 0) else glass_mat
		_add_curved_glass_quad(gq[0], gq[1], gq[2], gq[3], use_gmat, rubber_mat, gq[4], gq[5], 0.056)

	# === DETALHES AUTOMOTIVOS (PARA-CHOQUES, FRISO LATERAL, GRADE, RETROVISORES, PLACAS) ===
	var z_front: float = stations[0][0]
	var z_rear: float = stations[stations.size() - 1][0]
	var hw_side: float = stations[2][5]

	# Para-choques dianteiro e traseiro + friso lateral + maçanetas cromadas (fino escuro no Muscle Car como 89zxyi.png!)
	var bumper_mat := trim_mat
	var bumper_h := 0.10 if style == VehicleStyle.MUSCLE_GOLD else 0.14
	var bumper_w := hw_side * 2.0
	_add_part("BumperFront", _body_tilt, Vector3(0.0, 0.34, z_front - 0.03), Vector3(bumper_w, bumper_h, 0.10), bumper_mat)
	_add_part("BumperRear", _body_tilt, Vector3(0.0, 0.36, z_rear + 0.03), Vector3(bumper_w, bumper_h, 0.10), bumper_mat)
	_add_part("SideRubStrip", _body_tilt, Vector3(0.0, 0.50, 0.0), Vector3(hw_side * 2.0 + 0.025, 0.055, body_len - 0.50), trim_mat)
	_add_part("LowerSkirt", _body_tilt, Vector3(0.0, 0.28, 0.0), Vector3(hw_side * 2.0 + 0.01, 0.07, body_len - 0.40), trim_mat)
	for sx_h in [-1.0, 1.0]:
		_add_part("DoorHandle", _body_tilt, Vector3(sx_h * (hw_side + 0.018), 0.78, 0.34), Vector3(0.03, 0.045, 0.16), chrome_mat)

	# Grade dianteira escura completa + friso cromado + piscas âmbar + placa (sem placa branca exagerada no Muscle!)
	var grille_w := bumper_w * (0.90 if style == VehicleStyle.MUSCLE_GOLD else 0.56)
	_add_part("Grille", _body_tilt, Vector3(0.0, 0.56, z_front - 0.01), Vector3(grille_w, 0.17, 0.05), trim_mat)
	_add_part("GrilleChrome", _body_tilt, Vector3(0.0, 0.56, z_front - 0.035), Vector3(grille_w * 0.92, 0.025, 0.02), chrome_mat)
	_add_part("TurnSigL", _body_tilt, Vector3(-bumper_w * 0.40, 0.44, z_front - 0.04), Vector3(0.14, 0.055, 0.04), amber_mat)
	_add_part("TurnSigR", _body_tilt, Vector3(bumper_w * 0.40, 0.44, z_front - 0.04), Vector3(0.14, 0.055, 0.04), amber_mat)
	if style != VehicleStyle.MUSCLE_GOLD:
		_add_part("LicensePlateF", _body_tilt, Vector3(0.0, 0.34, z_front - 0.09), Vector3(0.28, 0.10, 0.02), plate_mat)
	_add_part("LicensePlateR", _body_tilt, Vector3(0.0, 0.50, z_rear + 0.03), Vector3(0.28, 0.10, 0.02), plate_mat)

	# Retrovisores laterais (pintados na cor da carroceria nos sedans/muscle!)
	var mir_mat: Material = paint_mat if (style == VehicleStyle.MUSCLE_GOLD or style == VehicleStyle.SEDAN_BURGUNDY) else trim_mat
	_add_part("MirrorL", _body_tilt, Vector3(-hw_side - 0.08, 0.89, mirror_z), Vector3(0.14, 0.08, 0.08), mir_mat)
	_add_part("MirrorR", _body_tilt, Vector3(hw_side + 0.08, 0.89, mirror_z), Vector3(0.14, 0.08, 0.08), mir_mat)

	# Extras por modelo (faixa + estrela + giroflex da polícia, listras da van)
	if style == VehicleStyle.POLICE_CRUISER:
		var stripe_mat := PBRMaterials.make_solid(Color(0.10, 0.12, 0.16), 0.48)
		_add_part("PoliceStripe", _body_tilt, Vector3(0.0, 0.64, 0.0), Vector3(hw_side * 2.0 + 0.025, 0.10, body_len - 0.40), stripe_mat)
		_add_part("PoliceHoodBadge", _body_tilt, Vector3(0.0, 0.84, -1.48), Vector3(0.32, 0.02, 0.32), stripe_mat)
		_add_part("LightbarBase", _body_tilt, Vector3(0.0, 1.42, 0.20), Vector3(0.92, 0.06, 0.20), trim_mat)
		var red_m := PBRMaterials.make_solid(Color(0.90, 0.14, 0.12), 0.22)
		red_m.emission_enabled = true
		red_m.emission = Color(1.0, 0.15, 0.10)
		var blue_m := PBRMaterials.make_solid(Color(0.12, 0.38, 0.94), 0.22)
		blue_m.emission_enabled = true
		blue_m.emission = Color(0.15, 0.42, 1.0)
		_add_part("SirenR", _body_tilt, Vector3(-0.26, 1.47, 0.20), Vector3(0.30, 0.09, 0.18), red_m)
		_add_part("SirenB", _body_tilt, Vector3(0.26, 1.47, 0.20), Vector3(0.30, 0.09, 0.18), blue_m)
		_siren_red = OmniLight3D.new()
		_siren_red.position = Vector3(-0.35, 1.75, 0.20)
		_siren_red.light_color = Color(1.0, 0.2, 0.15)
		_siren_red.light_energy = 0.0
		_siren_red.visible = false
		_siren_red.omni_range = 8.5
		_body_tilt.add_child(_siren_red)
		_siren_blue = OmniLight3D.new()
		_siren_blue.position = Vector3(0.35, 1.75, 0.20)
		_siren_blue.light_color = Color(0.2, 0.45, 1.0)
		_siren_blue.light_energy = 0.0
		_siren_blue.visible = false
		_siren_blue.omni_range = 8.5
		_body_tilt.add_child(_siren_blue)
	elif style == VehicleStyle.DELIVERY_VAN:
		var band_b := PBRMaterials.make_solid(Color(0.16, 0.28, 0.56), 0.55)
		var band_r := PBRMaterials.make_solid(Color(0.68, 0.18, 0.16), 0.55)
		_add_part("VanStripeB", _body_tilt, Vector3(0.0, 0.74, 0.12), Vector3(hw_side * 2.0 + 0.02, 0.11, body_len - 0.72), band_b)
		_add_part("VanStripeR", _body_tilt, Vector3(0.0, 0.62, 0.12), Vector3(hw_side * 2.0 + 0.02, 0.06, body_len - 0.72), band_r)

	# Faróis dianteiros (faróis redondos duplos no Muscle Car como 89zxyi.png!) + Lanternas traseiras
	for hx in [-body_w * 0.34, body_w * 0.34]:
		var hmat := PBRMaterials.make_solid(Color(0.90, 0.90, 0.82), 0.18)
		hmat.emission = Color(1.0, 0.95, 0.76)
		hmat.emission_energy_multiplier = 2.4
		if style == VehicleStyle.MUSCLE_GOLD:
			for sub_dx in [-0.09, 0.09]:
				var hl_cyl := CylinderMesh.new()
				hl_cyl.top_radius = 0.065
				hl_cyl.bottom_radius = 0.065
				hl_cyl.height = 0.05
				hl_cyl.radial_segments = 12
				var hm_c := MeshInstance3D.new()
				hm_c.mesh = hl_cyl
				hm_c.position = Vector3(hx + sub_dx, 0.56, z_front - 0.025)
				hm_c.rotation_degrees.x = 90.0
				hm_c.material_override = hmat
				_body_tilt.add_child(hm_c)
				_headlight_meshes.append(hm_c)
		else:
			var hm := _add_part("Headlight", _body_tilt, Vector3(hx, 0.56, z_front - 0.015), Vector3(0.24, 0.13, 0.05), hmat)
			_headlight_meshes.append(hm)

		var spot := SpotLight3D.new()
		spot.position = Vector3(hx, 0.62, z_front - 0.12)
		spot.rotation_degrees.x = -9.0
		spot.light_color = Color(1.0, 0.95, 0.78)
		spot.light_energy = 5.2
		spot.spot_range = 24.0
		spot.spot_angle = 38.0
		spot.spot_attenuation = 0.80
		spot.visible = headlights_on
		_body_tilt.add_child(spot)
		_headlight_spots.append(spot)

		var tmat := PBRMaterials.make_solid(Color(0.62, 0.10, 0.09), 0.24)
		tmat.emission = Color(1.0, 0.14, 0.10)
		var tm := _add_part("Taillight", _body_tilt, Vector3(hx, 0.62, z_rear + 0.015), Vector3(0.28, 0.13, 0.05), tmat)
		_taillight_meshes.append(tm)

	# 4 Rodas encaixadas rente à caixa de roda com aros metálicos raiados texturizados (EXATO 89zxyi.png & blljb9.jpg!)
	var wheel_x := hw_side - 0.04
	for wspec in [
		[Vector3(-wheel_x, 0.32, wheel_z_front), true],
		[Vector3(wheel_x, 0.32, wheel_z_front), true],
		[Vector3(-wheel_x, 0.32, wheel_z_rear), false],
		[Vector3(wheel_x, 0.32, wheel_z_rear), false],
	]:
		var side_sign := signf(wspec[0].x)
		# Caixa de roda escura funda
		var arch := CylinderMesh.new()
		arch.top_radius = 0.39
		arch.bottom_radius = 0.39
		arch.height = 0.20
		arch.radial_segments = 16
		var arch_i := MeshInstance3D.new()
		arch_i.mesh = arch
		arch_i.position = wspec[0] + Vector3(-side_sign * 0.06, 0.03, 0.0)
		arch_i.rotation_degrees.z = 90.0
		arch_i.material_override = rubber_mat
		_body_tilt.add_child(arch_i)

		var pivot := Node3D.new()
		pivot.position = wspec[0]
		_visual_root.add_child(pivot)
		if wspec[1]:
			_front_wheels.append(pivot)

		var spin := Node3D.new()
		pivot.add_child(spin)
		_all_wheels.append(spin)

		var tire := CylinderMesh.new()
		tire.top_radius = 0.32
		tire.bottom_radius = 0.32
		tire.height = 0.23
		tire.radial_segments = 18
		var ti := MeshInstance3D.new()
		ti.mesh = tire
		ti.rotation_degrees.z = 90.0
		ti.material_override = tire_mat
		spin.add_child(ti)

		# Face metálica raiada do aro (wheel_rim.png — ZERO disco branco chapado!)
		var face_quad := QuadMesh.new()
		face_quad.size = Vector2(0.46, 0.46)
		var fqi := MeshInstance3D.new()
		fqi.mesh = face_quad
		fqi.position = Vector3(side_sign * 0.118, 0.0, 0.0)
		fqi.rotation_degrees.y = 90.0 if side_sign > 0.0 else -90.0
		fqi.material_override = rim_face_mat
		spin.add_child(fqi)


func _st_pt(st_row: Array, key: String) -> Vector3:
	var z: float = st_row[0]
	var yb: float = st_row[1]
	var ym: float = st_row[2]
	var yt: float = st_row[3]
	var hwb: float = st_row[4]
	var hwm: float = st_row[5]
	var hwt: float = st_row[6]
	match key:
		"lb": return Vector3(-hwb, yb, z)
		"lm": return Vector3(-hwm, ym, z)
		"lt": return Vector3(-hwt, yt, z)
		"rt": return Vector3(hwt, yt, z)
		"rm": return Vector3(hwm, ym, z)
		"rb": return Vector3(hwb, yb, z)
	return Vector3.ZERO


func _station_ring_12(st_row: Array) -> Array[Vector3]:
	# Perfil automotivo curvado de 12 pontos (laterais levemente abauladas, ombros arredondados e teto/capô com leve coroamento!)
	var z: float = st_row[0]
	var yb: float = st_row[1]
	var ym: float = st_row[2]
	var yt: float = st_row[3]
	var hwb: float = st_row[4]
	var hwm: float = st_row[5]
	var hwt: float = st_row[6]
	var h_span := yt - ym
	var crown := minf(0.055, h_span * 0.14 + 0.028)
	var mid_low_y := lerpf(yb, ym, 0.52)
	var mid_low_w := lerpf(hwb, hwm, 0.62) + 0.018
	var sh_y := lerpf(ym, yt, 0.24)
	var sh_w := lerpf(hwm, hwt, 0.18)
	var top_in_w := hwt * 0.60
	var top_mid_y := yt + crown
	return [
		Vector3(-hwb, yb, z),                 # 0: base esq
		Vector3(-mid_low_w, mid_low_y, z),    # 1: lateral baixa esq (abaulada)
		Vector3(-hwm, ym, z),                 # 2: linha de cintura esq
		Vector3(-sh_w, sh_y, z),              # 3: ombro/coluna esq
		Vector3(-hwt, yt, z),                 # 4: quina teto esq
		Vector3(-top_in_w, top_mid_y, z),     # 5: coroa teto esq
		Vector3(top_in_w, top_mid_y, z),      # 6: coroa teto dir
		Vector3(hwt, yt, z),                  # 7: quina teto dir
		Vector3(sh_w, sh_y, z),               # 8: ombro/coluna dir
		Vector3(hwm, ym, z),                  # 9: linha de cintura dir
		Vector3(mid_low_w, mid_low_y, z),     # 10: lateral baixa dir (abaulada)
		Vector3(hwb, yb, z),                  # 11: base dir
	]


func _build_lofted_hull(stations: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# V = 0 no topo do teto/capô, V = 0.52 na linha de cintura, V = 1.0 na saia inferior!
	var v_ring := [1.0, 0.78, 0.52, 0.34, 0.14, 0.02, 0.02, 0.14, 0.34, 0.52, 0.78, 1.0]
	var n_st := stations.size()
	var rings: Array = []
	for s in stations:
		rings.append(_station_ring_12(s))

	# Corpo principal com smooth group 0 + indexação para normais suaves automotivas (ZERO faceta plana de papel!)
	st.set_smooth_group(0)
	for i in range(n_st - 1):
		var ra: Array[Vector3] = rings[i]
		var rb: Array[Vector3] = rings[i + 1]
		var ua := float(i) / float(n_st - 1)
		var ub := float(i + 1) / float(n_st - 1)
		for k in range(12):
			var kn := (k + 1) % 12
			var p0: Vector3 = ra[k]
			var p1: Vector3 = ra[kn]
			var p2: Vector3 = rb[kn]
			var p3: Vector3 = rb[k]
			var v0: float = v_ring[k]
			var v1: float = v_ring[kn]
			st.set_uv(Vector2(ua, v0)); st.add_vertex(p0)
			st.set_uv(Vector2(ua, v1)); st.add_vertex(p1)
			st.set_uv(Vector2(ub, v1)); st.add_vertex(p2)
			st.set_uv(Vector2(ua, v0)); st.add_vertex(p0)
			st.set_uv(Vector2(ub, v1)); st.add_vertex(p2)
			st.set_uv(Vector2(ub, v0)); st.add_vertex(p3)

	# Tampa dianteira (-Z) com smooth group separado (aresta frontal nítida!)
	st.set_smooth_group(1)
	var r_first: Array[Vector3] = rings[0]
	var first_s: Array = stations[0]
	var cf := Vector3(0.0, (first_s[1] + first_s[3]) * 0.5, first_s[0])
	for k in range(12):
		var kn := (k + 1) % 12
		st.set_uv(Vector2(0.02, 0.55)); st.add_vertex(cf)
		st.set_uv(Vector2(0.02, v_ring[kn])); st.add_vertex(r_first[kn])
		st.set_uv(Vector2(0.02, v_ring[k])); st.add_vertex(r_first[k])

	# Tampa traseira (+Z) com smooth group separado
	st.set_smooth_group(2)
	var r_last: Array[Vector3] = rings[n_st - 1]
	var last_s: Array = stations[n_st - 1]
	var cr := Vector3(0.0, (last_s[1] + last_s[3]) * 0.5, last_s[0])
	for k in range(12):
		var kn := (k + 1) % 12
		st.set_uv(Vector2(0.98, 0.55)); st.add_vertex(cr)
		st.set_uv(Vector2(0.98, v_ring[k])); st.add_vertex(r_last[k])
		st.set_uv(Vector2(0.98, v_ring[kn])); st.add_vertex(r_last[kn])

	st.index()
	st.generate_normals()
	return st.commit()


func _add_side_window_strip(stations: Array, idx_f_bot: int, idx_f_top: int, idx_r_top: int, idx_r_bot: int, b_pillar_z: float, glass_mat: Material, frame_mat: Material) -> void:
	# Constrói 2 janelas laterais (dianteira e traseira separadas pela coluna B) 100% conformais à inclinação da cabine!
	var s_fb: Array = stations[idx_f_bot]
	var s_ft: Array = stations[idx_f_top]
	var s_rt: Array = stations[idx_r_top]
	var s_rb: Array = stations[idx_r_bot]
	var z_mid_f := b_pillar_z - 0.045
	var z_mid_r := b_pillar_z + 0.045

	for side_x in [-1.0, 1.0]:
		var xb_f: float = side_x * s_fb[5]
		var xt_f: float = side_x * s_ft[6]
		var xb_r: float = side_x * s_rb[5]
		var xt_r: float = side_x * s_rt[6]
		var yb: float = s_ft[2] + 0.035
		var yt: float = s_ft[3] - 0.065

		# Vidro lateral dianteiro (acompanha coluna A até coluna B)
		var f_b0 := Vector3(xb_f, yb, s_fb[0] + 0.14)
		var f_t0 := Vector3(xt_f, yt, s_ft[0] + 0.05)
		var f_t1 := Vector3(xt_f, yt, z_mid_f)
		var f_b1 := Vector3(xb_f, yb, z_mid_f)

		# Vidro lateral traseiro (acompanha coluna B até coluna C)
		var r_b0 := Vector3(xb_r, yb, z_mid_r)
		var r_t0 := Vector3(xt_r, yt, z_mid_r)
		var r_t1 := Vector3(xt_r, yt, s_rt[0] - 0.05)
		var r_b1 := Vector3(xb_r, yb, s_rb[0] - 0.16)

		if side_x > 0.0:
			_add_flush_glass_quad(f_b1, f_t1, f_t0, f_b0, glass_mat, frame_mat, 0.02, 0.02)
			_add_flush_glass_quad(r_b1, r_t1, r_t0, r_b0, glass_mat, frame_mat, 0.02, 0.02)
		else:
			_add_flush_glass_quad(f_b0, f_t0, f_t1, f_b1, glass_mat, frame_mat, 0.02, 0.02)
			_add_flush_glass_quad(r_b0, r_t0, r_t1, r_b1, glass_mat, frame_mat, 0.02, 0.02)


func _add_curved_glass_quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, glass_mat: Material, frame_mat: Material, inset_u: float, inset_v: float, crown_h: float) -> void:
	# Gera para-brisa / vidro traseiro levemente curvado em 3 faixas que acompanha a coroa do casco de 12 pontos (ZERO vidro afundado!)
	var nrm := (p2 - p0).cross(p1 - p0).normalized()
	if nrm.length_squared() < 0.001:
		return
	var frame_pts := _inset_quad(p0, p1, p2, p3, inset_u * 0.65, inset_v * 0.65, nrm * 0.015)
	var glass_pts := _inset_quad(p0, p1, p2, p3, inset_u + 0.024, inset_v + 0.024, nrm * 0.024)
	_emit_curved_glass_mesh("WinRubberCurved", frame_pts, frame_mat, crown_h)
	_emit_curved_glass_mesh("WinGlassCurved", glass_pts, glass_mat, crown_h)


func _emit_curved_glass_mesh(mname: String, pts: Array[Vector3], mat: Material, crown_h: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var us := [0.0, 0.22, 0.78, 1.0]
	var lifts := [0.0, crown_h, crown_h, 0.0]
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in range(4):
		var u: float = us[i]
		var ly: float = lifts[i]
		bot.append(pts[0].lerp(pts[1], u) + Vector3(0.0, ly, 0.0))
		top.append(pts[3].lerp(pts[2], u) + Vector3(0.0, ly, 0.0))
	for i in range(3):
		var ua: float = us[i]
		var ub: float = us[i + 1]
		st.set_uv(Vector2(ua, 1.0)); st.add_vertex(bot[i])
		st.set_uv(Vector2(ub, 1.0)); st.add_vertex(bot[i + 1])
		st.set_uv(Vector2(ub, 0.0)); st.add_vertex(top[i + 1])
		st.set_uv(Vector2(ua, 1.0)); st.add_vertex(bot[i])
		st.set_uv(Vector2(ub, 0.0)); st.add_vertex(top[i + 1])
		st.set_uv(Vector2(ua, 0.0)); st.add_vertex(top[i])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = st.commit()
	mi.material_override = mat
	_body_tilt.add_child(mi)


func _add_flush_glass_quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, glass_mat: Material, frame_mat: Material, inset_u: float, inset_v: float) -> void:
	# Calcula a normal externa do plano (CW: -(p1-p0)x(p2-p0)) e gera moldura preta + vidro 100% colado!
	var nrm := (p2 - p0).cross(p1 - p0).normalized()
	if nrm.length_squared() < 0.001:
		return

	var frame_pts := _inset_quad(p0, p1, p2, p3, inset_u * 0.72, inset_v * 0.72, nrm * 0.018)
	var glass_pts := _inset_quad(p0, p1, p2, p3, inset_u + 0.028, inset_v + 0.028, nrm * 0.026)

	_emit_quad_mesh("WinRubber", frame_pts, frame_mat)
	_emit_quad_mesh("WinGlass", glass_pts, glass_mat)


func _inset_quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, iu: float, iv: float, offset: Vector3) -> Array[Vector3]:
	var b0 := p0.lerp(p1, iu)
	var b1 := p1.lerp(p0, iu)
	var t1 := p2.lerp(p3, iu)
	var t0 := p3.lerp(p2, iu)
	return [
		b0.lerp(t0, iv) + offset,
		b1.lerp(t1, iv) + offset,
		t1.lerp(b1, iv) + offset,
		t0.lerp(b0, iv) + offset,
	]


func _emit_quad_mesh(mname: String, pts: Array[Vector3], mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(pts[0])
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(pts[1])
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(pts[2])
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(pts[0])
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(pts[2])
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(pts[3])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = st.commit()
	mi.material_override = mat
	_body_tilt.add_child(mi)


func _add_part(part_name: String, parent_node: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = sz
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	parent_node.add_child(inst)
	return inst


func _make_car_shadow_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var box_d := maxf(absf(nx), absf(ny))
			var alpha := clampf(1.0 - smoothstep(0.56, 0.98, box_d), 0.0, 1.0) * 0.56
			img.set_pixel(x, y, Color(0.02, 0.02, 0.03, alpha))
	return ImageTexture.create_from_image(img)
