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


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 4
	_build_vehicle()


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
	return "Veículo"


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
			if is_instance_valid(_siren_blue):
				_siren_blue.light_energy = 0.0
	return headlights_on


func honk_horn() -> void:
	noise_emitted.emit(global_position, 28.0)


func refuel(amount: float) -> void:
	fuel = clampf(fuel + amount, 0.0, 100.0)


func drive_step(delta: float, throttle: float, steer: float, handbrake: bool) -> void:
	var has_fuel := fuel > 0.1
	var braking := false

	if not is_occupied:
		throttle = 0.0
		steer = 0.0
		handbrake = true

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
			vehicle_impact.emit(clampf(absf(prev_speed) / 10.0, 0.2, 1.0))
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
		if is_instance_valid(_siren_blue):
			_siren_blue.light_energy = 0.0 if red_on else 2.6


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

	# Sombra suave de contato no chão (sempre ancorada sob o carro!)
	var shadow := MeshInstance3D.new()
	var squad := QuadMesh.new()
	squad.size = Vector2(body_w + 0.75, body_len + 0.72)
	shadow.mesh = squad
	shadow.rotation_degrees.x = -90.0
	shadow.position = Vector3(0.0, 0.022, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = _make_car_shadow_tex()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = smat
	_visual_root.add_child(shadow)

	_body_tilt = Node3D.new()
	_body_tilt.name = "BodyTilt"
	_visual_root.add_child(_body_tilt)

	# Materiais limpos calibrados em tg7l36.jpg (sem grade no teto, vidro azul-prata claro reflexivo!)
	var paint_mat := PBRMaterials.make_pbr(paint_prefix, Vector3(1.0, 1.0, 1.0), 0.35, 0.0)
	paint_mat.metallic = 0.14
	var trim_mat := PBRMaterials.make_solid(Color(0.11, 0.11, 0.12), 0.80, 0.10)
	var rubber_mat := PBRMaterials.make_solid(Color(0.08, 0.08, 0.09), 0.88, 0.05)
	var glass_mat := PBRMaterials.make_solid(Color(0.50, 0.56, 0.60), 0.16, 0.32)
	var chrome_mat := PBRMaterials.make_solid(Color(0.78, 0.80, 0.82), 0.25, 0.72)
	var plate_mat := PBRMaterials.make_solid(Color(0.90, 0.90, 0.86), 0.58)
	var amber_mat := PBRMaterials.make_solid(Color(0.86, 0.48, 0.08), 0.25)
	var tire_mat := PBRMaterials.make_solid(Color(0.10, 0.10, 0.11), 0.90)
	var rim_mat := PBRMaterials.make_solid(Color(0.78, 0.79, 0.76), 0.35, 0.45)
	var hub_mat := PBRMaterials.make_solid(Color(0.22, 0.22, 0.24), 0.55)

	# === CARROCERIA ESCULPIDA CONTÍNUA (LOFTED HULL + VIDROS CONFORMAIS 100% ENCAIXADOS!) ===
	# Cada estação: [z, y_bot, y_belt, y_top, hw_bot, hw_belt, hw_top]
	var stations: Array = []
	var glass_quads: Array = [] # [p0, p1, p2, p3, inset_u, inset_v, add_b_pillar]

	match style:
		VehicleStyle.PICKUP_RED:
			# Hatchback vermelho 3 portas idêntico ao de tg7l36.jpg!
			stations = [
				[-2.04, 0.28, 0.56, 0.60, 0.78, 0.80, 0.72],
				[-1.92, 0.26, 0.72, 0.75, 0.84, 0.86, 0.79],
				[-0.86, 0.26, 0.84, 0.87, 0.85, 0.86, 0.82],
				[-0.22, 0.26, 0.86, 1.38, 0.85, 0.86, 0.67],
				[ 1.06, 0.26, 0.87, 1.38, 0.85, 0.86, 0.67],
				[ 1.88, 0.26, 0.88, 0.92, 0.84, 0.85, 0.80],
				[ 2.04, 0.28, 0.74, 0.78, 0.79, 0.81, 0.74],
			]
			# Para-brisa dianteiro (estação 2 -> 3, topo), vidro traseiro hatch (4 -> 5, topo), laterais (2->3->4->5)
			glass_quads = [
				[_st_pt(stations[2], "lt"), _st_pt(stations[2], "rt"), _st_pt(stations[3], "rt"), _st_pt(stations[3], "lt"), 0.08, 0.07],
				[_st_pt(stations[4], "lt"), _st_pt(stations[4], "rt"), _st_pt(stations[5], "rt"), _st_pt(stations[5], "lt"), 0.09, 0.08],
			]
			_add_side_window_strip(stations, 2, 3, 4, 5, 0.42, glass_mat, rubber_mat)

		VehicleStyle.SEDAN_BLUE, VehicleStyle.POLICE_CRUISER:
			# Sedan clássico 3 volumes (capô inclinado + cabine + porta-malas reto)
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

	# Constrói malha única contínua da carroceria!
	var hull := MeshInstance3D.new()
	hull.name = "SculptedHull"
	hull.mesh = _build_lofted_hull(stations)
	hull.material_override = paint_mat
	_body_tilt.add_child(hull)

	# Adiciona para-brisa e vidro traseiro perfeitamente colados ao plano inclinado
	for gq in glass_quads:
		_add_flush_glass_quad(gq[0], gq[1], gq[2], gq[3], glass_mat, rubber_mat, gq[4], gq[5])

	# === DETALHES AUTOMOTIVOS (PARA-CHOQUES, FRISO LATERAL, GRADE, RETROVISORES, PLACAS) ===
	var z_front: float = stations[0][0]
	var z_rear: float = stations[stations.size() - 1][0]
	var hw_side: float = stations[2][5]

	# Para-choques dianteiro e traseiro pretos foscos integrados + friso lateral contínuo (tg7l36!)
	_add_part("BumperFront", _body_tilt, Vector3(0.0, 0.34, z_front - 0.04), Vector3(body_w - 0.02, 0.18, 0.14), trim_mat)
	_add_part("BumperRear", _body_tilt, Vector3(0.0, 0.36, z_rear + 0.04), Vector3(body_w - 0.02, 0.18, 0.14), trim_mat)
	_add_part("SideRubStrip", _body_tilt, Vector3(0.0, 0.50, 0.0), Vector3(hw_side * 2.0 + 0.03, 0.075, body_len - 0.42), trim_mat)
	_add_part("LowerSkirt", _body_tilt, Vector3(0.0, 0.29, 0.0), Vector3(hw_side * 2.0 + 0.01, 0.08, body_len - 0.36), trim_mat)

	# Grade dianteira com friso cromado + piscas âmbar + placa (tg7l36!)
	_add_part("Grille", _body_tilt, Vector3(0.0, 0.58, z_front - 0.005), Vector3(body_w * 0.48, 0.16, 0.05), trim_mat)
	_add_part("GrilleChrome", _body_tilt, Vector3(0.0, 0.58, z_front - 0.025), Vector3(body_w * 0.46, 0.03, 0.02), chrome_mat)
	_add_part("TurnSigL", _body_tilt, Vector3(-body_w * 0.39, 0.45, z_front - 0.05), Vector3(0.16, 0.07, 0.05), amber_mat)
	_add_part("TurnSigR", _body_tilt, Vector3(body_w * 0.39, 0.45, z_front - 0.05), Vector3(0.16, 0.07, 0.05), amber_mat)
	_add_part("LicensePlateF", _body_tilt, Vector3(0.0, 0.34, z_front - 0.115), Vector3(0.32, 0.12, 0.02), plate_mat)
	_add_part("LicensePlateR", _body_tilt, Vector3(0.0, 0.50, z_rear + 0.03), Vector3(0.32, 0.12, 0.02), plate_mat)

	# Retrovisores laterais discretos
	_add_part("MirrorL", _body_tilt, Vector3(-hw_side - 0.08, 0.90, mirror_z), Vector3(0.15, 0.09, 0.09), trim_mat)
	_add_part("MirrorR", _body_tilt, Vector3(hw_side + 0.08, 0.90, mirror_z), Vector3(0.15, 0.09, 0.09), trim_mat)

	# Extras por modelo (faixa + giroflex da polícia, listras da van)
	if style == VehicleStyle.POLICE_CRUISER:
		var stripe_mat := PBRMaterials.make_solid(Color(0.13, 0.24, 0.54), 0.45)
		_add_part("PoliceStripe", _body_tilt, Vector3(0.0, 0.64, 0.0), Vector3(hw_side * 2.0 + 0.025, 0.11, body_len - 0.40), stripe_mat)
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
		_siren_red.omni_range = 8.5
		_body_tilt.add_child(_siren_red)
		_siren_blue = OmniLight3D.new()
		_siren_blue.position = Vector3(0.35, 1.75, 0.20)
		_siren_blue.light_color = Color(0.2, 0.45, 1.0)
		_siren_blue.light_energy = 0.0
		_siren_blue.omni_range = 8.5
		_body_tilt.add_child(_siren_blue)
	elif style == VehicleStyle.DELIVERY_VAN:
		var band_b := PBRMaterials.make_solid(Color(0.16, 0.28, 0.56), 0.55)
		var band_r := PBRMaterials.make_solid(Color(0.68, 0.18, 0.16), 0.55)
		_add_part("VanStripeB", _body_tilt, Vector3(0.0, 0.74, 0.12), Vector3(hw_side * 2.0 + 0.02, 0.11, body_len - 0.72), band_b)
		_add_part("VanStripeR", _body_tilt, Vector3(0.0, 0.62, 0.12), Vector3(hw_side * 2.0 + 0.02, 0.06, body_len - 0.72), band_r)

	# Faróis dianteiros (malha + SpotLight3D real) + Lanternas traseiras
	for hx in [-body_w * 0.34, body_w * 0.34]:
		var hmat := PBRMaterials.make_solid(Color(0.95, 0.94, 0.84), 0.20)
		hmat.emission = Color(1.0, 0.95, 0.76)
		hmat.emission_energy_multiplier = 2.4
		var hm := _add_part("Headlight", _body_tilt, Vector3(hx, 0.58, z_front - 0.01), Vector3(0.26, 0.14, 0.05), hmat)
		_headlight_meshes.append(hm)

		var spot := SpotLight3D.new()
		spot.position = Vector3(hx, 0.62, z_front - 0.12)
		spot.rotation_degrees.x = -9.0
		spot.light_color = Color(1.0, 0.95, 0.78)
		spot.light_energy = 4.6
		spot.spot_range = 24.0
		spot.spot_angle = 36.0
		spot.spot_attenuation = 0.85
		spot.visible = headlights_on
		_body_tilt.add_child(spot)
		_headlight_spots.append(spot)

		var tmat := PBRMaterials.make_solid(Color(0.68, 0.11, 0.10), 0.24)
		tmat.emission = Color(1.0, 0.14, 0.10)
		var tm := _add_part("Taillight", _body_tilt, Vector3(hx, 0.62, z_rear + 0.01), Vector3(0.28, 0.13, 0.05), tmat)
		_taillight_meshes.append(tm)

	# 4 Rodas encaixadas rente à caixa de roda (com calota branca estilo anos 80 de tg7l36!)
	var wheel_x := hw_side - 0.03
	for wspec in [
		[Vector3(-wheel_x, 0.32, wheel_z_front), true],
		[Vector3(wheel_x, 0.32, wheel_z_front), true],
		[Vector3(-wheel_x, 0.32, wheel_z_rear), false],
		[Vector3(wheel_x, 0.32, wheel_z_rear), false],
	]:
		# Caixa de roda escura sutil atrás do pneu
		var arch := CylinderMesh.new()
		arch.top_radius = 0.38
		arch.bottom_radius = 0.38
		arch.height = 0.18
		arch.radial_segments = 14
		var arch_i := MeshInstance3D.new()
		arch_i.mesh = arch
		arch_i.position = wspec[0] + Vector3(-signf(wspec[0].x) * 0.06, 0.02, 0.0)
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
		tire.height = 0.22
		tire.radial_segments = 16
		var ti := MeshInstance3D.new()
		ti.mesh = tire
		ti.rotation_degrees.z = 90.0
		ti.material_override = tire_mat
		spin.add_child(ti)

		var rim := CylinderMesh.new()
		rim.top_radius = 0.19
		rim.bottom_radius = 0.19
		rim.height = 0.235
		rim.radial_segments = 14
		var ri := MeshInstance3D.new()
		ri.mesh = rim
		ri.rotation_degrees.z = 90.0
		ri.material_override = rim_mat
		spin.add_child(ri)

		var hub := CylinderMesh.new()
		hub.top_radius = 0.065
		hub.bottom_radius = 0.065
		hub.height = 0.245
		hub.radial_segments = 10
		var hi := MeshInstance3D.new()
		hi.mesh = hub
		hi.rotation_degrees.z = 90.0
		hi.material_override = hub_mat
		spin.add_child(hi)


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


func _build_lofted_hull(stations: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var keys := ["lb", "lm", "lt", "rt", "rm", "rb"]
	# V = 0 no teto (pintura limpa), V = 0.55 na linha de cintura, V = 1.0 na saia inferior (sujeira de estrada!)
	var v_ring := [1.0, 0.52, 0.04, 0.04, 0.52, 1.0]
	var n_st := stations.size()

	for i in range(n_st - 1):
		var a: Array = stations[i]
		var b: Array = stations[i + 1]
		var ua := float(i) / float(n_st - 1)
		var ub := float(i + 1) / float(n_st - 1)
		for k in range(6):
			var kn := (k + 1) % 6
			var p0 := _st_pt(a, keys[k])
			var p1 := _st_pt(a, keys[kn])
			var p2 := _st_pt(b, keys[kn])
			var p3 := _st_pt(b, keys[k])
			var v0: float = v_ring[k]
			var v1: float = v_ring[kn]
			# CW garantido olhando de fora!
			st.set_uv(Vector2(ua, v0)); st.add_vertex(p0)
			st.set_uv(Vector2(ua, v1)); st.add_vertex(p1)
			st.set_uv(Vector2(ub, v1)); st.add_vertex(p2)
			st.set_uv(Vector2(ua, v0)); st.add_vertex(p0)
			st.set_uv(Vector2(ub, v1)); st.add_vertex(p2)
			st.set_uv(Vector2(ub, v0)); st.add_vertex(p3)

	# Tampa dianteira (-Z) e traseira (+Z)
	var first_s: Array = stations[0]
	var cf := Vector3(0.0, (first_s[1] + first_s[3]) * 0.5, first_s[0])
	for k in range(6):
		var kn := (k + 1) % 6
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(cf)
		st.set_uv(Vector2(0.5, v_ring[kn])); st.add_vertex(_st_pt(first_s, keys[kn]))
		st.set_uv(Vector2(0.5, v_ring[k])); st.add_vertex(_st_pt(first_s, keys[k]))

	var last_s: Array = stations[n_st - 1]
	var cr := Vector3(0.0, (last_s[1] + last_s[3]) * 0.5, last_s[0])
	for k in range(6):
		var kn := (k + 1) % 6
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(cr)
		st.set_uv(Vector2(0.5, v_ring[k])); st.add_vertex(_st_pt(last_s, keys[k]))
		st.set_uv(Vector2(0.5, v_ring[kn])); st.add_vertex(_st_pt(last_s, keys[kn]))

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


func _add_flush_glass_quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, glass_mat: Material, frame_mat: Material, inset_u: float, inset_v: float) -> void:
	# Calcula a normal externa do plano (CW: -(p1-p0)x(p2-p0)) e gera moldura preta + vidro 100% colado!
	var nrm := (p2 - p0).cross(p1 - p0).normalized()
	if nrm.length_squared() < 0.001:
		return

	var frame_pts := _inset_quad(p0, p1, p2, p3, inset_u * 0.72, inset_v * 0.72, nrm * 0.011)
	var glass_pts := _inset_quad(p0, p1, p2, p3, inset_u + 0.028, inset_v + 0.028, nrm * 0.018)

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
