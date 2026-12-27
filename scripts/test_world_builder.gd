@tool
class_name TestWorldBuilder
extends Node3D

var cutaway_nodes: Array[Node3D] = []
var cabin_bounds: AABB = AABB(Vector3(-8.2, -0.5, -7.8), Vector3(6.8, 4.5, 5.8))
var cabin_lamp: OmniLight3D
var rain_particles: GPUParticles3D
var dummies: Array[TestDummy] = []

var _world_root: Node3D
var _cutaway_active: bool = false
var _cutaway_alpha: float = 1.0


func _ready() -> void:
	_build_world()


func update_cutaway(player_pos: Vector3, delta: float) -> void:
	var inside := cabin_bounds.has_point(player_pos)
	# Também ativa o corte quando o jogador passa imediatamente atrás das paredes frontais da cabana
	var behind_front := (
		player_pos.x > cabin_bounds.position.x - 0.6
		and player_pos.x < cabin_bounds.end.x + 1.8
		and player_pos.z > cabin_bounds.position.z - 0.6
		and player_pos.z < cabin_bounds.end.z + 1.8
	)
	_cutaway_active = inside or (behind_front and player_pos.x < cabin_bounds.end.x + 0.5 and player_pos.z < cabin_bounds.end.z + 0.5)

	var target := 0.0 if _cutaway_active else 1.0
	_cutaway_alpha = lerpf(_cutaway_alpha, target, 1.0 - exp(-10.0 * delta))

	for node in cutaway_nodes:
		if not is_instance_valid(node):
			continue
		node.visible = _cutaway_alpha > 0.05
		for child in node.get_children():
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
				var mat := mi.material_override as StandardMaterial3D
				if mat:
					mat.albedo_color.a = _cutaway_alpha


func set_rain_enabled(enabled: bool) -> void:
	if is_instance_valid(rain_particles):
		rain_particles.emitting = enabled
		rain_particles.visible = enabled
	if is_instance_valid(cabin_lamp):
		cabin_lamp.light_energy = 2.6 if enabled else 0.9


func _build_world() -> void:
	var existing := get_node_or_null("WorldRoot")
	if existing:
		existing.free()

	cutaway_nodes.clear()
	dummies.clear()

	_world_root = Node3D.new()
	_world_root.name = "WorldRoot"
	add_child(_world_root)

	var mats := _build_world_materials()

	# === CHÃO PRINCIPAL (grama estilo Project Zomboid) ===
	_add_static_box(
		"GroundGrass",
		_world_root,
		Vector3(0.0, -0.25, 0.0),
		Vector3(34.0, 0.5, 34.0),
		mats["grass"],
		true
	)

	# === ESTRADA DE ASFALTO E CALÇADA (estilo Foto 2 e 3) ===
	_add_box_visual("RoadAsphalt", _world_root, Vector3(0.0, 0.004, -12.0), Vector3(34.0, 0.008, 5.2), mats["road"])
	_add_box_visual("Sidewalk", _world_root, Vector3(0.0, 0.006, -9.1), Vector3(34.0, 0.012, 0.9), mats["concrete"])
	_add_box_visual("GravelPath", _world_root, Vector3(1.5, 0.005, -3.5), Vector3(2.4, 0.010, 11.2), mats["gravel"])

	# === HORTA / CANTEIROS DE TERRA (estilo Foto 3) ===
	_build_garden_plot(Vector3(6.2, 0.0, -4.5), Vector3(4.2, 0.03, 2.2), mats)
	_build_garden_plot(Vector3(6.2, 0.0, -1.5), Vector3(4.2, 0.03, 2.2), mats)

	# === CABANA DE MADEIRA COM CORTE DE TETO/PAREDES (estilo Foto 1) ===
	_build_survivor_cabin(Vector3(-4.8, 0.0, -4.9), mats)

	# === CERCA DE MADEIRA DO QUINTAL (estilo Foto 2 e 3) ===
	_build_fence_line(Vector3(-10.5, 0.0, -8.5), Vector3(-0.2, 0.0, -8.5), mats["fence"])
	_build_fence_line(Vector3(3.2, 0.0, -8.5), Vector3(10.5, 0.0, -8.5), mats["fence"])
	_build_fence_line(Vector3(-10.5, 0.0, -8.5), Vector3(-10.5, 0.0, 8.5), mats["fence"])
	_build_fence_line(Vector3(10.5, 0.0, -8.5), Vector3(10.5, 0.0, 8.5), mats["fence"])
	_build_fence_line(Vector3(-10.5, 0.0, 8.5), Vector3(10.5, 0.0, 8.5), mats["fence"])

	# === BARRIS DE CHUVA, CAIXOTES E MESA EXTERNA ===
	_add_barrel(Vector3(3.8, 0.0, -7.8), mats)
	_add_barrel(Vector3(4.7, 0.0, -7.8), mats)
	_add_static_box("YardCrate1", _world_root, Vector3(-1.4, 0.42, 3.6), Vector3(0.85, 0.84, 0.85), mats["crate"], true)
	_add_static_box("YardCrate2", _world_root, Vector3(-2.35, 0.42, 3.8), Vector3(0.85, 0.84, 0.85), mats["crate"], true)
	_add_static_box("YardCrateTop", _world_root, Vector3(-1.85, 1.24, 3.7), Vector3(0.78, 0.78, 0.78), mats["crate"], true)

	# === ÁRVORES LOW-POLY NO PERÍMETRO ===
	_build_tree(Vector3(-8.8, 0.0, 5.8), 1.15, mats)
	_build_tree(Vector3(8.5, 0.0, 5.2), 1.0, mats)
	_build_tree(Vector3(8.8, 0.0, -6.6), 0.92, mats)
	_build_tree(Vector3(-12.6, 0.0, -2.5), 1.22, mats)
	_build_tree(Vector3(12.4, 0.0, 1.5), 1.10, mats)

	# === BONECOS DE TREINO INTERATIVOS (para testar ataque e empurrão!) ===
	_spawn_dummy(Vector3(2.8, 0.0, 2.2))
	_spawn_dummy(Vector3(4.4, 0.0, 0.8))

	# === CHUVA (ativada no preset Noite Chuvosa) ===
	_build_rain_particles()


func _build_survivor_cabin(center: Vector3, mats: Dictionary) -> void:
	var w := 6.4
	var d := 5.4
	var wall_h := 2.75
	var t := 0.18

	cabin_bounds = AABB(
		Vector3(center.x - w * 0.5, -0.5, center.z - d * 0.5),
		Vector3(w, wall_h + 1.5, d)
	)

	var cabin := Node3D.new()
	cabin.name = "SurvivorCabin"
	cabin.position = center
	_world_root.add_child(cabin)

	# Piso de tábuas de madeira (estilo Foto 1)
	_add_box_visual("WoodFloor", cabin, Vector3(0.0, 0.006, 0.0), Vector3(w, 0.012, d), mats["wood_floor"])

	# Paredes traseiras (-X e -Z): sempre visíveis na câmera isométrica
	_add_static_box("WallBackZ", cabin, Vector3(0.0, wall_h * 0.5, -d * 0.5 + t * 0.5), Vector3(w, wall_h, t), mats["wood_wall"], true)
	_add_static_box("WallBackX", cabin, Vector3(-w * 0.5 + t * 0.5, wall_h * 0.5, 0.0), Vector3(t, wall_h, d), mats["wood_wall"], true)

	# Paredes frontais (+X com porta aberta e +Z) — entram no grupo de Cutaway!
	var cutaway_group := Node3D.new()
	cutaway_group.name = "CutawayFrontAndRoof"
	cabin.add_child(cutaway_group)
	cutaway_nodes.append(cutaway_group)

	# Parede frontal +Z (com corte transparente quando o jogador entra)
	_add_cutaway_wall("WallFrontZ", cutaway_group, Vector3(0.0, wall_h * 0.5, d * 0.5 - t * 0.5), Vector3(w, wall_h, t), mats["wood_wall_fade"])
	# Parede frontal +X com vão de porta no centro (largura porta = 1.4m)
	_add_cutaway_wall("WallFrontXLeft", cutaway_group, Vector3(w * 0.5 - t * 0.5, wall_h * 0.5, -1.7), Vector3(t, wall_h, 2.0), mats["wood_wall_fade"])
	_add_cutaway_wall("WallFrontXRight", cutaway_group, Vector3(w * 0.5 - t * 0.5, wall_h * 0.5, 1.7), Vector3(t, wall_h, 2.0), mats["wood_wall_fade"])
	_add_cutaway_wall("DoorHeader", cutaway_group, Vector3(w * 0.5 - t * 0.5, wall_h - 0.35, 0.0), Vector3(t, 0.70, 1.4), mats["wood_wall_fade"])

	# Colisores fixos das paredes frontais (sempre bloqueiam fisicamente, exceto vão da porta)
	_add_collider_only("ColFrontZ", cabin, Vector3(0.0, wall_h * 0.5, d * 0.5 - t * 0.5), Vector3(w, wall_h, t))
	_add_collider_only("ColFrontXLeft", cabin, Vector3(w * 0.5 - t * 0.5, wall_h * 0.5, -1.7), Vector3(t, wall_h, 2.0))
	_add_collider_only("ColFrontXRight", cabin, Vector3(w * 0.5 - t * 0.5, wall_h * 0.5, 1.7), Vector3(t, wall_h, 2.0))

	# Telhado escuro inclinado (estilo Foto 2 e 3)
	var roof_inst := _add_box_visual("RoofPanel", cutaway_group, Vector3(0.0, wall_h + 0.16, 0.0), Vector3(w + 0.5, 0.22, d + 0.5), mats["roof_fade"])
	roof_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# === PROPS INTERNOS (inspirados na Foto 1) ===
	# Mesa de trabalho
	_add_static_box("WorkTableTop", cabin, Vector3(-1.3, 0.78, -1.4), Vector3(1.8, 0.10, 0.9), mats["wood_table"], true)
	for lx in [-0.8, 0.8]:
		for lz in [-0.36, 0.36]:
			_add_box_visual("TableLeg", cabin, Vector3(-1.3 + lx, 0.39, -1.4 + lz), Vector3(0.09, 0.78, 0.09), mats["wood_table"])

	# Abajur com luz quente na mesa (Foto 1!)
	_add_box_visual("LampBase", cabin, Vector3(-0.8, 0.94, -1.4), Vector3(0.14, 0.22, 0.14), mats["dark_metal"])
	var shade := CylinderMesh.new()
	shade.top_radius = 0.11
	shade.bottom_radius = 0.18
	shade.height = 0.22
	var shade_inst := MeshInstance3D.new()
	shade_inst.mesh = shade
	shade_inst.position = Vector3(-0.8, 1.14, -1.4)
	shade_inst.material_override = mats["lamp_shade"]
	cabin.add_child(shade_inst)

	cabin_lamp = OmniLight3D.new()
	cabin_lamp.name = "CabinLampLight"
	cabin_lamp.position = Vector3(-0.8, 1.45, -1.4)
	cabin_lamp.light_color = Color(1.0, 0.84, 0.58)
	cabin_lamp.light_energy = 0.9
	cabin_lamp.omni_range = 7.5
	cabin.add_child(cabin_lamp)

	# Caixa de ferramentas vermelha (Foto 1!)
	_add_box_visual("RedToolbox", cabin, Vector3(-1.85, 0.95, -1.35), Vector3(0.46, 0.24, 0.24), mats["red_toolbox"])

	# Tábuas espalhadas no chão (Foto 1!)
	for plank_data in [
		[Vector3(0.3, 0.032, 0.2), 18.0],
		[Vector3(0.6, 0.032, 0.5), -32.0],
		[Vector3(-0.5, 0.032, 0.9), 52.0],
	]:
		var p := _add_box_visual("FloorPlank", cabin, plank_data[0], Vector3(1.15, 0.04, 0.14), mats["wood_table"])
		p.rotation_degrees.y = plank_data[1]

	# Caixote no canto da cabana
	_add_static_box("CabinCrate", cabin, Vector3(-2.4, 0.44, 1.6), Vector3(0.9, 0.88, 0.9), mats["crate"], true)


func _build_garden_plot(center: Vector3, size: Vector3, mats: Dictionary) -> void:
	_add_box_visual("GardenBorder", _world_root, center + Vector3(0.0, 0.03, 0.0), size + Vector3(0.18, 0.0, 0.18), mats["wood_table"])
	_add_box_visual("GardenSoil", _world_root, center + Vector3(0.0, 0.045, 0.0), size, mats["dirt"])


func _build_fence_line(start_pos: Vector3, end_pos: Vector3, mat: Material) -> void:
	var diff := end_pos - start_pos
	var length := diff.length()
	if length < 0.2:
		return
	var mid := (start_pos + end_pos) * 0.5
	var angle := atan2(diff.x, diff.z)

	var body := StaticBody3D.new()
	body.position = mid
	body.rotation.y = angle
	_world_root.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.16, 1.25, length)
	col.shape = box
	col.position = Vector3(0.0, 0.625, 0.0)
	body.add_child(col)

	var panel := MeshInstance3D.new()
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(0.10, 1.05, length)
	panel.mesh = panel_mesh
	panel.position = Vector3(0.0, 0.56, 0.0)
	panel.material_override = mat
	body.add_child(panel)

	# Postes espaçados ao longo da cerca
	var post_count := maxi(2, int(length / 1.8) + 1)
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.16, 1.24, 0.16)
	for i in range(post_count):
		var z_off := lerpf(-length * 0.5, length * 0.5, float(i) / float(post_count - 1))
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.position = Vector3(0.0, 0.62, z_off)
		post.material_override = mat
		body.add_child(post)


func _add_barrel(pos: Vector3, mats: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	_world_root.add_child(body)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.34
	cyl.height = 0.92
	col.shape = cyl
	col.position = Vector3(0.0, 0.46, 0.0)
	body.add_child(col)

	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.32
	mesh.bottom_radius = 0.31
	mesh.height = 0.90
	mesh.radial_segments = 10
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = Vector3(0.0, 0.45, 0.0)
	inst.material_override = mats["barrel"]
	body.add_child(inst)


func _build_tree(pos: Vector3, tree_scale: float, mats: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.scale = Vector3.ONE * tree_scale
	_world_root.add_child(body)

	var col := CollisionShape3D.new()
	var trunk_col := CylinderShape3D.new()
	trunk_col.radius = 0.24
	trunk_col.height = 2.0
	col.shape = trunk_col
	col.position = Vector3(0.0, 1.0, 0.0)
	body.add_child(col)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.26
	trunk.height = 2.2
	trunk.radial_segments = 7
	var t_inst := MeshInstance3D.new()
	t_inst.mesh = trunk
	t_inst.position = Vector3(0.0, 1.1, 0.0)
	t_inst.material_override = mats["bark"]
	body.add_child(t_inst)

	# Copa em camadas estilo low-poly orgânico (Foto 2 e 3)
	for cluster in [
		[Vector3(0.0, 2.7, 0.0), 1.35],
		[Vector3(0.65, 2.35, 0.35), 0.95],
		[Vector3(-0.6, 2.4, -0.35), 1.0],
		[Vector3(0.15, 3.45, -0.2), 0.95],
	]:
		var sphere := SphereMesh.new()
		sphere.radius = cluster[1]
		sphere.height = cluster[1] * 1.65
		sphere.radial_segments = 7
		sphere.rings = 4
		var c_inst := MeshInstance3D.new()
		c_inst.mesh = sphere
		c_inst.position = cluster[0]
		c_inst.material_override = mats["foliage"]
		body.add_child(c_inst)


func _spawn_dummy(pos: Vector3) -> void:
	var dummy := TestDummy.new()
	dummy.name = "TestDummy_%d" % (dummies.size() + 1)
	dummy.position = pos
	_world_root.add_child(dummy)
	dummies.append(dummy)


func _build_rain_particles() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.position = Vector3(0.0, 11.0, 0.0)
	rain_particles.amount = 360
	rain_particles.lifetime = 0.85
	rain_particles.emitting = false
	rain_particles.visible = false
	rain_particles.visibility_aabb = AABB(Vector3(-18, -14, -18), Vector3(36, 20, 36))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(14.0, 1.0, 14.0)
	proc.direction = Vector3(-0.15, -1.0, 0.1)
	proc.spread = 2.0
	proc.initial_velocity_min = 16.0
	proc.initial_velocity_max = 20.0
	proc.gravity = Vector3.ZERO
	rain_particles.process_material = proc

	var drop := BoxMesh.new()
	drop.size = Vector3(0.02, 0.42, 0.02)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.75, 0.82, 0.92, 0.35)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = drop_mat
	rain_particles.draw_pass_1 = drop

	_world_root.add_child(rain_particles)


func _add_static_box(
	node_name: String,
	parent_node: Node3D,
	pos: Vector3,
	size: Vector3,
	mat: Material,
	cast_shadows: bool
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	parent_node.add_child(body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	body.add_child(inst)
	return body


func _add_collider_only(node_name: String, parent_node: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	parent_node.add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)


func _add_cutaway_wall(
	node_name: String,
	parent_node: Node3D,
	pos: Vector3,
	size: Vector3,
	mat: Material
) -> MeshInstance3D:
	return _add_box_visual(node_name, parent_node, pos, size, mat)


func _add_box_visual(
	node_name: String,
	parent_node: Node3D,
	pos: Vector3,
	size: Vector3,
	mat: Material
) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	parent_node.add_child(inst)
	return inst


func _build_world_materials() -> Dictionary:
	var mats: Dictionary = {}
	mats["grass"] = _make_tiled_mat(_make_noise_tex(Color(0.27, 0.35, 0.14), 0.08, 64, 11), Vector3(14, 14, 14), 0.96)
	mats["dirt"] = _make_tiled_mat(_make_furrow_tex(Color(0.28, 0.20, 0.10)), Vector3(3, 2, 2), 0.96)
	mats["road"] = _make_tiled_mat(_make_noise_tex(Color(0.42, 0.43, 0.40), 0.05, 64, 29), Vector3(10, 2, 2), 0.92)
	mats["concrete"] = _make_tiled_mat(_make_noise_tex(Color(0.62, 0.62, 0.59), 0.04, 32, 37), Vector3(16, 1, 1), 0.90)
	mats["gravel"] = _make_tiled_mat(_make_noise_tex(Color(0.54, 0.52, 0.46), 0.09, 64, 41), Vector3(2, 6, 2), 0.95)
	mats["wood_floor"] = _make_tiled_mat(_make_plank_tex(Color(0.39, 0.28, 0.18), true), Vector3(4, 4, 4), 0.88)
	mats["wood_wall"] = _make_tiled_mat(_make_plank_tex(Color(0.34, 0.24, 0.14), false), Vector3(3, 2, 3), 0.92)
	mats["fence"] = _make_tiled_mat(_make_plank_tex(Color(0.36, 0.27, 0.17), false), Vector3(4, 1, 4), 0.92)
	mats["wood_table"] = _make_simple_mat(Color(0.41, 0.30, 0.19), 0.86)
	mats["crate"] = _make_tiled_mat(_make_plank_tex(Color(0.48, 0.36, 0.22), true), Vector3(1, 1, 1), 0.88)
	mats["barrel"] = _make_simple_mat(Color(0.28, 0.20, 0.13), 0.86)
	mats["bark"] = _make_simple_mat(Color(0.26, 0.19, 0.13), 0.94)
	mats["foliage"] = _make_tiled_mat(_make_noise_tex(Color(0.22, 0.34, 0.13), 0.10, 32, 71), Vector3(2, 2, 2), 0.94)
	mats["dark_metal"] = _make_simple_mat(Color(0.18, 0.20, 0.22), 0.55)
	mats["red_toolbox"] = _make_simple_mat(Color(0.66, 0.16, 0.14), 0.45)

	var lamp_mat := _make_simple_mat(Color(0.46, 0.68, 0.72), 0.5)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.95, 0.82, 0.56)
	lamp_mat.emission_energy_multiplier = 0.55
	mats["lamp_shade"] = lamp_mat

	var wall_fade := _make_tiled_mat(_make_plank_tex(Color(0.34, 0.24, 0.14), false), Vector3(3, 2, 3), 0.92)
	wall_fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats["wood_wall_fade"] = wall_fade

	var roof_fade := _make_tiled_mat(_make_plank_tex(Color(0.22, 0.24, 0.26), true), Vector3(5, 5, 5), 0.90)
	roof_fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats["roof_fade"] = roof_fade

	return mats


func _make_simple_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _make_tiled_mat(tex: Texture2D, uv_scale: Vector3, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = uv_scale
	m.roughness = rough
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return m


func _make_noise_tex(base_col: Color, grain: float, size: int, seed_val: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(size):
		for x in range(size):
			var n := rng.randf_range(-grain, grain)
			var c := Color(
				clampf(base_col.r + n, 0.0, 1.0),
				clampf(base_col.g + n * 1.1, 0.0, 1.0),
				clampf(base_col.b + n * 0.7, 0.0, 1.0),
				1.0
			)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_plank_tex(base_col: Color, horizontal: bool) -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_col.r * 999.0 + base_col.g * 555.0)
	for y in range(size):
		for x in range(size):
			var coord := y if horizontal else x
			var along := x if horizontal else y
			var seam := (coord % 8 == 0)
			var plank_id := int(coord / 8)
			var tone := ((plank_id * 37) % 11 - 5) * 0.012
			var grain := rng.randf_range(-0.025, 0.025)
			var mult := 0.58 if seam else (1.0 + tone + grain)
			if (along + plank_id * 19) % 32 == 0 and not seam:
				mult *= 0.72
			img.set_pixel(x, y, Color(
				clampf(base_col.r * mult, 0.0, 1.0),
				clampf(base_col.g * mult, 0.0, 1.0),
				clampf(base_col.b * mult, 0.0, 1.0),
				1.0
			))
	return ImageTexture.create_from_image(img)


func _make_furrow_tex(base_col: Color) -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for y in range(size):
		var ridge := sin(float(y) * TAU / 8.0) * 0.14
		for x in range(size):
			var n := rng.randf_range(-0.04, 0.04)
			var mult := 1.0 + ridge + n
			img.set_pixel(x, y, Color(
				clampf(base_col.r * mult, 0.0, 1.0),
				clampf(base_col.g * mult, 0.0, 1.0),
				clampf(base_col.b * mult, 0.0, 1.0),
				1.0
			))
	return ImageTexture.create_from_image(img)
