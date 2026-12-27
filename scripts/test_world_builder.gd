@tool
class_name TestWorldBuilder
extends Node3D

const WORLD_SIZE: float = 96.0
const HALF_WORLD: float = 48.0

var cutaway_structures: Array[Dictionary] = []
var interior_lights: Array[OmniLight3D] = []
var street_lights: Array[OmniLight3D] = []
var campfire_light: OmniLight3D
var interactive_doors: Array[Dictionary] = []
var rain_particles: GPUParticles3D
var dummies: Array[TestDummy] = []
var vehicles: Array[ZomboidVehicle] = []
var zombies: Array[ZomboidZombie] = []
var loot_crates: Array[Dictionary] = []

var _world_root: Node3D
var _terrain_mat: ShaderMaterial
var _foliage_materials: Array[ShaderMaterial] = []
var _building_footprints: Array[Rect2] = []
var _excluded_grass_rects: Array[Rect2] = []
var _flicker_time: float = 0.0


func _ready() -> void:
	_build_world()


func update_dynamic_effects(player_pos: Vector3, delta: float) -> void:
	_flicker_time += delta
	if is_instance_valid(campfire_light):
		campfire_light.light_energy = 2.4 + sin(_flicker_time * 9.5) * 0.35 + cos(_flicker_time * 15.2) * 0.2

	# 1. Atualiza posição do jogador nos shaders de grama (afastamento interativo!)
	for fmat in _foliage_materials:
		if is_instance_valid(fmat):
			fmat.set_shader_parameter("player_world_pos", player_pos)

	# 2. Animação suave das portas interativas
	for d_entry in interactive_doors:
		var pivot: Node3D = d_entry["pivot"]
		var target_deg: float = d_entry["open_deg"] if d_entry["is_open"] else d_entry["closed_deg"]
		if is_instance_valid(pivot):
			pivot.rotation_degrees.y = lerpf(pivot.rotation_degrees.y, target_deg, 1.0 - exp(-10.0 * delta))

	# 3. Cutaway suave das construções (Casa Suburbana + Cabana de Madeira)
	for entry in cutaway_structures:
		var bounds: AABB = entry["bounds"]
		var group: Node3D = entry["node"]
		var cur_alpha: float = entry["alpha"]
		if not is_instance_valid(group):
			continue

		var inside := bounds.has_point(player_pos)
		var near_front := (
			player_pos.x > bounds.position.x - 0.8
			and player_pos.x < bounds.end.x + 1.2
			and player_pos.z > bounds.position.z - 0.8
			and player_pos.z < bounds.end.z + 1.2
		)
		var hide_now := inside or (near_front and player_pos.x < bounds.end.x + 0.35 and player_pos.z < bounds.end.z + 0.35)
		var target := 0.0 if hide_now else 1.0
		cur_alpha = lerpf(cur_alpha, target, 1.0 - exp(-10.0 * delta))
		entry["alpha"] = cur_alpha

		group.visible = cur_alpha > 0.04
		if group.visible:
			for mi in entry["meshes"]:
				if is_instance_valid(mi):
					var mat := mi.material_override as StandardMaterial3D
					if mat:
						mat.albedo_color.a = cur_alpha
						mat.transparency = (
							BaseMaterial3D.TRANSPARENCY_ALPHA
							if cur_alpha < 0.98
							else BaseMaterial3D.TRANSPARENCY_DISABLED
						)


func toggle_door(door_entry: Dictionary) -> bool:
	door_entry["is_open"] = not door_entry["is_open"]
	var col: CollisionShape3D = door_entry["collider"]
	if is_instance_valid(col):
		col.disabled = door_entry["is_open"]
	return door_entry["is_open"]


func set_rain_enabled(enabled: bool) -> void:
	if is_instance_valid(rain_particles):
		rain_particles.emitting = enabled
		rain_particles.visible = enabled
	if is_instance_valid(_terrain_mat):
		_terrain_mat.set_shader_parameter("wetness", 0.85 if enabled else 0.0)
	for l in interior_lights:
		if is_instance_valid(l):
			l.light_energy = 2.6 if enabled else 0.85
	for sl in street_lights:
		if is_instance_valid(sl):
			sl.light_energy = 3.2 if enabled else 0.0


func _build_world() -> void:
	var existing := get_node_or_null("WorldRoot")
	if existing:
		existing.free()

	cutaway_structures.clear()
	interior_lights.clear()
	street_lights.clear()
	interactive_doors.clear()
	campfire_light = null
	dummies.clear()
	vehicles.clear()
	zombies.clear()
	loot_crates.clear()
	_foliage_materials.clear()
	_building_footprints.clear()
	_excluded_grass_rects.clear()

	_world_root = Node3D.new()
	_world_root.name = "WorldRoot"
	add_child(_world_root)

	var mats := _build_materials()
	_register_exclusions()

	_build_displaced_terrain()
	_build_street_details(mats)
	_build_brick_warehouse(Vector3(-4.0, 0.0, -31.8), mats)
	_build_suburban_house(Vector3(-10.5, 0.0, -4.6), mats)
	_build_garden_beds(mats)
	_build_workshop_cabin(Vector3(-9.5, 0.0, 9.5), mats)
	_build_farm_compound(Vector3(12.5, 0.0, 4.0), mats)
	_build_instanced_fences(mats)
	_build_world_props(mats)
	_build_vehicles()
	_build_instanced_trees(mats)
	_build_instanced_grass_and_weeds()
	_build_zombies()
	_spawn_dummy(Vector3(2.2, 0.0, 7.6))
	_spawn_dummy(Vector3(3.8, 0.0, 6.2))
	_build_rain_particles()


func _register_exclusions() -> void:
	# Casa Suburbana (-10.5, -4.6), tamanho 8.4 x 6.6 + varanda até X=-4.5
	_building_footprints.append(Rect2(-15.2, -8.5, 11.2, 7.8))
	# Cabana Oficina (-9.5, 9.5), tamanho 6.8 x 5.6
	_building_footprints.append(Rect2(-13.4, 6.2, 7.8, 6.6))
	# Curral Fazenda (12.5, 4.0), tamanho 16.5 x 15.5
	_excluded_grass_rects.append(Rect2(4.2, -3.8, 16.6, 15.6))
	# Estrada Asfalto Norte (Z = -18) + Calçadas
	_excluded_grass_rects.append(Rect2(-48.0, -22.6, 96.0, 9.2))
	# Estrada Asfalto Leste (X = 27)
	_excluded_grass_rects.append(Rect2(23.0, -48.0, 8.8, 96.0))
	# Caminho de cascalho central em X = 3.1 (folga > 1.5m da horta!)
	_excluded_grass_rects.append(Rect2(2.0, -14.0, 2.4, 32.0))
	# 3 Canteiros de horta (X = -3.6 .. +0.8, Z = -11.4 .. -2.2)
	_excluded_grass_rects.append(Rect2(-3.8, -11.5, 4.8, 9.5))
	# Entrada/garagem bege limpa da casa suburbana até a rua (tg7l36!)
	_excluded_grass_rects.append(Rect2(-12.4, -14.2, 4.8, 6.5))
	# Galpão de tijolos MASS-GENFAC + Estacionamento asfaltado
	_building_footprints.append(Rect2(-14.0, -36.5, 20.0, 10.0))
	_excluded_grass_rects.append(Rect2(-16.0, -36.5, 32.0, 16.0))


func _build_displaced_terrain() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "TerrainCollider"
	_world_root.add_child(floor_body)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WORLD_SIZE, 0.5, WORLD_SIZE)
	col.shape = box
	col.position = Vector3(0.0, -0.25, 0.0)
	floor_body.add_child(col)

	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	plane.subdivide_width = 160
	plane.subdivide_depth = 160

	var terrain_mesh := MeshInstance3D.new()
	terrain_mesh.name = "DisplacedTerrain"
	terrain_mesh.mesh = plane
	terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var shader: Shader = load("res://shaders/zomboid_terrain.gdshader")
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = shader
	_terrain_mat.set_shader_parameter("splat_map", _generate_splat_map())
	_terrain_mat.set_shader_parameter("world_size", WORLD_SIZE)
	_terrain_mat.set_shader_parameter("uv_tiling", 52.0)
	_terrain_mat.set_shader_parameter("displacement_strength", 0.055)
	_terrain_mat.set_shader_parameter("wetness", 0.0)

	for slot in [
		["grass", "grass"],
		["dirt", "farm_dirt"],
		["gravel", "gravel"],
		["asphalt", "asphalt"],
		["soil", "tilled_soil"],
	]:
		_terrain_mat.set_shader_parameter(slot[0] + "_albedo", PBRMaterials.load_tex(slot[1] + "_albedo.png"))
		_terrain_mat.set_shader_parameter(slot[0] + "_normal", PBRMaterials.load_tex(slot[1] + "_normal.png"))
		_terrain_mat.set_shader_parameter(slot[0] + "_height", PBRMaterials.load_tex(slot[1] + "_height.png"))
		_terrain_mat.set_shader_parameter(slot[0] + "_rough", PBRMaterials.load_tex(slot[1] + "_roughness.png"))

	terrain_mesh.material_override = _terrain_mat
	_world_root.add_child(terrain_mesh)


func _generate_splat_map() -> ImageTexture:
	# R = Terra Fazenda | G = Cascalho/Entrada Bege | B = Asfalto | A = Terra Arável (Horta)
	var res := 384
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)

	for py in range(res):
		var wz := ((float(py) + 0.5) / float(res) - 0.5) * WORLD_SIZE
		for px in range(res):
			var wx := ((float(px) + 0.5) / float(res) - 0.5) * WORLD_SIZE
			var jitter := sin(wx * 0.7) * cos(wz * 0.65) * 0.28 + sin(wx * 1.9 + wz * 1.4) * 0.14

			var r_dirt := 0.0
			var g_gravel := 0.0
			var b_asphalt := 0.0
			var a_soil := 0.0

			# Estradas de asfalto (Norte Z = -18, Leste X = 27) + Estacionamento do galpão
			if absf(wz + 18.0) < 3.6 or absf(wx - 27.0) < 3.6:
				b_asphalt = 1.0
			elif wx > -15.5 and wx < 15.0 and wz > -28.0 and wz < -21.2:
				b_asphalt = 1.0
			elif absf(wz + 18.0) < 4.2 or absf(wx - 27.0) < 4.2:
				g_gravel = 0.70

			# Caminho de cascalho alinhado em X = 3.1 (largura 1.8m -> X=2.2..4.0, 1.5m longe da horta!)
			if absf(wx - 3.1) < (0.92 + jitter * 0.10) and wz > -14.0 and wz < 17.5:
				g_gravel = maxf(g_gravel, 0.96)
			# Ramal para a oficina (Z = 9.5)
			if absf(wz - 9.5) < (0.95 + jitter * 0.10) and wx > -6.0 and wx < 3.2:
				g_gravel = maxf(g_gravel, 0.92)
			# Entrada/Garagem bege-arenosa limpa da casa suburbana até a calçada (EXATO tg7l36.jpg!)
			if wx > -11.6 and wx < -5.8 and wz > -14.0 and wz < -7.8:
				g_gravel = maxf(g_gravel, 0.98)

			# Curral da fazenda
			if wx > (4.6 + jitter * 0.30) and wx < (20.4 + jitter * 0.30) and wz > (-3.4 + jitter * 0.30) and wz < (11.4 + jitter * 0.30):
				r_dirt = 1.0

			# 3 Canteiros de horta (X = -3.4 .. +0.6 — folga limpa de 1.1m da varanda e 1.6m do cascalho!)
			for gz in [-10.0, -6.8, -3.6]:
				if wx > -3.4 and wx < 0.6 and absf(wz - gz) < 1.02:
					a_soil = 1.0
					g_gravel = 0.0

			if a_soil > 0.5:
				img.set_pixel(px, py, Color(0.0, 0.0, 0.0, 1.0))
			elif b_asphalt > 0.5:
				img.set_pixel(px, py, Color(0.0, 0.0, 1.0, 0.0))
			elif r_dirt > 0.5:
				img.set_pixel(px, py, Color(1.0, 0.0, 0.0, 0.0))
			elif g_gravel > 0.1:
				img.set_pixel(px, py, Color(0.0, g_gravel, 0.0, 0.0))
			else:
				img.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))

	return ImageTexture.create_from_image(img)


func _build_suburban_house(center: Vector3, mats: Dictionary) -> void:
	# Casa Suburbana de Kentucky inspirada na Foto 3!
	var w := 8.4
	var d := 6.6
	var h := 3.1
	var t := 0.22

	var house := Node3D.new()
	house.name = "SuburbanHouse"
	house.position = center
	_world_root.add_child(house)

	# Fundação de concreto + varanda frontal
	_add_box_visual("Foundation", house, Vector3(0.0, 0.06, 0.0), Vector3(w + 0.24, 0.12, d + 0.24), mats["concrete"])
	_add_box_visual("FrontPorch", house, Vector3(w * 0.5 + 0.9, 0.05, 0.8), Vector3(1.8, 0.10, 2.8), mats["concrete"])
	_add_box_visual("InteriorFloor", house, Vector3(0.0, 0.125, 0.0), Vector3(w - 0.1, 0.02, d - 0.1), mats["wood_floor"])

	# Paredes traseiras (-X e -Z): sempre visíveis na câmera isométrica
	_add_static_box("BackWallZ", house, Vector3(0.0, h * 0.5 + 0.1, -d * 0.5 + t * 0.5), Vector3(w, h, t), mats["siding_white"], true)
	_add_static_box("BackWallX", house, Vector3(-w * 0.5 + t * 0.5, h * 0.5 + 0.1, 0.0), Vector3(t, h, d), mats["siding_white"], true)

	# Janelas com venezianas escuras nas paredes traseiras (detalhe Foto 3!)
	_add_window(house, Vector3(-1.8, 1.75, -d * 0.5 + t + 0.02), 0.0, mats)
	_add_window(house, Vector3(1.8, 1.75, -d * 0.5 + t + 0.02), 0.0, mats)

	# Grupo Cutaway (paredes frontais + telhado de duas águas com telhas escuras!)
	var cutaway := Node3D.new()
	cutaway.name = "HouseCutaway"
	house.add_child(cutaway)
	var fade_meshes: Array[MeshInstance3D] = []

	var siding_fade := PBRMaterials.make_pbr("siding_white", Vector3(2.2, 1.0, 2.2), 0.72, 0.018, Color(0.96, 0.96, 0.94), false, false)
	var roof_fade := PBRMaterials.make_pbr("roof_shingles", Vector3(3.6, 2.6, 3.6), 0.90, 0.024, Color.WHITE, false, false)
	var trim_fade := PBRMaterials.make_pbr("siding_white", Vector3(1.6, 1.0, 1.6), 0.55, 0.014, Color(0.96, 0.96, 0.94), false, false)
	var fascia_mat := PBRMaterials.make_solid(Color(0.88, 0.87, 0.84), 0.75, 0.0, false)

	# Molduras brancas verticais de canto nas 4 quinas da casa (EXATO como tg7l36 & ic7sy0!)
	for cx in [-w * 0.5 + 0.02, w * 0.5 - 0.02]:
		for cz in [-d * 0.5 + 0.02, d * 0.5 - 0.02]:
			var trim_parent: Node3D = house if (cx < 0.0 and cz < 0.0) else cutaway
			var corner_m := _add_box_visual("CornerTrim", trim_parent, Vector3(cx, h * 0.5 + 0.1, cz), Vector3(0.14, h + 0.04, 0.14), fascia_mat)
			if trim_parent == cutaway:
				fade_meshes.append(corner_m)

	# Parede frontal +Z (com 2 janelas com venezianas!)
	fade_meshes.append(_add_box_visual("FrontWallZ", cutaway, Vector3(0.0, h * 0.5 + 0.1, d * 0.5 - t * 0.5), Vector3(w, h, t), siding_fade))
	_add_window_to_list(cutaway, Vector3(-2.1, 1.75, d * 0.5 + 0.05), 0.0, mats, fade_meshes)
	_add_window_to_list(cutaway, Vector3(2.1, 1.75, d * 0.5 + 0.05), 0.0, mats, fade_meshes)

	# Parede frontal +X com porta aberta no centro-sul (z = +0.8)
	fade_meshes.append(_add_box_visual("FrontWallXNorth", cutaway, Vector3(w * 0.5 - t * 0.5, h * 0.5 + 0.1, -1.45), Vector3(t, h, 3.7), siding_fade))
	fade_meshes.append(_add_box_visual("FrontWallXSouth", cutaway, Vector3(w * 0.5 - t * 0.5, h * 0.5 + 0.1, 2.45), Vector3(t, h, 1.7), siding_fade))
	fade_meshes.append(_add_box_visual("DoorHeader", cutaway, Vector3(w * 0.5 - t * 0.5, h - 0.25, 0.8), Vector3(t, 0.72, 1.6), siding_fade))
	fade_meshes.append(_add_box_visual("DoorFrameN", cutaway, Vector3(w * 0.5 + 0.01, 1.25, 0.0), Vector3(0.10, 2.38, 0.10), fascia_mat))
	fade_meshes.append(_add_box_visual("DoorFrameS", cutaway, Vector3(w * 0.5 + 0.01, 1.25, 1.60), Vector3(0.10, 2.38, 0.10), fascia_mat))
	fade_meshes.append(_add_box_visual("DoorFrameTop", cutaway, Vector3(w * 0.5 + 0.01, 2.42, 0.80), Vector3(0.10, 0.10, 1.70), fascia_mat))
	_add_window_to_list(cutaway, Vector3(w * 0.5 + 0.05, 1.75, -1.65), 90.0, mats, fade_meshes)

	# Porta frontal interativa de madeira com 4 vidrinhos superiores + maçaneta (EXATO tg7l36/ic7sy0!)
	var door_pivot := Node3D.new()
	door_pivot.name = "HouseFrontDoorPivot"
	door_pivot.position = Vector3(w * 0.5 - 0.04, 0.10, 0.06)
	house.add_child(door_pivot)
	var door_body := StaticBody3D.new()
	door_pivot.add_child(door_body)
	var door_col := CollisionShape3D.new()
	var dshape := BoxShape3D.new()
	dshape.size = Vector3(0.12, 2.30, 1.48)
	door_col.shape = dshape
	door_col.position = Vector3(0.0, 1.15, 0.74)
	door_col.disabled = true
	door_body.add_child(door_col)
	var door_panel := _add_box_visual("FrontDoorPanel", door_body, Vector3(0.0, 1.15, 0.74), Vector3(0.09, 2.30, 1.44), mats["wood_table"])
	_add_box_visual("DoorWindow", door_panel, Vector3(0.05, 0.56, 0.0), Vector3(0.02, 0.66, 0.70), mats["window_glass"])
	_add_box_visual("DoorWinBarV", door_panel, Vector3(0.062, 0.56, 0.0), Vector3(0.015, 0.66, 0.04), mats["wood_table"])
	_add_box_visual("DoorWinBarH", door_panel, Vector3(0.062, 0.56, 0.0), Vector3(0.015, 0.04, 0.70), mats["wood_table"])
	_add_box_visual("DoorKnob", door_panel, Vector3(0.065, -0.06, 0.54), Vector3(0.06, 0.06, 0.06), mats["metal_door"])
	door_pivot.rotation_degrees.y = -72.0
	interactive_doors.append({
		"pos": center + Vector3(w * 0.5, 0.0, 0.8),
		"pivot": door_pivot,
		"collider": door_col,
		"is_open": true,
		"open_deg": -72.0,
		"closed_deg": 0.0,
		"label": "Porta da Casa",
	})

	# Luminária de parede estilo ferro forjado ao lado da porta (Foto tg7l36!)
	_add_box_visual("PorchBracket", cutaway, Vector3(w * 0.5 + 0.08, 1.98, 1.92), Vector3(0.16, 0.06, 0.06), mats["dark_metal"])
	_add_box_visual("PorchLanternCap", cutaway, Vector3(w * 0.5 + 0.16, 2.18, 1.92), Vector3(0.20, 0.07, 0.20), mats["dark_metal"])
	_add_box_visual("PorchLantern", cutaway, Vector3(w * 0.5 + 0.16, 2.02, 1.92), Vector3(0.15, 0.22, 0.15), mats["lamp_shade"])
	var porch_light := OmniLight3D.new()
	porch_light.position = Vector3(w * 0.5 + 0.45, 2.10, 1.92)
	porch_light.light_color = Color(1.0, 0.84, 0.56)
	porch_light.light_energy = 0.85
	porch_light.omni_range = 6.5
	house.add_child(porch_light)
	interior_lights.append(porch_light)

	# Colisores permanentes (com vão livre para a porta!)
	_add_collider_only("ColHouseZ", house, Vector3(0.0, h * 0.5, d * 0.5 - t * 0.5), Vector3(w, h, t))
	_add_collider_only("ColHouseXN", house, Vector3(w * 0.5 - t * 0.5, h * 0.5, -1.45), Vector3(t, h, 3.7))
	_add_collider_only("ColHouseXS", house, Vector3(w * 0.5 - t * 0.5, h * 0.5, 2.45), Vector3(t, h, 1.7))

	# Telhado inclinado em duas águas com telhas carvão + beiral com testeira branca (tg7l36!)
	var slope_w := w + 0.9
	var slope_len := d * 0.56 + 0.55
	var slope_left := _add_box_visual("RoofSlopeN", cutaway, Vector3(0.0, h + 1.02, -d * 0.25), Vector3(slope_w, 0.14, slope_len), roof_fade)
	slope_left.rotation_degrees.x = -29.0
	fade_meshes.append(slope_left)

	var slope_right := _add_box_visual("RoofSlopeS", cutaway, Vector3(0.0, h + 1.02, d * 0.25), Vector3(slope_w, 0.14, slope_len), roof_fade)
	slope_right.rotation_degrees.x = 29.0
	fade_meshes.append(slope_right)

	# Testeiras brancas do telhado (fascia) dando o recorte limpo da foto tg7l36!
	fade_meshes.append(_add_box_visual("FasciaS", cutaway, Vector3(0.0, h + 0.06, d * 0.5 + 0.34), Vector3(slope_w + 0.04, 0.18, 0.08), fascia_mat))
	fade_meshes.append(_add_box_visual("FasciaN", cutaway, Vector3(0.0, h + 0.06, -d * 0.5 - 0.34), Vector3(slope_w + 0.04, 0.18, 0.08), fascia_mat))
	fade_meshes.append(_add_box_visual("RoofRidge", cutaway, Vector3(0.0, h + 1.94, 0.0), Vector3(slope_w + 0.05, 0.18, 0.26), roof_fade))
	var gable_prism := PrismMesh.new()
	gable_prism.size = Vector3(d - 0.12, 1.82, w - 0.10)
	var gable_inst := MeshInstance3D.new()
	gable_inst.name = "RoofGablePrism"
	gable_inst.mesh = gable_prism
	gable_inst.position = Vector3(0.0, h + 0.98, 0.0)
	gable_inst.rotation_degrees.y = 90.0
	gable_inst.material_override = trim_fade
	cutaway.add_child(gable_inst)
	fade_meshes.append(gable_inst)

	# === MOBÍLIA DETALHADA DA CASA INICIAL (SOFÁ C/ ALMOFADAS, COZINHA C/ PIA, ESTANTE C/ LIVROS, TV CRT!) ===
	# Tapete com borda em 2 tons
	_add_box_visual("RugBorder", house, Vector3(0.3, 0.140, 0.2), Vector3(3.55, 0.015, 2.55), PBRMaterials.make_solid(Color(0.32, 0.16, 0.13), 0.95))
	_add_box_visual("LivingRug", house, Vector3(0.3, 0.148, 0.2), Vector3(3.15, 0.015, 2.15), mats["rug"])

	# Sofá real com 2 almofadas de assento, 2 encostos e braços laterais + pés de madeira!
	_add_static_box("SofaFrame", house, Vector3(-0.3, 0.24, 1.85), Vector3(2.24, 0.18, 0.88), mats["wood_table"], true)
	for sx in [-0.50, 0.50]:
		_add_box_visual("SofaCushion", house, Vector3(-0.3 + sx, 0.42, 1.78), Vector3(0.96, 0.18, 0.72), mats["sofa"])
		_add_box_visual("SofaBackCush", house, Vector3(-0.3 + sx, 0.72, 2.12), Vector3(0.96, 0.44, 0.20), mats["sofa"])
	_add_box_visual("SofaArmL", house, Vector3(-1.34, 0.52, 1.85), Vector3(0.20, 0.44, 0.86), mats["sofa"])
	_add_box_visual("SofaArmR", house, Vector3(0.74, 0.52, 1.85), Vector3(0.20, 0.44, 0.86), mats["sofa"])

	# TV CRT detalhada com moldura, tela azulada brilhante, botões e antena V!
	_add_static_box("TVStand", house, Vector3(-0.3, 0.36, -2.55), Vector3(1.24, 0.52, 0.56), mats["wood_table"], true)
	_add_box_visual("TVStandShelf", house, Vector3(-0.3, 0.36, -2.26), Vector3(1.12, 0.04, 0.04), mats["dark_metal"])
	_add_box_visual("TVBox", house, Vector3(-0.3, 0.88, -2.55), Vector3(0.78, 0.54, 0.46), mats["dark_metal"])
	var tv_screen_mat := PBRMaterials.make_solid(Color(0.55, 0.78, 0.92), 0.2)
	tv_screen_mat.emission_enabled = true
	tv_screen_mat.emission = Color(0.45, 0.72, 0.90)
	tv_screen_mat.emission_energy_multiplier = 1.15
	_add_box_visual("TVScreen", house, Vector3(-0.36, 0.89, -2.31), Vector3(0.54, 0.38, 0.03), tv_screen_mat)
	_add_box_visual("TVKnob1", house, Vector3(0.01, 0.98, -2.31), Vector3(0.05, 0.05, 0.03), mats["metal_door"])
	_add_box_visual("TVKnob2", house, Vector3(0.01, 0.88, -2.31), Vector3(0.05, 0.05, 0.03), mats["metal_door"])
	var ant1 := _add_box_visual("TVAntL", house, Vector3(-0.42, 1.32, -2.55), Vector3(0.02, 0.42, 0.02), mats["metal_door"])
	ant1.rotation_degrees.z = 26.0
	var ant2 := _add_box_visual("TVAntR", house, Vector3(-0.18, 1.32, -2.55), Vector3(0.02, 0.42, 0.02), mats["metal_door"])
	ant2.rotation_degrees.z = -26.0

	# Balcão de cozinha real com portinhas, puxadores, pia de aço inox e torneira!
	var cab_wood := PBRMaterials.make_pbr("wood_floor", Vector3(1.2, 1.0, 1.2), 0.55, 0.0, Color(0.92, 0.89, 0.82))
	_add_static_box("KitchenCounter", house, Vector3(-3.35, 0.52, 1.20), Vector3(0.88, 0.88, 2.75), cab_wood, true)
	_add_box_visual("CounterTop", house, Vector3(-3.35, 0.99, 1.20), Vector3(0.94, 0.06, 2.82), mats["concrete"])
	for dz in [0.22, 1.20, 2.18]:
		_add_box_visual("CabDoor", house, Vector3(-2.90, 0.52, dz), Vector3(0.03, 0.72, 0.78), mats["picket_white"])
		_add_box_visual("CabHandle", house, Vector3(-2.87, 0.62, dz + 0.24), Vector3(0.03, 0.14, 0.03), mats["dark_metal"])
	# Pia de inox + torneira
	_add_box_visual("KitchenSink", house, Vector3(-3.32, 1.03, 1.20), Vector3(0.52, 0.03, 0.68), mats["metal_door"])
	_add_box_visual("SinkBasin", house, Vector3(-3.32, 1.045, 1.20), Vector3(0.40, 0.02, 0.54), mats["dark_metal"])
	_add_box_visual("FaucetStem", house, Vector3(-3.64, 1.16, 1.20), Vector3(0.04, 0.26, 0.04), mats["metal_door"])
	_add_box_visual("FaucetSpout", house, Vector3(-3.54, 1.27, 1.20), Vector3(0.22, 0.04, 0.04), mats["metal_door"])

	# Estante aberta de madeira com 3 prateleiras e fileiras de livros coloridos!
	var bs_pos := Vector3(-3.55, 0.12, -1.65)
	_add_static_box("BookshelfBack", house, bs_pos + Vector3(-0.22, 0.84, 0.0), Vector3(0.08, 1.68, 1.62), mats["wood_table"], true)
	_add_box_visual("BookshelfSideN", house, bs_pos + Vector3(0.0, 0.84, -0.78), Vector3(0.50, 1.68, 0.08), mats["wood_table"])
	_add_box_visual("BookshelfSideS", house, bs_pos + Vector3(0.0, 0.84, 0.78), Vector3(0.50, 1.68, 0.08), mats["wood_table"])
	var book_cols := [
		PBRMaterials.make_solid(Color(0.54, 0.18, 0.16), 0.85),
		PBRMaterials.make_solid(Color(0.18, 0.34, 0.52), 0.85),
		PBRMaterials.make_solid(Color(0.24, 0.44, 0.26), 0.85),
		PBRMaterials.make_solid(Color(0.66, 0.52, 0.24), 0.85),
	]
	for sy_i in range(4):
		var sy := 0.16 + float(sy_i) * 0.46
		_add_box_visual("ShelfPlank", house, bs_pos + Vector3(0.0, sy, 0.0), Vector3(0.48, 0.05, 1.56), mats["wood_table"])
		if sy_i < 3:
			for bi in range(6):
				var bz := -0.58 + float(bi) * 0.22
				var bh := 0.24 + float((bi + sy_i) % 3) * 0.05
				_add_box_visual("Book", house, bs_pos + Vector3(0.04, sy + 0.03 + bh * 0.5, bz), Vector3(0.32, bh, 0.15), book_cols[(bi + sy_i) % 4])

	# Armário da cozinha saqueável logo no início!
	loot_crates.append({
		"pos": center + Vector3(-2.4, 0.0, 1.20),
		"label": "Armário da Cozinha",
		"item": "food",
		"qty": 2,
		"item_name": "Enlatado",
		"looted": false,
	})

	# Dois latões de lixo metálicos canelados com tampa arredondada e alça (EXATO como tg7l36.jpg!)
	for tr_x in [-1.55, -0.82]:
		var can := Node3D.new()
		can.position = Vector3(tr_x, 0.0, -d * 0.5 - 0.36)
		house.add_child(can)
		var tc := CylinderMesh.new()
		tc.top_radius = 0.25
		tc.bottom_radius = 0.21
		tc.height = 0.72
		tc.radial_segments = 14
		var tci := MeshInstance3D.new()
		tci.mesh = tc
		tci.position = Vector3(0.0, 0.36, 0.0)
		tci.material_override = mats["metal_door"]
		can.add_child(tci)
		# Frisos horizontais + tampa abaulada + alça
		for ry in [0.18, 0.38, 0.58, 0.72]:
			var ring := CylinderMesh.new()
			ring.top_radius = 0.265 if ry > 0.65 else 0.255
			ring.bottom_radius = 0.265 if ry > 0.65 else 0.255
			ring.height = 0.04
			ring.radial_segments = 14
			var ri := MeshInstance3D.new()
			ri.mesh = ring
			ri.position = Vector3(0.0, ry, 0.0)
			ri.material_override = mats["dark_metal"] if ry < 0.70 else mats["metal_door"]
			can.add_child(ri)
		var lid := SphereMesh.new()
		lid.radius = 0.26
		lid.height = 0.16
		lid.radial_segments = 12
		lid.rings = 4
		var li := MeshInstance3D.new()
		li.mesh = lid
		li.position = Vector3(0.0, 0.75, 0.0)
		li.material_override = mats["metal_door"]
		can.add_child(li)
		_add_box_visual("LidHandle", can, Vector3(0.0, 0.85, 0.0), Vector3(0.14, 0.04, 0.04), mats["dark_metal"])

	# Arbustos folhosos texturizados (cartões alpha-cutout de folhagem + flores, zero esferas lisas!)
	var bush_leaf_tex := PBRMaterials.load_tex("tree_leaves_green.png")
	var bush_flower_tex := PBRMaterials.load_tex("weed_flowers.png")
	for bush_spec in [
		[Vector3(-2.8, 0.06, d * 0.5 + 0.44), Color(0.68, 0.84, 0.56), false],
		[Vector3(-1.6, 0.06, d * 0.5 + 0.46), Color(0.76, 0.72, 0.92), true],
		[Vector3(1.4, 0.06, d * 0.5 + 0.44), Color(0.64, 0.82, 0.54), false],
		[Vector3(2.6, 0.06, d * 0.5 + 0.46), Color(0.92, 0.72, 0.84), true],
	]:
		var bush_node := Node3D.new()
		bush_node.position = bush_spec[0]
		house.add_child(bush_node)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_texture = bush_leaf_tex
		bmat.albedo_color = bush_spec[1]
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		bmat.alpha_scissor_threshold = 0.42
		bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bmat.roughness = 0.92
		bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		for k in range(5):
			var qm := QuadMesh.new()
			qm.size = Vector2(0.88, 0.76)
			var qi := MeshInstance3D.new()
			qi.mesh = qm
			qi.position = Vector3(cos(float(k) * 1.25) * 0.14, 0.36 + (k % 2) * 0.08, sin(float(k) * 1.25) * 0.14)
			qi.rotation_degrees = Vector3(-18.0 + (k % 3) * 12.0, float(k) * 36.0, 0.0)
			qi.material_override = bmat
			bush_node.add_child(qi)
		if bush_spec[2]:
			var fmat := StandardMaterial3D.new()
			fmat.albedo_texture = bush_flower_tex
			fmat.albedo_color = bush_spec[1]
			fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			fmat.alpha_scissor_threshold = 0.40
			fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			fmat.roughness = 0.90
			for fk in range(2):
				var fm := QuadMesh.new()
				fm.size = Vector2(0.74, 0.62)
				var fi := MeshInstance3D.new()
				fi.mesh = fm
				fi.position = Vector3(0.0, 0.44, 0.0)
				fi.rotation_degrees = Vector3(-12.0, 35.0 + float(fk) * 90.0, 0.0)
				fi.material_override = fmat
				bush_node.add_child(fi)

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-0.6, 2.55, 0.0)
	lamp.light_color = Color(1.0, 0.88, 0.66)
	lamp.light_energy = 0.85
	lamp.omni_range = 8.5
	house.add_child(lamp)
	interior_lights.append(lamp)

	cutaway_structures.append({
		"bounds": AABB(center + Vector3(-w * 0.5, -0.5, -d * 0.5), Vector3(w, h + 2.5, d)),
		"node": cutaway,
		"meshes": fade_meshes,
		"alpha": 1.0,
	})


func _build_workshop_cabin(center: Vector3, mats: Dictionary) -> void:
	# Oficina / Cabana de Madeira inspirada diretamente na Foto 1!
	var w := 6.8
	var d := 5.6
	var h := 2.85
	var t := 0.18

	var cabin := Node3D.new()
	cabin.name = "WorkshopCabin"
	cabin.position = center
	_world_root.add_child(cabin)

	# Piso de tábuas de madeira PBR + Parallax Displacement
	_add_box_visual("CabinWoodFloor", cabin, Vector3(0.0, 0.025, 0.0), Vector3(w, 0.05, d), mats["wood_floor"])

	# Paredes traseiras (-X e -Z) de tábuas verticais envelhecidas
	_add_static_box("CabinBackZ", cabin, Vector3(0.0, h * 0.5, -d * 0.5 + t * 0.5), Vector3(w, h, t), mats["wood_wall"], true)
	_add_static_box("CabinBackX", cabin, Vector3(-w * 0.5 + t * 0.5, h * 0.5, 0.0), Vector3(t, h, d), mats["wood_wall"], true)

	# Grupo Cutaway
	var cutaway := Node3D.new()
	cutaway.name = "CabinCutaway"
	cabin.add_child(cutaway)
	var fade_meshes: Array[MeshInstance3D] = []

	var wall_fade := PBRMaterials.make_pbr("wood_wall", Vector3(2.8, 1.4, 2.8), 1.5, 0.036, Color.WHITE, false, false)
	var roof_fade := PBRMaterials.make_pbr("roof_shingles", Vector3(3.5, 3.0, 3.5), 1.5, 0.04, Color(0.85, 0.80, 0.75), false, false)

	fade_meshes.append(_add_box_visual("CabinFrontZ", cutaway, Vector3(0.0, h * 0.5, d * 0.5 - t * 0.5), Vector3(w, h, t), wall_fade))
	fade_meshes.append(_add_box_visual("CabinFrontXN", cutaway, Vector3(w * 0.5 - t * 0.5, h * 0.5, -1.75), Vector3(t, h, 2.1), wall_fade))
	fade_meshes.append(_add_box_visual("CabinFrontXS", cutaway, Vector3(w * 0.5 - t * 0.5, h * 0.5, 1.75), Vector3(t, h, 2.1), wall_fade))
	fade_meshes.append(_add_box_visual("CabinDoorHeader", cutaway, Vector3(w * 0.5 - t * 0.5, h - 0.35, 0.0), Vector3(t, 0.70, 1.4), wall_fade))

	var roof := _add_box_visual("CabinRoof", cutaway, Vector3(0.0, h + 0.25, 0.0), Vector3(w + 0.65, 0.18, d + 0.65), roof_fade)
	roof.rotation_degrees.x = 6.0
	fade_meshes.append(roof)

	_add_collider_only("ColCabinZ", cabin, Vector3(0.0, h * 0.5, d * 0.5 - t * 0.5), Vector3(w, h, t))
	_add_collider_only("ColCabinXN", cabin, Vector3(w * 0.5 - t * 0.5, h * 0.5, -1.75), Vector3(t, h, 2.1))
	_add_collider_only("ColCabinXS", cabin, Vector3(w * 0.5 - t * 0.5, h * 0.5, 1.75), Vector3(t, h, 2.1))

	# === PROPS INTERNOS DA FOTO 1 ===
	# Mesa de trabalho + pés
	_add_static_box("WorkbenchTop", cabin, Vector3(-1.2, 0.80, -1.45), Vector3(2.1, 0.10, 0.95), mats["wood_table"], true)
	for lx in [-0.95, 0.95]:
		for lz in [-0.38, 0.38]:
			_add_box_visual("BenchLeg", cabin, Vector3(-1.2 + lx, 0.40, -1.45 + lz), Vector3(0.09, 0.80, 0.09), mats["wood_table"])

	# Abajur azul-petróleo aceso na mesa (idêntico ao da Foto 1!)
	_add_box_visual("LampStand", cabin, Vector3(-0.6, 0.96, -1.45), Vector3(0.12, 0.22, 0.12), mats["dark_metal"])
	var shade := CylinderMesh.new()
	shade.top_radius = 0.12
	shade.bottom_radius = 0.20
	shade.height = 0.24
	var shade_inst := MeshInstance3D.new()
	shade_inst.mesh = shade
	shade_inst.position = Vector3(-0.6, 1.18, -1.45)
	shade_inst.material_override = mats["lamp_shade"]
	cabin.add_child(shade_inst)

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-0.6, 1.60, -1.45)
	lamp.light_color = Color(1.0, 0.82, 0.54)
	lamp.light_energy = 1.0
	lamp.omni_range = 8.2
	cabin.add_child(lamp)
	interior_lights.append(lamp)

	# Caixa de ferramentas vermelha + baldes azuis + sacos de lixo pretos brilhantes (Foto 1!)
	_add_box_visual("RedToolbox", cabin, Vector3(-1.85, 0.96, -1.35), Vector3(0.50, 0.24, 0.25), mats["red_toolbox"])
	for bpos in [Vector3(1.5, 0.22, 1.4), Vector3(-2.3, 0.22, 0.4)]:
		var bucket := CylinderMesh.new()
		bucket.top_radius = 0.17
		bucket.bottom_radius = 0.13
		bucket.height = 0.36
		var b_inst := MeshInstance3D.new()
		b_inst.mesh = bucket
		b_inst.position = bpos
		b_inst.material_override = mats["blue_bucket"]
		cabin.add_child(b_inst)

	for bag_pos in [Vector3(0.4, 0.20, -2.1), Vector3(0.95, 0.18, -1.9), Vector3(-2.4, 0.20, 1.8)]:
		var bag := SphereMesh.new()
		bag.radius = 0.28
		bag.height = 0.42
		bag.radial_segments = 8
		bag.rings = 5
		var bg_inst := MeshInstance3D.new()
		bg_inst.mesh = bag
		bg_inst.position = bag_pos
		bg_inst.scale = Vector3(1.15, 0.82, 1.05)
		bg_inst.material_override = mats["trash_bag"]
		cabin.add_child(bg_inst)

	# Tábuas espalhadas no chão (Foto 1!)
	for plank_data in [
		[Vector3(0.1, 0.06, 0.3), 18.0],
		[Vector3(0.45, 0.06, 0.55), -34.0],
		[Vector3(-0.55, 0.06, 0.95), 54.0],
		[Vector3(0.85, 0.06, -0.35), -14.0],
	]:
		var p := _add_box_visual("FloorPlank", cabin, plank_data[0], Vector3(1.25, 0.04, 0.15), mats["wood_table"])
		p.rotation_degrees.y = plank_data[1]

	_add_static_box("CabinCrate", cabin, Vector3(-2.6, 0.48, 1.8), Vector3(0.92, 0.90, 0.92), mats["crate"], true)

	cutaway_structures.append({
		"bounds": AABB(center + Vector3(-w * 0.5, -0.5, -d * 0.5), Vector3(w, h + 1.5, d)),
		"node": cutaway,
		"meshes": fade_meshes,
		"alpha": 1.0,
	})


func _build_farm_compound(center: Vector3, mats: Dictionary) -> void:
	# Curral / Fazenda estilo Foto 2!
	var farm := Node3D.new()
	farm.name = "FarmCompound"
	farm.position = center
	_world_root.add_child(farm)

	# Abrigo coberto aberto sobre 4 pilares de madeira + cama de feno (canto norte do curral — Foto 2!)
	var shelter_pos := Vector3(2.8, 0.0, -4.4)
	var sw := 6.4
	var sd := 4.4
	var sh := 2.7
	for px in [-sw * 0.45, sw * 0.45]:
		for pz in [-sd * 0.42, sd * 0.42]:
			_add_static_box("ShelterPost", farm, shelter_pos + Vector3(px, sh * 0.5, pz), Vector3(0.18, sh, 0.18), mats["wood_table"], true)
	var s_roof := _add_box_visual("ShelterRoof", farm, shelter_pos + Vector3(0.0, sh + 0.16, 0.0), Vector3(sw + 0.5, 0.14, sd + 0.5), mats["wood_floor"])
	s_roof.rotation_degrees.x = 7.0

	# Cama de palha/feno e fardos empilhados embaixo do abrigo (Foto 2!)
	_add_box_visual("HayBedding", farm, shelter_pos + Vector3(-0.2, 0.035, 0.0), Vector3(5.6, 0.06, 3.6), mats["hay"])
	_add_static_box("HayBale1", farm, shelter_pos + Vector3(-1.8, 0.34, -0.8), Vector3(1.15, 0.65, 0.72), mats["hay"], true)
	_add_static_box("HayBale2", farm, shelter_pos + Vector3(-0.6, 0.34, -0.8), Vector3(1.15, 0.65, 0.72), mats["hay"], true)
	_add_static_box("HayBale3", farm, shelter_pos + Vector3(-1.2, 0.98, -0.8), Vector3(1.12, 0.64, 0.70), mats["hay"], true)

	# Duas casinhas de galinheiro/celeiro com teto metálico escuro (exatamente como na Foto 2!)
	for shed_pos in [Vector3(-5.2, 0.0, -3.5), Vector3(-5.2, 0.0, 0.2)]:
		_add_static_box("CoopBody", farm, shed_pos + Vector3(0.0, 0.92, 0.0), Vector3(2.3, 1.84, 1.9), mats["coop_wall"], true)
		var r1 := _add_box_visual("CoopRoofL", farm, shed_pos + Vector3(0.0, 2.02, -0.52), Vector3(2.55, 0.10, 1.25), mats["metal_roof"])
		r1.rotation_degrees.x = -26.0
		var r2 := _add_box_visual("CoopRoofR", farm, shed_pos + Vector3(0.0, 2.02, 0.52), Vector3(2.55, 0.10, 1.25), mats["metal_roof"])
		r2.rotation_degrees.x = 26.0
		_add_box_visual("CoopDoor", farm, shed_pos + Vector3(1.16, 0.65, 0.0), Vector3(0.06, 1.25, 0.72), mats["wood_table"])

	# Cochos de madeira espalhados no curral (Foto 2!)
	for tpos in [Vector3(4.6, 0.25, 0.8), Vector3(4.6, 0.25, 3.0), Vector3(1.4, 0.25, 4.6)]:
		_add_static_box("Trough", farm, tpos, Vector3(1.5, 0.48, 0.56), mats["wood_table"], true)
		_add_box_visual("TroughHay", farm, tpos + Vector3(0.0, 0.20, 0.0), Vector3(1.32, 0.12, 0.40), mats["hay"])


func _build_garden_beds(mats: Dictionary) -> void:
	# 3 canteiros 100% isolados na grama (X = -3.4 .. +0.6: folga 1.1m da varanda e 1.6m da estradinha de cascalho!)
	var bed_centers: Array[Vector3] = [Vector3(-1.4, 0.0, -10.0), Vector3(-1.4, 0.0, -6.8), Vector3(-1.4, 0.0, -3.6)]
	var crop_transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 3301

	for bc: Vector3 in bed_centers:
		_add_box_visual("BedN", _world_root, bc + Vector3(0.0, 0.08, -1.04), Vector3(4.1, 0.14, 0.10), mats["wood_table"])
		_add_box_visual("BedS", _world_root, bc + Vector3(0.0, 0.08, 1.04), Vector3(4.1, 0.14, 0.10), mats["wood_table"])
		_add_box_visual("BedW", _world_root, bc + Vector3(-2.02, 0.08, 0.0), Vector3(0.10, 0.14, 2.08), mats["wood_table"])
		_add_box_visual("BedE", _world_root, bc + Vector3(2.02, 0.08, 0.0), Vector3(0.10, 0.14, 2.08), mats["wood_table"])

		for rx in range(7):
			for rz in range(3):
				var cx: float = bc.x - 1.62 + float(rx) * 0.54 + rng.randf_range(-0.07, 0.07)
				var cz: float = bc.z - 0.58 + float(rz) * 0.58 + rng.randf_range(-0.05, 0.05)
				var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3.ONE * rng.randf_range(0.24, 0.38))
				crop_transforms.append(Transform3D(b, Vector3(cx, 0.06, cz)))

	var crop_mat := _create_foliage_material("grass_tuft.png", false, Color(0.26, 0.34, 0.12))
	_create_multimesh("GardenCropsMM", _create_crossed_quad_mesh(0.85, 0.85), crop_mat, crop_transforms, Color(0.85, 1.05, 0.72), 0.12, true)


func _build_instanced_fences(mats: Dictionary) -> void:
	# 1. Cerca branca de ripas com vãos limpos para a entrada da garagem (-11.8..-5.6) e estradinha (+2.0..+4.2)
	var white_segments := [
		[Vector3(-17.0, 0.0, -13.1), Vector3(-11.8, 0.0, -13.1)],
		[Vector3(-5.6, 0.0, -13.1), Vector3(1.8, 0.0, -13.1)],
		[Vector3(-17.0, 0.0, -13.1), Vector3(-17.0, 0.0, 14.5)],
		[Vector3(-17.0, 0.0, 14.5), Vector3(-1.0, 0.0, 14.5)],
	]
	_build_picket_fence_multimesh("WhitePicketFenceMM", white_segments, mats["picket_white"], 0.24, 1.10, 0.025)

	# 2. Cerca rústica de tábuas verticais no curral da fazenda
	var rustic_segments := [
		[Vector3(4.6, 0.0, -3.5), Vector3(20.5, 0.0, -3.5)],
		[Vector3(20.5, 0.0, -3.5), Vector3(20.5, 0.0, 11.5)],
		[Vector3(4.6, 0.0, 11.5), Vector3(20.5, 0.0, 11.5)],
		[Vector3(4.6, 0.0, -3.5), Vector3(4.6, 0.0, 1.8)],
		[Vector3(4.6, 0.0, 5.4), Vector3(4.6, 0.0, 11.5)],
	]
	_build_picket_fence_multimesh("RusticFarmFenceMM", rustic_segments, mats["wood_wall"], 0.26, 1.28, 0.08)


func _build_picket_fence_multimesh(
	mm_name: String,
	segments: Array,
	mat: Material,
	spacing: float,
	height: float,
	jitter: float
) -> void:
	var transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = mm_name.hash()

	for seg in segments:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var diff := b - a
		var length := diff.length()
		var dir := diff / maxf(length, 0.001)
		var yaw := atan2(dir.x, dir.z)

		var body := StaticBody3D.new()
		body.position = (a + b) * 0.5
		body.rotation.y = yaw
		_world_root.add_child(body)

		var col := CollisionShape3D.new()
		var cshape := BoxShape3D.new()
		cshape.size = Vector3(0.18, height, length)
		col.shape = cshape
		col.position = Vector3(0.0, height * 0.5, 0.0)
		body.add_child(col)

		for ry in [height * 0.28, height * 0.74]:
			var rail := _add_box_visual("FenceRail", body, Vector3(0.0, ry, 0.0), Vector3(0.07, 0.09, length), mat)
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

		var count := maxi(2, int(length / spacing))
		for i in range(count + 1):
			var t := float(i) / float(count)
			var pos := a.lerp(b, t)
			var h_scale := 1.0 + rng.randf_range(-jitter, jitter)
			var tilt := rng.randf_range(-jitter * 0.45, jitter * 0.45)
			var basis := Basis.from_euler(Vector3(tilt, yaw, rng.randf_range(-jitter * 0.35, jitter * 0.35)))
			basis = basis.scaled(Vector3(1.0, h_scale, 1.0))
			transforms.append(Transform3D(basis, pos + Vector3(0.0, height * 0.5 * h_scale, 0.0)))

	var picket_mesh := BoxMesh.new()
	picket_mesh.size = Vector3(0.055, height, spacing * 0.72)
	_create_multimesh(mm_name, picket_mesh, mat, transforms, Color.WHITE, 0.06, true)


func _build_world_props(mats: Dictionary) -> void:
	# Barris de chuva de madeira fora de caminhos, garagem e calçadas
	for bpos in [
		Vector3(-4.6, 0.0, -12.0),
		Vector3(-3.7, 0.0, -12.0),
		Vector3(-12.6, 0.0, 5.4),
		Vector3(5.4, 0.0, -4.4),
	]:
		_add_rain_barrel(bpos, mats)

	# Pilha de caixotes de madeira perto do quintal sul (saqueáveis!)
	_add_static_box("YardCrate1", _world_root, Vector3(-3.6, 0.46, 4.4), Vector3(0.92, 0.92, 0.92), mats["crate"], true)
	_add_static_box("YardCrate2", _world_root, Vector3(-4.65, 0.46, 4.65), Vector3(0.92, 0.92, 0.92), mats["crate"], true)
	_add_static_box("YardCrateTop", _world_root, Vector3(-4.1, 1.34, 4.5), Vector3(0.84, 0.84, 0.84), mats["crate"], true)

	loot_crates.append({"pos": Vector3(-3.6, 0.0, 4.4), "label": "Caixote de Suprimentos", "item": "food", "qty": 2, "item_name": "Enlatado", "looted": false})
	loot_crates.append({"pos": Vector3(-11.3, 0.0, 8.2), "label": "Caixa de Ferramentas", "item": "bandage", "qty": 2, "item_name": "Bandagem", "looted": false})
	loot_crates.append({"pos": Vector3(-4.6, 0.0, -12.0), "label": "Barril de Água", "item": "water", "qty": 2, "item_name": "Garrafa d'Água", "looted": false})
	loot_crates.append({"pos": Vector3(-4.5, 0.0, -26.8), "label": "Galões da Garagem", "item": "fuel", "qty": 1, "item_name": "Galão de Gasolina", "looted": false})

	# Mesa de piquenique detalhada com ripas + pés em A + 3 cadeiras brancas de braço (EXATO tg7l36.jpg!)
	var pt := Vector3(-7.6, 0.0, 1.4)
	_add_collider_only("PicnicCol", _world_root, pt + Vector3(0.0, 0.45, 0.0), Vector3(1.85, 0.90, 1.55))
	for pz in [-0.30, -0.10, 0.10, 0.30]:
		_add_box_visual("PicnicPlank", _world_root, pt + Vector3(0.0, 0.74, pz), Vector3(1.80, 0.06, 0.17), mats["wood_table"])
	for bz in [-0.66, 0.66]:
		_add_box_visual("PicnicBench", _world_root, pt + Vector3(0.0, 0.43, bz), Vector3(1.80, 0.06, 0.26), mats["wood_table"])
	for lx in [-0.65, 0.65]:
		var leg1 := _add_box_visual("PicnicLegA", _world_root, pt + Vector3(lx, 0.38, -0.22), Vector3(0.09, 0.80, 0.09), mats["wood_table"])
		leg1.rotation_degrees.x = 24.0
		var leg2 := _add_box_visual("PicnicLegB", _world_root, pt + Vector3(lx, 0.38, 0.22), Vector3(0.09, 0.80, 0.09), mats["wood_table"])
		leg2.rotation_degrees.x = -24.0
		_add_box_visual("PicnicCross", _world_root, pt + Vector3(lx, 0.38, 0.0), Vector3(0.08, 0.08, 1.48), mats["wood_table"])

	for ch_spec in [
		[pt + Vector3(-1.45, 0.0, 0.05), 25.0],
		[pt + Vector3(1.42, 0.0, -0.35), -145.0],
		[pt + Vector3(1.52, 0.0, 0.48), -125.0],
	]:
		var ch := Node3D.new()
		ch.position = ch_spec[0]
		ch.rotation_degrees.y = ch_spec[1]
		_world_root.add_child(ch)
		_add_box_visual("ChairSeat", ch, Vector3(0.0, 0.42, 0.0), Vector3(0.50, 0.06, 0.48), mats["picket_white"])
		var cback := _add_box_visual("ChairBack", ch, Vector3(0.0, 0.68, 0.22), Vector3(0.50, 0.46, 0.06), mats["picket_white"])
		cback.rotation_degrees.x = 12.0
		_add_box_visual("ChairArmL", ch, Vector3(-0.24, 0.56, 0.02), Vector3(0.06, 0.06, 0.46), mats["picket_white"])
		_add_box_visual("ChairArmR", ch, Vector3(0.24, 0.56, 0.02), Vector3(0.06, 0.06, 0.46), mats["picket_white"])
		for clx in [-0.21, 0.21]:
			for clz in [-0.19, 0.19]:
				_add_box_visual("ChairLeg", ch, Vector3(clx, 0.21, clz), Vector3(0.045, 0.42, 0.045), mats["picket_white"])

	# Caixa de correio na ponta da entrada da casa junto à calçada (EXATO tg7l36.jpg!)
	var mb := Vector3(-11.9, 0.0, -13.3)
	_add_box_visual("MailboxPost", _world_root, mb + Vector3(0.0, 0.52, 0.0), Vector3(0.09, 1.04, 0.09), mats["wood_table"])
	_add_box_visual("MailboxHead", _world_root, mb + Vector3(0.0, 1.08, 0.0), Vector3(0.22, 0.22, 0.44), mats["picket_white"])
	_add_box_visual("MailboxFlag", _world_root, mb + Vector3(0.12, 1.14, -0.04), Vector3(0.02, 0.16, 0.04), mats["red_toolbox"])

	# Fogueira crepitante de acampamento com luz laranja quente (Foto 7c9y7g!)
	var cf := Vector3(16.5, 0.0, -7.2)
	for a_i in range(6):
		var ang := float(a_i) * (TAU / 6.0)
		_add_box_visual("FireStone", _world_root, cf + Vector3(cos(ang) * 0.42, 0.10, sin(ang) * 0.42), Vector3(0.22, 0.18, 0.22), mats["concrete"])
	_add_box_visual("FireLog1", _world_root, cf + Vector3(0.0, 0.12, 0.0), Vector3(0.65, 0.12, 0.14), mats["bark"]).rotation_degrees.y = 25.0
	_add_box_visual("FireLog2", _world_root, cf + Vector3(0.0, 0.14, 0.0), Vector3(0.65, 0.12, 0.14), mats["bark"]).rotation_degrees.y = -35.0
	var ember_mat := PBRMaterials.make_solid(Color(1.0, 0.48, 0.10), 0.3)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.42, 0.08)
	ember_mat.emission_energy_multiplier = 2.8
	_add_box_visual("FireFlame", _world_root, cf + Vector3(0.0, 0.26, 0.0), Vector3(0.28, 0.34, 0.28), ember_mat)
	campfire_light = OmniLight3D.new()
	campfire_light.position = cf + Vector3(0.0, 0.75, 0.0)
	campfire_light.light_color = Color(1.0, 0.56, 0.20)
	campfire_light.light_energy = 2.4
	campfire_light.omni_range = 9.5
	_world_root.add_child(campfire_light)

	# Postes de iluminação noturna azulados LIMPOS no meio-fio norte (ksjf5s.jpg!)
	for pole_pos in [Vector3(-12.5, 0.0, -21.5), Vector3(0.0, 0.0, -21.5), Vector3(14.5, 0.0, -21.5)]:
		_add_static_box("StreetPole", _world_root, pole_pos + Vector3(0.0, 2.8, 0.0), Vector3(0.16, 5.6, 0.16), mats["dark_metal"], true)
		_add_box_visual("StreetArm", _world_root, pole_pos + Vector3(0.0, 5.4, 0.72), Vector3(0.10, 0.10, 1.45), mats["dark_metal"])
		_add_box_visual("StreetHead", _world_root, pole_pos + Vector3(0.0, 5.34, 1.38), Vector3(0.26, 0.12, 0.38), mats["lamp_shade"])
		var sl := OmniLight3D.new()
		sl.position = pole_pos + Vector3(0.0, 5.2, 1.35)
		sl.light_color = Color(0.46, 0.62, 1.0)
		sl.light_energy = 0.0
		sl.omni_range = 17.5
		sl.omni_attenuation = 1.65
		_world_root.add_child(sl)
		street_lights.append(sl)


func _build_instanced_trees(mats: Dictionary) -> void:
	# Pinheiros cônicos no jardim (EXATO como tg7l36.jpg e 1v66w0.jpg — ZERO sobreposição com rua/carros!)
	_build_conifer_pine(Vector3(-15.5, 0.0, -10.8), 1.05, mats)
	_build_conifer_pine(Vector3(-16.2, 0.0, 1.8), 1.15, mats)
	_build_conifer_pine(Vector3(10.8, 0.0, -10.2), 1.10, mats)
	_build_conifer_pine(Vector3(20.0, 0.0, -10.6), 1.22, mats)

	# Árvores caducas 100% em áreas gramadas (REMOVIDAS do asfalto, estacionamento e calçada!)
	var tree_specs := [
		[Vector3(-20.2, 0.0, -9.5), 1.15, false],
		[Vector3(-19.8, 0.0, 3.8), 1.25, true],
		[Vector3(-19.2, 0.0, 15.5), 1.05, false],
		[Vector3(-6.2, 0.0, 17.5), 1.18, true],
		[Vector3(4.5, 0.0, 15.8), 1.28, true],
		[Vector3(14.5, 0.0, 16.2), 1.12, false],
		[Vector3(22.0, 0.0, 14.0), 1.08, false],
		[Vector3(21.5, 0.0, -9.8), 1.12, false],
		[Vector3(-20.5, 0.0, -29.0), 1.22, false],
		[Vector3(19.5, 0.0, -29.5), 1.16, true],
		# Perímetro externo do mapa 96x96m
		[Vector3(-28.0, 0.0, -12.0), 1.32, false],
		[Vector3(-30.0, 0.0, 2.0), 1.24, true],
		[Vector3(-27.0, 0.0, 18.0), 1.30, false],
		[Vector3(-16.0, 0.0, 26.0), 1.20, false],
		[Vector3(-2.0, 0.0, 27.0), 1.35, true],
		[Vector3(12.0, 0.0, 26.0), 1.22, false],
		[Vector3(34.0, 0.0, -10.0), 1.25, false],
		[Vector3(35.0, 0.0, 4.0), 1.30, true],
		[Vector3(34.0, 0.0, 17.0), 1.18, false],
		[Vector3(-26.0, 0.0, -34.0), 1.32, false],
		[Vector3(22.0, 0.0, -35.0), 1.22, true],
		[Vector3(35.0, 0.0, -26.0), 1.26, false],
		[Vector3(-34.0, 0.0, -2.0), 1.38, false],
	]

	var green_leaves: Array[Transform3D] = []
	var autumn_leaves: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7701

	for spec in tree_specs:
		var pos: Vector3 = spec[0]
		var sc: float = spec[1]
		var is_autumn: bool = spec[2]

		# Tronco + galhos físicos
		var body := StaticBody3D.new()
		body.position = pos
		_world_root.add_child(body)

		var col := CollisionShape3D.new()
		var tshape := CylinderShape3D.new()
		tshape.radius = 0.28 * sc
		tshape.height = 2.6 * sc
		col.shape = tshape
		col.position = Vector3(0.0, 1.3 * sc, 0.0)
		body.add_child(col)

		var trunk_m := CylinderMesh.new()
		trunk_m.top_radius = 0.16 * sc
		trunk_m.bottom_radius = 0.30 * sc
		trunk_m.height = 2.8 * sc
		trunk_m.radial_segments = 8
		var t_inst := MeshInstance3D.new()
		t_inst.mesh = trunk_m
		t_inst.position = Vector3(0.0, 1.4 * sc, 0.0)
		t_inst.material_override = mats["bark"]
		body.add_child(t_inst)

		# 3 galhos principais divergindo para a copa
		for b_i in range(3):
			var b_ang := float(b_i) * (TAU / 3.0) + rng.randf_range(-0.3, 0.3)
			var branch_m := CylinderMesh.new()
			branch_m.top_radius = 0.07 * sc
			branch_m.bottom_radius = 0.12 * sc
			branch_m.height = 1.6 * sc
			branch_m.radial_segments = 6
			var br := MeshInstance3D.new()
			br.mesh = branch_m
			br.position = Vector3(cos(b_ang) * 0.42 * sc, 2.55 * sc, sin(b_ang) * 0.42 * sc)
			br.rotation = Vector3(sin(b_ang) * 0.55, 0.0, -cos(b_ang) * 0.55)
			br.material_override = mats["bark"]
			body.add_child(br)

		# 42 cartas de folhagem alpha-cutout formando uma copa rica e arejada (zero esferas!)
		var target_arr := autumn_leaves if is_autumn else green_leaves
		var canopy_center := pos + Vector3(0.0, 3.35 * sc, 0.0)
		for _c in range(42):
			var theta := rng.randf_range(0.0, TAU)
			var phi := rng.randf_range(-0.42, 0.88)
			var rad := rng.randf_range(0.35, 1.95) * sc
			var offset := Vector3(
				cos(theta) * cos(phi) * rad,
				sin(phi) * rad * 0.88,
				sin(theta) * cos(phi) * rad
			)
			var card_scale := rng.randf_range(1.25, 1.95) * sc
			var rot := Vector3(
				rng.randf_range(-0.55, 0.55),
				rng.randf_range(0.0, TAU),
				rng.randf_range(-0.55, 0.55)
			)
			var b := Basis.from_euler(rot).scaled(Vector3.ONE * card_scale)
			target_arr.append(Transform3D(b, canopy_center + offset))

	var leaf_quad := _create_crossed_quad_mesh(1.0, 1.0)
	var green_mat := _create_foliage_material("tree_leaves_green.png", true, Color(0.24, 0.34, 0.12))
	var autumn_mat := _create_foliage_material("tree_leaves_autumn.png", true, Color(0.42, 0.26, 0.10))

	_create_multimesh("TreeCanopyGreenMM", leaf_quad, green_mat, green_leaves, Color(1.0, 1.0, 1.0), 0.14, true)
	_create_multimesh("TreeCanopyAutumnMM", leaf_quad, autumn_mat, autumn_leaves, Color(1.0, 1.0, 1.0), 0.14, true)


func _build_instanced_grass_and_weeds() -> void:
	# 2.800+ tufos de grama + 650+ flores silvestres em 2 draw calls via MultiMeshInstance3D!
	var grass_transforms: Array[Transform3D] = []
	var weed_transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001

	for _i in range(4200):
		var wx := rng.randf_range(-38.0, 38.0)
		var wz := rng.randf_range(-34.0, 32.0)
		if _is_grass_excluded(wx, wz):
			continue

		# Densidade maior perto de bordas (estradas, cercas, árvores) e manchas orgânicas
		var patch := 0.5 + 0.5 * sin(wx * 0.22) * cos(wz * 0.25)
		if rng.randf() > (0.42 + patch * 0.45):
			continue

		var is_weed := rng.randf() < 0.19
		var sc := rng.randf_range(0.45, 0.88) if not is_weed else rng.randf_range(0.55, 0.98)
		var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc, sc * rng.randf_range(0.75, 1.25), sc))
		var xf := Transform3D(b, Vector3(wx, 0.0, wz))
		if is_weed:
			weed_transforms.append(xf)
		else:
			grass_transforms.append(xf)

	var tuft_mesh := _create_crossed_quad_mesh(0.75, 0.62)
	var grass_mat := _create_foliage_material("grass_tuft.png", false, Color(0.24, 0.30, 0.10))
	var weed_mat := _create_foliage_material("weed_flowers.png", false, Color(0.26, 0.32, 0.12))

	_create_multimesh("GrassTuftsMM", tuft_mesh, grass_mat, grass_transforms, Color(0.95, 0.98, 0.88), 0.16, false)
	_create_multimesh("WildflowersMM", tuft_mesh, weed_mat, weed_transforms, Color(1.0, 1.0, 0.96), 0.12, false)


func _is_grass_excluded(wx: float, wz: float) -> bool:
	var pt := Vector2(wx, wz)
	for r in _building_footprints:
		if r.has_point(pt):
			return true
	for r in _excluded_grass_rects:
		if r.has_point(pt):
			return true
	return false


func _create_foliage_material(tex_name: String, is_canopy: bool, backlight: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/zomboid_foliage.gdshader")
	mat.set_shader_parameter("foliage_tex", PBRMaterials.load_tex(tex_name))
	mat.set_shader_parameter("is_canopy", is_canopy)
	mat.set_shader_parameter("wind_strength", 0.08 if is_canopy else 0.11)
	mat.set_shader_parameter("wind_speed", 1.35 if is_canopy else 1.85)
	mat.set_shader_parameter("backlight_tint", backlight)
	_foliage_materials.append(mat)
	return mat


func _create_multimesh(
	mm_name: String,
	mesh_res: Mesh,
	mat: Material,
	transforms: Array[Transform3D],
	base_tint: Color,
	color_var: float,
	cast_shadows: bool
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh_res
	mm.instance_count = transforms.size()

	var rng := RandomNumberGenerator.new()
	rng.seed = mm_name.hash() + 17
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		var shade := rng.randf_range(1.0 - color_var, 1.0 + color_var)
		var warm := rng.randf_range(-0.04, 0.04)
		mm.set_instance_color(i, Color(
			clampf(base_tint.r * shade + warm, 0.0, 1.2),
			clampf(base_tint.g * shade, 0.0, 1.2),
			clampf(base_tint.b * shade - warm * 0.5, 0.0, 1.2),
			1.0
		))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = mm_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	_world_root.add_child(mmi)
	return mmi


func _create_crossed_quad_mesh(width: float, height: float) -> ArrayMesh:
	# 2 planos cruzados em X (forma volumétrica leve para grama e folhagem 3D!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	for angle in [0.0, PI * 0.5, PI * 0.25]:
		var dx := cos(angle) * hw
		var dz := sin(angle) * hw
		var bl := Vector3(-dx, 0.0, -dz)
		var br := Vector3(dx, 0.0, dz)
		var tr := Vector3(dx, height, dz)
		var tl := Vector3(-dx, height, -dz)

		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(tl)

		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(br)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)
	st.generate_normals()
	return st.commit()


func _build_conifer_pine(pos: Vector3, sc: float, mats: Dictionary) -> void:
	# Pinheiro cônico de folhagem em camadas (EXATO tg7l36.jpg e 1v66w0.jpg!)
	var body := StaticBody3D.new()
	body.position = pos
	_world_root.add_child(body)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.22 * sc
	cs.height = 2.4 * sc
	col.shape = cs
	col.position = Vector3(0.0, 1.2 * sc, 0.0)
	body.add_child(col)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.09 * sc
	trunk.bottom_radius = 0.18 * sc
	trunk.height = 1.6 * sc
	trunk.radial_segments = 8
	var ti := MeshInstance3D.new()
	ti.mesh = trunk
	ti.position = Vector3(0.0, 0.8 * sc, 0.0)
	ti.material_override = mats["bark"]
	body.add_child(ti)

	var pine_tex := PBRMaterials.load_tex("pine_needles.png")
	var pmat := StandardMaterial3D.new()
	pmat.albedo_texture = pine_tex
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pmat.alpha_scissor_threshold = 0.38
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pmat.roughness = 0.92
	pmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	for tier in range(5):
		var ty := (0.95 + float(tier) * 0.72) * sc
		var w_tier := (2.05 - float(tier) * 0.34) * sc
		var h_tier := (1.28 - float(tier) * 0.12) * sc
		for rot_i in range(3):
			var qm := QuadMesh.new()
			qm.size = Vector2(w_tier, h_tier)
			var qi := MeshInstance3D.new()
			qi.mesh = qm
			qi.position = Vector3(0.0, ty, 0.0)
			qi.rotation_degrees = Vector3(-14.0, float(rot_i) * 60.0 + float(tier) * 25.0, 0.0)
			qi.material_override = pmat
			body.add_child(qi)


func _add_window(parent_node: Node3D, pos: Vector3, rot_y: float, mats: Dictionary) -> void:
	# Janela vista pelo lado INTERNO da parede traseira (sem venezianas externas dentro da sala!)
	var win := Node3D.new()
	win.position = pos
	win.rotation_degrees.y = rot_y
	parent_node.add_child(win)
	_add_box_visual("WinFrame", win, Vector3.ZERO, Vector3(1.12, 1.24, 0.08), mats["wood_table"])
	_add_box_visual("WinGlass", win, Vector3(0.0, 0.0, 0.02), Vector3(0.92, 1.04, 0.06), mats["window_glass"])
	_add_box_visual("WinMullionV", win, Vector3(0.0, 0.0, 0.055), Vector3(0.05, 1.04, 0.03), mats["wood_table"])
	_add_box_visual("WinMullionH", win, Vector3(0.0, 0.0, 0.055), Vector3(0.92, 0.05, 0.03), mats["wood_table"])


func _add_window_to_list(
	parent_node: Node3D,
	pos: Vector3,
	rot_y: float,
	mats: Dictionary,
	list: Array[MeshInstance3D]
) -> void:
	var win := Node3D.new()
	win.position = pos
	win.rotation_degrees.y = rot_y
	parent_node.add_child(win)
	var f_mat := PBRMaterials.make_solid(Color(0.24, 0.17, 0.11), 0.78, 0.0, false)
	var g_mat := PBRMaterials.make_solid(Color(0.08, 0.11, 0.14), 0.18, 0.12, false)
	var s_mat := PBRMaterials.make_solid(Color(0.49, 0.34, 0.22), 0.84, 0.0, false)
	list.append(_add_box_visual("WinFrame", win, Vector3.ZERO, Vector3(1.12, 1.24, 0.08), f_mat))
	list.append(_add_box_visual("WinGlass", win, Vector3(0.0, 0.0, 0.02), Vector3(0.92, 1.04, 0.06), g_mat))
	list.append(_add_box_visual("WinMullionV", win, Vector3(0.0, 0.0, 0.055), Vector3(0.05, 1.04, 0.03), f_mat))
	list.append(_add_box_visual("WinMullionH", win, Vector3(0.0, 0.0, 0.055), Vector3(0.92, 0.05, 0.03), f_mat))
	list.append(_add_box_visual("ShutterL", win, Vector3(-0.74, 0.0, 0.02), Vector3(0.32, 1.22, 0.06), s_mat))
	list.append(_add_box_visual("ShutterR", win, Vector3(0.74, 0.0, 0.02), Vector3(0.32, 1.22, 0.06), s_mat))


func _add_rain_barrel(pos: Vector3, mats: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	_world_root.add_child(body)
	var col := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.34
	c.height = 0.94
	col.shape = c
	col.position = Vector3(0.0, 0.47, 0.0)
	body.add_child(col)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.33
	cyl.bottom_radius = 0.31
	cyl.height = 0.92
	cyl.radial_segments = 12
	var bi := MeshInstance3D.new()
	bi.mesh = cyl
	bi.position = Vector3(0.0, 0.46, 0.0)
	bi.material_override = mats["wood_wall"]
	body.add_child(bi)

	# Aros metálicos do barril
	for hy in [0.22, 0.72]:
		var hoop := CylinderMesh.new()
		hoop.top_radius = 0.335
		hoop.bottom_radius = 0.335
		hoop.height = 0.05
		hoop.radial_segments = 12
		var hi := MeshInstance3D.new()
		hi.mesh = hoop
		hi.position = Vector3(0.0, hy, 0.0)
		hi.material_override = mats["dark_metal"]
		body.add_child(hi)


func _spawn_dummy(pos: Vector3) -> void:
	var dummy := TestDummy.new()
	dummy.name = "TestDummy_%d" % (dummies.size() + 1)
	dummy.position = pos
	_world_root.add_child(dummy)
	dummies.append(dummy)


func _build_rain_particles() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.position = Vector3(0.0, 12.0, 0.0)
	rain_particles.amount = 520
	rain_particles.lifetime = 0.85
	rain_particles.emitting = false
	rain_particles.visible = false
	rain_particles.visibility_aabb = AABB(Vector3(-28, -16, -28), Vector3(56, 22, 56))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(22.0, 1.0, 22.0)
	proc.direction = Vector3(-0.18, -1.0, 0.12)
	proc.spread = 1.5
	proc.initial_velocity_min = 17.0
	proc.initial_velocity_max = 22.0
	proc.gravity = Vector3.ZERO
	rain_particles.process_material = proc

	var drop := BoxMesh.new()
	drop.size = Vector3(0.018, 0.46, 0.018)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.76, 0.84, 0.94, 0.30)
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


func _build_street_details(mats: Dictionary) -> void:
	# Faixa amarela central da rua asfaltada + calçadas de concreto com juntas + hidrante vermelho (Foto 2!)
	_add_box_visual("YellowLineMain", _world_root, Vector3(0.0, 0.016, -18.0), Vector3(88.0, 0.01, 0.18), mats["yellow_paint"])
	_add_box_visual("YellowLineEast", _world_root, Vector3(27.0, 0.016, 0.0), Vector3(0.18, 0.01, 88.0), mats["yellow_paint"])

	# Calçadas de concreto de placas quadradas (exatamente como na Foto 2!)
	_add_box_visual("SidewalkSouth", _world_root, Vector3(-10.0, 0.025, -14.1), Vector3(62.0, 0.05, 1.5), mats["sidewalk"])
	_add_box_visual("SidewalkNorth", _world_root, Vector3(-4.0, 0.025, -21.9), Vector3(44.0, 0.05, 1.5), mats["sidewalk"])

	# Faixas de vaga de estacionamento no pátio do galpão (Foto 1!)
	for sx in [-8.0, -3.5, 1.0, 5.5, 10.0]:
		_add_box_visual("ParkingLine", _world_root, Vector3(sx, 0.018, -24.2), Vector3(0.12, 0.01, 4.4), mats["yellow_paint"])

	# Faixa de pedestres branca na esquina (Foto ksjf5s!)
	for cw_z in [-20.4, -19.2, -18.0, -16.8, -15.6]:
		_add_box_visual("CrosswalkStripe", _world_root, Vector3(21.2, 0.017, cw_z), Vector3(2.2, 0.01, 0.55), mats["picket_white"])

	# Hidrante vermelho clássico na guia externa da calçada (livre da cerca!)
	var hyd := Node3D.new()
	hyd.position = Vector3(-4.8, 0.04, -14.70)
	_world_root.add_child(hyd)
	var hc := CylinderMesh.new()
	hc.top_radius = 0.14
	hc.bottom_radius = 0.16
	hc.height = 0.68
	var hi := MeshInstance3D.new()
	hi.mesh = hc
	hi.position = Vector3(0.0, 0.34, 0.0)
	hi.material_override = mats["red_toolbox"]
	hyd.add_child(hi)
	_add_box_visual("HydrantNozzle", hyd, Vector3(0.0, 0.48, 0.0), Vector3(0.42, 0.12, 0.14), mats["red_toolbox"])


func _build_brick_warehouse(center: Vector3, mats: Dictionary) -> void:
	# Prédio comercial / Galpão de tijolos vermelhos estilo MASS-GENFAC & VALU INSURANCE (Fotos 1, 2 e 7c9y7g!)
	var w := 18.0
	var d := 8.5
	var h := 4.4
	var bldg := Node3D.new()
	bldg.name = "BrickWarehouse"
	bldg.position = center
	_world_root.add_child(bldg)

	_add_static_box("WarehouseMain", bldg, Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d), mats["brick_red"], true)
	_add_box_visual("BrickBaseTrim", bldg, Vector3(0.0, 0.36, d * 0.5 + 0.04), Vector3(w + 0.16, 0.72, 0.14), mats["picket_white"])
	_add_box_visual("BrickMidTrim", bldg, Vector3(0.0, 2.75, d * 0.5 + 0.05), Vector3(w + 0.20, 0.22, 0.18), mats["picket_white"])
	_add_box_visual("WarehouseAwning", bldg, Vector3(0.0, 2.65, d * 0.5 + 0.72), Vector3(w + 0.4, 0.14, 1.45), mats["dark_metal"])
	_add_box_visual("WarehouseRoof", bldg, Vector3(0.0, h + 0.08, 0.0), Vector3(w + 0.24, 0.18, d + 0.24), mats["roof_shingles"])

	for gx in [-4.5, 1.2]:
		_add_box_visual("GarageDoor", bldg, Vector3(gx, 1.32, d * 0.5 + 0.03), Vector3(3.6, 2.55, 0.12), mats["metal_door"])
	_add_box_visual("ShopWindow", bldg, Vector3(6.2, 1.45, d * 0.5 + 0.04), Vector3(3.2, 1.85, 0.12), mats["window_glass"])
	_add_box_visual("SignBoard", bldg, Vector3(0.0, 3.35, d * 0.5 + 0.08), Vector3(6.4, 0.65, 0.10), mats["sign_blue"])

	# Letreiro neon "OPEN" rosa/laranja brilhando na vitrine (Foto 7c9y7g!)
	var neon_mat := PBRMaterials.make_solid(Color(1.0, 0.32, 0.62), 0.2)
	neon_mat.emission_enabled = true
	neon_mat.emission = Color(1.0, 0.28, 0.58)
	neon_mat.emission_energy_multiplier = 2.6
	_add_box_visual("NeonOpen", bldg, Vector3(6.2, 1.95, d * 0.5 + 0.14), Vector3(1.15, 0.32, 0.06), neon_mat)
	var neon_light := OmniLight3D.new()
	neon_light.position = Vector3(6.2, 1.95, d * 0.5 + 0.9)
	neon_light.light_color = Color(1.0, 0.35, 0.65)
	neon_light.light_energy = 1.4
	neon_light.omni_range = 6.5
	bldg.add_child(neon_light)
	interior_lights.append(neon_light)

	for wx in [-6.5, -2.5, 2.5, 6.5]:
		_add_box_visual("UpperWin", bldg, Vector3(wx, 3.65, d * 0.5 + 0.04), Vector3(0.95, 1.05, 0.10), mats["window_glass"])

	for lx in [-6.0, 4.0]:
		var pl := OmniLight3D.new()
		pl.position = Vector3(lx, 2.9, d * 0.5 + 1.4)
		pl.light_color = Color(1.0, 0.85, 0.56)
		pl.light_energy = 0.85
		pl.omni_range = 11.5
		bldg.add_child(pl)
		interior_lights.append(pl)


func _build_vehicles() -> void:
	# 5 carros 3D esculpidos com folga garantida (ZERO sobreposição com casa, toldo, árvores ou calçada!)
	var specs := [
		[Vector3(-7.4, 0.02, -10.8), -12.0, ZomboidVehicle.VehicleStyle.PICKUP_RED],   # Hatchback vermelho 100% visível na garagem (tg7l36!)
		[Vector3(-7.6, 0.02, -16.4), -90.0, ZomboidVehicle.VehicleStyle.SEDAN_BLUE],  # Sedan azul na pista sul
		[Vector3(2.2, 0.02, -16.4), 90.0, ZomboidVehicle.VehicleStyle.POLICE_CRUISER], # Viatura Polícia Knox livre na pista sul
		[Vector3(12.2, 0.02, -16.4), -90.0, ZomboidVehicle.VehicleStyle.PICKUP_RED],  # Hatchback vermelho na pista leste
		[Vector3(5.6, 0.02, -24.2), 90.0, ZomboidVehicle.VehicleStyle.DELIVERY_VAN],  # Van paralela no estacionamento (folga >1.5m do toldo!)
	]
	for i in range(specs.size()):
		var car := ZomboidVehicle.new()
		car.name = "Vehicle_%d" % (i + 1)
		car.position = specs[i][0]
		car.rotation_degrees.y = specs[i][1]
		car.style = specs[i][2]
		_world_root.add_child(car)
		vehicles.append(car)


func _build_zombies() -> void:
	# 14 Zumbis IA posicionados com folga real (> 2m de qualquer carro ou parede!)
	var positions: Array[Vector3] = [
		Vector3(-3.8, 0.05, -18.8),
		Vector3(-2.1, 0.05, -17.6),
		Vector3(-0.8, 0.05, -19.4),
		Vector3(6.8, 0.05, -18.6),
		Vector3(8.2, 0.05, -19.6),
		Vector3(-11.8, 0.05, -23.5),
		Vector3(-7.0, 0.05, -24.5),
		Vector3(10.6, 0.05, -24.0),
		Vector3(16.6, 0.05, -18.4),
		Vector3(25.2, 0.05, -6.5),
		Vector3(25.5, 0.05, 4.2),
		Vector3(-16.2, 0.05, -18.5),
		Vector3(6.2, 0.05, 13.8),
		Vector3(-3.2, 0.05, 15.2),
	]
	for i in range(positions.size()):
		var z := ZomboidZombie.new()
		z.name = "Zombie_%d" % (i + 1)
		z.position = positions[i]
		_world_root.add_child(z)
		zombies.append(z)


func _build_materials() -> Dictionary:
	var mats: Dictionary = {}
	mats["wood_floor"] = PBRMaterials.make_pbr("wood_floor", Vector3(2.8, 2.8, 2.8), 0.72, 0.018, Color.WHITE, false, false)
	mats["wood_wall"] = PBRMaterials.make_pbr("wood_wall", Vector3(2.4, 1.4, 2.4), 0.78, 0.020, Color.WHITE, false, false)
	mats["brick_red"] = PBRMaterials.make_pbr("brick_red", Vector3(4.2, 2.0, 4.2), 0.85, 0.022, Color.WHITE, false, false)
	mats["sidewalk"] = PBRMaterials.make_pbr("sidewalk", Vector3(14.0, 1.0, 1.0), 0.58, 0.014, Color.WHITE, false, false)
	mats["siding_white"] = PBRMaterials.make_pbr("siding_white", Vector3(2.2, 1.0, 2.2), 0.76, 0.018, Color(0.96, 0.96, 0.94), false, false)
	mats["roof_shingles"] = PBRMaterials.make_pbr("roof_shingles", Vector3(3.6, 2.6, 3.6), 0.95, 0.026, Color.WHITE, false, false)
	mats["metal_roof"] = PBRMaterials.make_pbr("metal_roof", Vector3(2.2, 2.2, 2.2), 0.82, 0.020, Color.WHITE, false, false)
	mats["hay"] = PBRMaterials.make_pbr("hay", Vector3(2.0, 2.0, 2.0), 0.72, 0.018, Color.WHITE, false, false)
	mats["crate"] = PBRMaterials.make_pbr("wood_floor", Vector3(1.0, 1.0, 1.0), 0.60, 0.014, Color(0.95, 0.88, 0.78), false, false)
	mats["wood_table"] = PBRMaterials.make_pbr("wood_wall", Vector3(1.2, 1.2, 1.2), 0.56, 0.012, Color(0.84, 0.76, 0.66), false, false)
	mats["coop_wall"] = PBRMaterials.make_pbr("wood_wall", Vector3(1.5, 1.2, 1.5), 0.62, 0.014, Color(1.14, 1.12, 1.04), false, false)
	mats["concrete"] = PBRMaterials.make_pbr("sidewalk", Vector3(2.0, 2.0, 2.0), 0.48, 0.012, Color(0.96, 0.96, 0.93), false, false)
	mats["bark"] = PBRMaterials.make_pbr("wood_wall", Vector3(1.4, 2.0, 1.4), 0.82, 0.018, Color(0.66, 0.56, 0.46), false, false)
	mats["sofa"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(1.6, 1.6, 1.6), 0.65, 0.0, Color(0.92, 0.84, 0.72))

	mats["picket_white"] = PBRMaterials.make_solid(Color(0.86, 0.86, 0.83), 0.82)
	mats["yellow_paint"] = PBRMaterials.make_solid(Color(0.80, 0.72, 0.24), 0.86)
	mats["metal_door"] = PBRMaterials.make_solid(Color(0.70, 0.71, 0.70), 0.68, 0.20)
	mats["sign_blue"] = PBRMaterials.make_solid(Color(0.16, 0.34, 0.66), 0.55)
	mats["shutter"] = PBRMaterials.make_solid(Color(0.49, 0.34, 0.22), 0.84)
	mats["window_glass"] = PBRMaterials.make_solid(Color(0.09, 0.12, 0.15), 0.20, 0.14)
	mats["dark_metal"] = PBRMaterials.make_solid(Color(0.18, 0.20, 0.22), 0.56, 0.45)
	mats["red_toolbox"] = PBRMaterials.make_solid(Color(0.64, 0.16, 0.14), 0.46, 0.22)
	mats["blue_bucket"] = PBRMaterials.make_solid(Color(0.22, 0.34, 0.58), 0.50)
	mats["trash_bag"] = PBRMaterials.make_solid(Color(0.08, 0.08, 0.09), 0.36, 0.05)
	mats["rug"] = PBRMaterials.make_solid(Color(0.46, 0.24, 0.19), 0.94)

	var lamp_mat := PBRMaterials.make_solid(Color(0.36, 0.58, 0.62), 0.50)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.95, 0.82, 0.54)
	lamp_mat.emission_energy_multiplier = 0.65
	mats["lamp_shade"] = lamp_mat

	return mats
