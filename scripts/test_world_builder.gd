@tool
class_name TestWorldBuilder
extends Node3D

const WORLD_SIZE: float = 96.0
const HALF_WORLD: float = 48.0

var cutaway_structures: Array[Dictionary] = []
var interior_lights: Array[OmniLight3D] = []
var house_lights: Array[OmniLight3D] = []
var house_window_mats: Array[StandardMaterial3D] = []
var street_lights: Array[OmniLight3D] = []
var campfire_light: OmniLight3D
var tv_screen_mat: StandardMaterial3D
var neon_mat: StandardMaterial3D
var street_lamp_mat: StandardMaterial3D
var interactive_doors: Array[Dictionary] = []
var light_switch_pos: Vector3 = Vector3.ZERO
var generator_pos: Vector3 = Vector3.ZERO
var grid_power_on: bool = true
var house_switch_on: bool = true
var generator_running: bool = false
var is_night_dark: bool = false
var _rain_active: bool = false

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
var _house_bounds: AABB = AABB()
var _flicker_time: float = 0.0


func _ready() -> void:
	_build_world()


func is_player_inside_house(pos: Vector3) -> bool:
	return _house_bounds.has_point(pos)


var _last_foliage_pos: Vector3 = Vector3(999.0, 0.0, 999.0)


func update_dynamic_effects(player_pos: Vector3, delta: float) -> void:
	_flicker_time += delta
	if is_instance_valid(campfire_light) and campfire_light.visible:
		campfire_light.light_energy = 2.6 + sin(_flicker_time * 9.5) * 0.40 + cos(_flicker_time * 15.2) * 0.22

	# 0. Não chove dentro da casa! (mantém interior limpo estilo Project Zomboid)
	if is_instance_valid(rain_particles):
		var show_rain := _rain_active and not is_player_inside_house(player_pos)
		if rain_particles.visible != show_rain:
			rain_particles.visible = show_rain
			rain_particles.emitting = show_rain

	# 1. Atualiza posição do jogador nos shaders de grama somente quando se move
	if player_pos.distance_squared_to(_last_foliage_pos) > 0.0025:
		_last_foliage_pos = player_pos
		for fmat in _foliage_materials:
			if is_instance_valid(fmat):
				fmat.set_shader_parameter("player_world_pos", player_pos)

	# 2. Animação suave das portas interativas
	for d_entry in interactive_doors:
		var pivot: Node3D = d_entry["pivot"]
		var target_deg: float = d_entry["open_deg"] if d_entry["is_open"] else d_entry["closed_deg"]
		if is_instance_valid(pivot):
			pivot.rotation_degrees.y = lerpf(pivot.rotation_degrees.y, target_deg, 1.0 - exp(-10.0 * delta))

	# 3. Cutaway suave das construções (só abre quando o jogador entra na casa/cabana!)
	for entry in cutaway_structures:
		var bounds: AABB = entry["bounds"]
		var group: Node3D = entry["node"]
		var cur_alpha: float = entry["alpha"]
		if not is_instance_valid(group):
			continue

		var hide_now := bounds.has_point(player_pos)
		var target := 0.0 if hide_now else 1.0
		if absf(cur_alpha - target) < 0.005:
			continue
		cur_alpha = lerpf(cur_alpha, target, 1.0 - exp(-10.0 * delta))
		if absf(cur_alpha - target) < 0.01:
			cur_alpha = target
		entry["alpha"] = cur_alpha

		group.visible = cur_alpha > 0.04
		var stubs_node: Node3D = entry.get("stubs", null)
		if is_instance_valid(stubs_node):
			stubs_node.visible = cur_alpha < 0.72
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


func toggle_house_light_switch() -> bool:
	house_switch_on = not house_switch_on
	_refresh_power_lights()
	return house_switch_on


func toggle_generator() -> bool:
	generator_running = not generator_running
	_refresh_power_lights()
	return generator_running


func set_rain_enabled(enabled: bool) -> void:
	apply_atmosphere_lighting(enabled, enabled, true)


func apply_atmosphere_lighting(rain_on: bool, dark_mode: bool, grid_on: bool) -> void:
	_rain_active = rain_on
	is_night_dark = dark_mode
	grid_power_on = grid_on
	if is_instance_valid(rain_particles):
		rain_particles.emitting = rain_on
		rain_particles.visible = rain_on
	if is_instance_valid(_terrain_mat):
		_terrain_mat.set_shader_parameter("wetness", 0.85 if rain_on else 0.0)
	_refresh_power_lights()


func _refresh_power_lights() -> void:
	var house_powered := (grid_power_on or generator_running) and house_switch_on
	# Luz quente âmbar dentro da casa — desativa visible=false quando 0 (vital p/ FPS mobile GLES3!)
	for hl in house_lights:
		if is_instance_valid(hl):
			var e := (1.35 if is_night_dark else 0.55) if house_powered else 0.0
			hl.light_energy = e
			hl.visible = e > 0.01
	# Janelas externas brilham com luz âmbar quente ao entardecer/noite e apagam no Apagão!
	var win_glow := house_powered and is_night_dark
	for wm in house_window_mats:
		if is_instance_valid(wm):
			wm.emission_enabled = win_glow
			wm.emission = Color(1.0, 0.78, 0.44)
			wm.emission_energy_multiplier = 1.65 if win_glow else 0.0
	# TV CRT brilha apenas quando há energia elétrica (rede ou gerador)
	if is_instance_valid(tv_screen_mat):
		var tv_on := grid_power_on or generator_running
		tv_screen_mat.emission_enabled = tv_on
		tv_screen_mat.albedo_color = Color(0.55, 0.78, 0.92) if tv_on else Color(0.08, 0.10, 0.11)
	# Luzes comerciais, neon e postes de rua (desligadas de dia e no Apagão para economizar GPU mobile!)
	for l in interior_lights:
		if is_instance_valid(l):
			var e_int := (2.4 if is_night_dark else 0.0) if grid_power_on else 0.0
			l.light_energy = e_int
			l.visible = e_int > 0.01
	if is_instance_valid(neon_mat):
		neon_mat.emission_enabled = grid_power_on
		neon_mat.albedo_color = Color(1.0, 0.32, 0.62) if grid_power_on else Color(0.26, 0.14, 0.18)
	var street_on := is_night_dark and grid_power_on
	if is_instance_valid(street_lamp_mat):
		street_lamp_mat.emission_enabled = street_on
		street_lamp_mat.albedo_color = Color(0.75, 0.85, 1.0) if street_on else Color(0.14, 0.15, 0.16)
	for sl in street_lights:
		if is_instance_valid(sl):
			sl.light_energy = (2.8 if street_on else 0.0)
			sl.visible = street_on


func _build_world() -> void:
	var existing := get_node_or_null("WorldRoot")
	if existing:
		existing.free()

	cutaway_structures.clear()
	interior_lights.clear()
	house_lights.clear()
	house_window_mats.clear()
	street_lights.clear()
	interactive_doors.clear()
	campfire_light = null
	tv_screen_mat = null
	neon_mat = null
	street_lamp_mat = null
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
	_build_ndfhdb_estate(Vector3(-16.0, 0.0, 22.0), mats)
	_build_garden_beds(mats)
	_build_workshop_cabin(Vector3(-24.0, 0.0, 2.5), mats)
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
	# Casa Suburbana (-10.5, -4.6) — Interior 1:1 jqahrr.jpg
	_building_footprints.append(Rect2(-15.2, -8.5, 11.2, 7.8))
	# Casa 2 andares + garagem + rua concreta 1:1 ndfhdb.jpg (-16, 22)
	_building_footprints.append(Rect2(-27.0, 10.0, 16.0, 15.0))
	_excluded_grass_rects.append(Rect2(-30.0, 26.5, 34.0, 6.5))
	_excluded_grass_rects.append(Rect2(-9.5, 10.0, 8.5, 24.0))
	# Cabana Oficina (-24.0, 2.5), tamanho 6.8 x 5.6 (fora do campo visual de ndfhdb.jpg!)
	_building_footprints.append(Rect2(-27.8, -0.8, 7.8, 6.6))
	# Curral Fazenda (12.5, 4.0), tamanho 16.5 x 15.5
	_excluded_grass_rects.append(Rect2(4.2, -3.8, 16.6, 15.6))
	# Estrada Asfalto Norte (Z = -18) + Calçadas
	_excluded_grass_rects.append(Rect2(-48.0, -23.2, 96.0, 10.4))
	# Estrada Asfalto Leste (X = 27) + Cruzamento 4 vias 89zxyi.png!
	_excluded_grass_rects.append(Rect2(21.5, -48.0, 11.5, 96.0))
	# Caminho de cascalho central em X = 3.1
	_excluded_grass_rects.append(Rect2(2.0, -14.0, 2.4, 32.0))
	# 3 Canteiros de horta
	_excluded_grass_rects.append(Rect2(-3.8, -11.5, 4.8, 9.5))
	# Entrada/garagem bege limpa da casa suburbana até a rua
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
	plane.subdivide_width = 16
	plane.subdivide_depth = 16

	var terrain_mesh := MeshInstance3D.new()
	terrain_mesh.name = "DisplacedTerrain"
	terrain_mesh.mesh = plane
	terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var shader: Shader = load("res://shaders/zomboid_terrain.gdshader")
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = shader
	_terrain_mat.set_shader_parameter("splat_map", _generate_splat_map())
	_terrain_mat.set_shader_parameter("world_size", WORLD_SIZE)
	_terrain_mat.set_shader_parameter("uv_tiling", 24.0)
	_terrain_mat.set_shader_parameter("wetness", 0.0)

	for slot in [
		["grass", "grass"],
		["dirt", "farm_dirt"],
		["gravel", "gravel"],
		["asphalt", "asphalt"],
		["soil", "tilled_soil"],
	]:
		_terrain_mat.set_shader_parameter(slot[0] + "_albedo", PBRMaterials.load_tex(slot[1] + "_albedo.png"))

	terrain_mesh.material_override = _terrain_mat
	_world_root.add_child(terrain_mesh)


func _generate_splat_map() -> ImageTexture:
	# R = Terra Fazenda | G = Cascalho/Entrada Bege | B = Asfalto | A = Terra Arável (Horta)
	var res := 192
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

			# Estradas de asfalto 4 vias largas (Norte Z = -18, Leste X = 27 — EXATO 89zxyi.png!) + Estacionamento
			if absf(wz + 18.0) < 4.1 or absf(wx - 27.0) < 4.1:
				b_asphalt = 1.0
			elif wx > -15.5 and wx < 15.0 and wz > -28.0 and wz < -21.2:
				b_asphalt = 1.0

			# Caminho de cascalho central em X = 3.1
			if absf(wx - 3.1) < (0.92 + jitter * 0.10) and wz > -14.0 and wz < 17.5:
				g_gravel = maxf(g_gravel, 0.96)
			# Entrada/Garagem da casa inicial
			if wx > -11.6 and wx < -5.8 and wz > -14.0 and wz < -7.8:
				g_gravel = maxf(g_gravel, 0.98)

			# === ZONA 1:1 ndfhdb.jpg (center = -16, 22): Estrada em L concreto-claro + Entrada de terra marrom ===
			# Estrada reta indo de baixo-esquerda (+Z) para cima-direita (-Z) em X = -7.1 (largura 4.2m)
			if wx > -9.2 and wx < -5.0 and wz > 7.5 and wz < 32.5:
				g_gravel = maxf(g_gravel, 1.0)
			# Curva em L da estrada indo para cima-esquerda (-X) em Z = 30.2 (largura 4.2m)
			if wz > 28.0 and wz < 32.4 and wx > -34.0 and wx < -5.0:
				g_gravel = maxf(g_gravel, 1.0)
			# Entrada de terra marrom quente da garagem verde até a rua com língua arredondada de grama (EXATO ndfhdb.jpg!)
			if wx > -15.5 and wx < -9.0 and wz > 9.6 and wz < 18.8:
				var tongue_d := Vector2((wx + 13.6) / 1.7, (wz - 15.4) / 2.2).length()
				if tongue_d > 1.0:
					r_dirt = 1.0
					g_gravel = 0.0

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

	# Fundação de concreto + varanda frontal de lajotas de pedra (blljb9.jpg & ndfhdb.jpg!)
	_add_box_visual("Foundation", house, Vector3(0.0, 0.06, 0.0), Vector3(w + 0.24, 0.12, d + 0.24), mats["concrete"])
	_add_box_visual("FrontPorch", house, Vector3(w * 0.5 + 0.9, 0.055, 0.8), Vector3(1.8, 0.11, 2.8), mats["paver_stone"])
	# Piso interno 1:1 jqahrr.jpg: madeira mel na sala/jantar + cerâmica branca à DIREITA (+X, -Z/0)!
	_add_box_visual("InteriorFloorWood", house, Vector3(0.0, 0.125, 0.0), Vector3(w - 0.12, 0.02, d - 0.12), mats["wood_floor"])
	_add_box_visual("InteriorFloorKitchenTile", house, Vector3(2.05, 0.132, -0.50), Vector3(3.55, 0.02, 3.10), mats["kitchen_tile"])

	# Paredes traseiras DUPLA FACE: clapboard por fora + reboco sienna-queimado com rodapé por dentro (EXATO jqahrr.jpg!)
	_add_static_box("BackWallZ", house, Vector3(0.0, h * 0.5 + 0.1, -d * 0.5 + t * 0.5), Vector3(w, h, t), mats["siding_white"], true)
	_add_static_box("BackWallX", house, Vector3(-w * 0.5 + t * 0.5, h * 0.5 + 0.1, 0.0), Vector3(t, h, d), mats["siding_white"], true)
	_add_box_visual("InnerPlasterZ", house, Vector3(0.05, h * 0.5 + 0.1, -d * 0.5 + t + 0.015), Vector3(w - t * 1.4, h - 0.02, 0.03), mats["plaster_warm"])
	_add_box_visual("InnerPlasterX", house, Vector3(-w * 0.5 + t + 0.015, h * 0.5 + 0.1, 0.05), Vector3(0.03, h - 0.02, d - t * 1.4), mats["plaster_warm"])

	# Recorte arquitetônico preto das paredes frontais + canto inferior-direito de tijolo escuro com 2 janelinhas (EXATO jqahrr.jpg!)
	var cutaway_stubs := Node3D.new()
	cutaway_stubs.name = "HouseCutawayStubs"
	cutaway_stubs.visible = false
	house.add_child(cutaway_stubs)
	var cut_cap_mat := StandardMaterial3D.new()
	cut_cap_mat.albedo_color = Color(0.012, 0.012, 0.016)
	cut_cap_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark_brick := PBRMaterials.make_pbr("brick_red", Vector3(2.8, 1.4, 2.8), 0.85, 0.018, Color(0.30, 0.25, 0.22), false, false)
	var stub_h := 0.10
	_add_box_visual("StubWallZ", cutaway_stubs, Vector3(0.0, 0.12 + stub_h * 0.5, d * 0.5 - t * 0.5), Vector3(w, stub_h, t), cut_cap_mat)
	# Parede inferior-direita de tijolo escuro (apenas ao SUL da porta, z >= 1.60 — deixando o vão da porta z=[0.0..1.60] 100% aberto!)
	var corner_h := 1.72
	_add_box_visual("StubWallXN", cutaway_stubs, Vector3(w * 0.5 - t * 0.5, 0.12 + stub_h * 0.5, -1.65), Vector3(t, stub_h, 3.30), cut_cap_mat)
	_add_box_visual("CutBrickCornerX", cutaway_stubs, Vector3(w * 0.5 - t * 0.5, 0.12 + corner_h * 0.5, 2.45), Vector3(t, corner_h, 1.70), dark_brick)
	_add_box_visual("CutBrickCapX", cutaway_stubs, Vector3(w * 0.5 - t * 0.5, 0.12 + corner_h + 0.015, 2.45), Vector3(t + 0.02, 0.03, 1.72), cut_cap_mat)
	_add_box_visual("CutWinFrame", cutaway_stubs, Vector3(w * 0.5 + 0.01, 1.04, 2.45), Vector3(0.05, 0.94, 0.72), mats["dark_metal"])
	_add_box_visual("CutWinGlass", cutaway_stubs, Vector3(w * 0.5 + 0.03, 1.04, 2.45), Vector3(0.03, 0.80, 0.58), mats["window_glass"])
	# Soleira e capacho sempre visíveis na saída para deixar a porta 100% óbvia mesmo em cutaway
	_add_box_visual("DoorThreshold", house, Vector3(w * 0.5 - t * 0.5, 0.138, 0.80), Vector3(t + 0.06, 0.025, 1.56), mats["wood_table"])
	_add_box_visual("WelcomeMat", house, Vector3(w * 0.5 + 0.52, 0.122, 0.80), Vector3(0.66, 0.02, 1.12), mats["rug"])
	# Tampas pretas de seção arquitetônica no topo das paredes traseiras
	_add_box_visual("TopCapZ", cutaway_stubs, Vector3(0.0, h + 0.115, -d * 0.5 + t * 0.5), Vector3(w + 0.02, 0.03, t + 0.02), cut_cap_mat)
	_add_box_visual("TopCapX", cutaway_stubs, Vector3(-w * 0.5 + t * 0.5, h + 0.115, 0.0), Vector3(t + 0.02, 0.03, d + 0.02), cut_cap_mat)

	# Porta de madeira com 4 vidrinhos atrás do topo da escada na parede -X (EXATO jqahrr.jpg!)
	_add_box_visual("BackDoorFrame", house, Vector3(-w * 0.5 + t + 0.04, 1.24, 0.55), Vector3(0.06, 2.26, 1.08), mats["wood_table"])
	_add_box_visual("BackDoorLeaf", house, Vector3(-w * 0.5 + t + 0.06, 1.22, 0.55), Vector3(0.05, 2.16, 0.94), PBRMaterials.make_pbr("wood_wall", Vector3(1.0, 1.0, 1.0), 0.5, 0.0, Color(0.62, 0.44, 0.30)))
	_add_box_visual("BackDoorGlass", house, Vector3(-w * 0.5 + t + 0.088, 1.72, 0.55), Vector3(0.02, 0.68, 0.58), PBRMaterials.make_solid(Color(0.24, 0.27, 0.29), 0.30, 0.10))
	_add_box_visual("BackDoorBarV", house, Vector3(-w * 0.5 + t + 0.10, 1.72, 0.55), Vector3(0.015, 0.68, 0.03), mats["wood_table"])
	_add_box_visual("BackDoorBarH", house, Vector3(-w * 0.5 + t + 0.10, 1.72, 0.55), Vector3(0.015, 0.03, 0.58), mats["wood_table"])
	_add_box_visual("BackDoorKnob", house, Vector3(-w * 0.5 + t + 0.10, 1.10, 0.88), Vector3(0.05, 0.05, 0.05), mats["metal_door"])

	# Janela interna da cozinha (+X, -Z) mantendo a parede atrás do jantar 100% reboco sienna contínuo (EXATO jqahrr.jpg!)
	var curtain_mat := PBRMaterials.make_solid(Color(0.74, 0.66, 0.54), 0.92)
	_add_window(house, Vector3(2.85, 1.75, -d * 0.5 + t + 0.035), 0.0, mats)
	_add_box_visual("CurtainKL", house, Vector3(2.23, 1.72, -d * 0.5 + t + 0.09), Vector3(0.24, 1.42, 0.06), curtain_mat)
	_add_box_visual("CurtainKR", house, Vector3(3.47, 1.72, -d * 0.5 + t + 0.09), Vector3(0.24, 1.42, 0.06), curtain_mat)
	_add_box_visual("CurtainKRod", house, Vector3(2.85, 2.45, -d * 0.5 + t + 0.10), Vector3(1.56, 0.04, 0.04), mats["dark_metal"])

	# Interruptor de luz interativo na parede interna ao lado da entrada!
	light_switch_pos = center + Vector3(w * 0.5 - 0.65, 0.0, -0.35)
	_add_box_visual("LightSwitchPlate", house, Vector3(3.35, 1.38, -d * 0.5 + t + 0.045), Vector3(0.10, 0.16, 0.03), mats["picket_white"])

	# Grupo Cutaway (paredes frontais + porta frontal + telhado — tudo some junto sem deixar porta flutuando!)
	var cutaway := Node3D.new()
	cutaway.name = "HouseCutaway"
	house.add_child(cutaway)
	var fade_meshes: Array[MeshInstance3D] = []

	var siding_fade := PBRMaterials.make_pbr("siding_white", Vector3(2.2, 1.0, 2.2), 0.72, 0.018, Color(0.96, 0.96, 0.94), false, false)
	var roof_fade := PBRMaterials.make_pbr("roof_shingles", Vector3(3.6, 2.6, 3.6), 0.90, 0.024, Color.WHITE, false, false)
	var trim_fade := PBRMaterials.make_pbr("siding_white", Vector3(1.6, 1.0, 1.6), 0.55, 0.014, Color(0.96, 0.96, 0.94), false, false)
	var fascia_mat := PBRMaterials.make_solid(Color(0.88, 0.87, 0.84), 0.75, 0.0, false)

	for cx in [-w * 0.5 + 0.02, w * 0.5 - 0.02]:
		for cz in [-d * 0.5 + 0.02, d * 0.5 - 0.02]:
			var trim_parent: Node3D = house if (cx < 0.0 and cz < 0.0) else cutaway
			var corner_m := _add_box_visual("CornerTrim", trim_parent, Vector3(cx, h * 0.5 + 0.1, cz), Vector3(0.14, h + 0.04, 0.14), fascia_mat)
			if trim_parent == cutaway:
				fade_meshes.append(corner_m)

	fade_meshes.append(_add_box_visual("FrontWallZ", cutaway, Vector3(0.0, h * 0.5 + 0.1, d * 0.5 - t * 0.5), Vector3(w, h, t), siding_fade))
	_add_window_to_list(cutaway, Vector3(-2.1, 1.75, d * 0.5 + 0.05), 0.0, mats, fade_meshes)
	_add_window_to_list(cutaway, Vector3(2.1, 1.75, d * 0.5 + 0.05), 0.0, mats, fade_meshes)

	fade_meshes.append(_add_box_visual("FrontWallXNorth", cutaway, Vector3(w * 0.5 - t * 0.5, h * 0.5 + 0.1, -1.65), Vector3(t, h, 3.30), siding_fade))
	fade_meshes.append(_add_box_visual("FrontWallXSouth", cutaway, Vector3(w * 0.5 - t * 0.5, h * 0.5 + 0.1, 2.45), Vector3(t, h, 1.70), siding_fade))
	fade_meshes.append(_add_box_visual("DoorHeader", cutaway, Vector3(w * 0.5 - t * 0.5, h - 0.25, 0.8), Vector3(t, 0.72, 1.6), siding_fade))
	fade_meshes.append(_add_box_visual("DoorFrameN", cutaway, Vector3(w * 0.5 + 0.01, 1.25, 0.0), Vector3(0.10, 2.38, 0.10), fascia_mat))
	fade_meshes.append(_add_box_visual("DoorFrameS", cutaway, Vector3(w * 0.5 + 0.01, 1.25, 1.60), Vector3(0.10, 2.38, 0.10), fascia_mat))
	fade_meshes.append(_add_box_visual("DoorFrameTop", cutaway, Vector3(w * 0.5 + 0.01, 2.42, 0.80), Vector3(0.10, 0.10, 1.70), fascia_mat))
	_add_window_to_list(cutaway, Vector3(w * 0.5 + 0.05, 1.75, -1.65), 90.0, mats, fade_meshes)

	# Porta frontal interativa montada DENTRO do cutaway (colisor independente em house!) — ZERO porta flutuando!
	var door_pivot := Node3D.new()
	door_pivot.name = "HouseFrontDoorPivot"
	door_pivot.position = Vector3(w * 0.5 - 0.04, 0.10, 0.06)
	cutaway.add_child(door_pivot)
	var door_col_body := StaticBody3D.new()
	door_col_body.position = Vector3(w * 0.5 - 0.04, 0.10, 0.80)
	house.add_child(door_col_body)
	var door_col := CollisionShape3D.new()
	var dshape := BoxShape3D.new()
	dshape.size = Vector3(0.12, 2.30, 1.48)
	door_col.shape = dshape
	door_col.position = Vector3(0.0, 1.15, 0.0)
	door_col.disabled = true
	door_col_body.add_child(door_col)
	var door_wood_fade := PBRMaterials.make_pbr("wood_wall", Vector3(1.2, 1.2, 1.2), 0.56, 0.0, Color(0.84, 0.76, 0.66), false, false)
	var door_panel := _add_box_visual("FrontDoorPanel", door_pivot, Vector3(0.0, 1.15, 0.74), Vector3(0.09, 2.30, 1.44), door_wood_fade)
	fade_meshes.append(door_panel)
	fade_meshes.append(_add_box_visual("DoorWindow", door_panel, Vector3(0.05, 0.56, 0.0), Vector3(0.02, 0.66, 0.70), PBRMaterials.make_solid(Color(0.09, 0.12, 0.15), 0.20, 0.14, false)))
	fade_meshes.append(_add_box_visual("DoorKnob", door_panel, Vector3(0.065, -0.06, 0.54), Vector3(0.06, 0.06, 0.06), PBRMaterials.make_solid(Color(0.70, 0.71, 0.70), 0.68, 0.20, false)))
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

	# Luminária de parede estilo ferro forjado ao lado da porta
	_add_box_visual("PorchBracket", cutaway, Vector3(w * 0.5 + 0.08, 1.98, 1.92), Vector3(0.16, 0.06, 0.06), mats["dark_metal"])
	_add_box_visual("PorchLanternCap", cutaway, Vector3(w * 0.5 + 0.16, 2.18, 1.92), Vector3(0.20, 0.07, 0.20), mats["dark_metal"])
	_add_box_visual("PorchLantern", cutaway, Vector3(w * 0.5 + 0.16, 2.02, 1.92), Vector3(0.15, 0.22, 0.15), mats["lamp_shade"])
	var porch_light := OmniLight3D.new()
	porch_light.position = Vector3(w * 0.5 + 0.45, 2.10, 1.92)
	porch_light.light_color = Color(1.0, 0.80, 0.48)
	porch_light.light_energy = 0.85
	porch_light.omni_range = 6.5
	house.add_child(porch_light)
	house_lights.append(porch_light)

	_add_collider_only("ColHouseZ", house, Vector3(0.0, h * 0.5, d * 0.5 - t * 0.5), Vector3(w, h, t))
	_add_collider_only("ColHouseXN", house, Vector3(w * 0.5 - t * 0.5, h * 0.5, -1.65), Vector3(t, h, 3.30))
	_add_collider_only("ColHouseXS", house, Vector3(w * 0.5 - t * 0.5, h * 0.5, 2.45), Vector3(t, h, 1.70))

	# Telhado inclinado com testeiras brancas
	var slope_w := w + 0.9
	var slope_len := d * 0.56 + 0.55
	var slope_left := _add_box_visual("RoofSlopeN", cutaway, Vector3(0.0, h + 1.02, -d * 0.25), Vector3(slope_w, 0.14, slope_len), roof_fade)
	slope_left.rotation_degrees.x = -29.0
	fade_meshes.append(slope_left)
	var slope_right := _add_box_visual("RoofSlopeS", cutaway, Vector3(0.0, h + 1.02, d * 0.25), Vector3(slope_w, 0.14, slope_len), roof_fade)
	slope_right.rotation_degrees.x = 29.0
	fade_meshes.append(slope_right)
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

	# === MOBÍLIA 1:1 EXATA DE jqahrr.jpg (ESCALA, COR E POSIÇÃO MILIMÉTRICAS!) ===
	var dark_oak_mat := PBRMaterials.make_pbr("wood_wall", Vector3(1.2, 1.2, 1.2), 0.55, 0.0, Color(0.56, 0.39, 0.24))
	var stair_wood_mat: Material = mats["stair_oak_side"]
	var stair_rail_mat := PBRMaterials.make_solid(Color(0.30, 0.16, 0.09), 0.52)

	# 1. Mesa de jantar de madeira escura + 4 cadeiras centralizada contra a parede traseira -Z (EXATO jqahrr.jpg!)
	var dt := Vector3(-0.70, 0.13, -1.78)
	_add_contact_shadow(house, dt + Vector3(0.0, 0.012, 0.0), Vector2(2.4, 1.6))
	_add_static_box("DiningTop", house, dt + Vector3(0.0, 0.76, 0.0), Vector3(1.88, 0.08, 0.96), dark_oak_mat, true)
	for dlx in [-0.80, 0.80]:
		for dlz in [-0.38, 0.38]:
			_add_box_visual("DiningLeg", house, dt + Vector3(dlx, 0.38, dlz), Vector3(0.075, 0.76, 0.075), dark_oak_mat)
	for ch_d in [
		[Vector3(-0.48, 0.0, -0.64), 180.0],
		[Vector3(0.48, 0.0, -0.64), 180.0],
		[Vector3(-0.48, 0.0, 0.64), 0.0],
		[Vector3(0.48, 0.0, 0.64), 0.0],
	]:
		var dc := Node3D.new()
		dc.position = dt + ch_d[0]
		dc.rotation_degrees.y = ch_d[1]
		house.add_child(dc)
		_add_box_visual("DChairSeat", dc, Vector3(0.0, 0.44, 0.0), Vector3(0.44, 0.05, 0.44), dark_oak_mat)
		_add_box_visual("DChairBack", dc, Vector3(0.0, 0.78, 0.19), Vector3(0.44, 0.62, 0.05), dark_oak_mat)
		for dcx in [-0.18, 0.18]:
			for dcz in [-0.18, 0.18]:
				_add_box_visual("DChairLeg", dc, Vector3(dcx, 0.22, dcz), Vector3(0.045, 0.44, 0.045), dark_oak_mat)

	# 2. Escada de carvalho mel LISA (stringer lateral contínuo sem listras!) + 11 degraus limpos + corrimão mogno (EXATO jqahrr.jpg!)
	var st_start_x := 1.05
	var st_z := 2.22
	var num_steps := 11
	var step_dx := 0.28
	var step_dy := 0.205
	var stair_w := 1.06
	var stair_total_len := float(num_steps) * step_dx
	var stair_total_h := float(num_steps) * step_dy
	_add_contact_shadow(house, Vector3(st_start_x - 1.55, 0.145, st_z), Vector2(3.6, 1.35))
	# Corpo lateral contínuo liso em prisma inclinado (ZERO degraus listrados na lateral!)
	var wedge_mesh := _create_stair_wedge_mesh(stair_total_len, stair_total_h, stair_w - 0.02)
	var wedge_inst := MeshInstance3D.new()
	wedge_inst.name = "StairSolidBody"
	wedge_inst.mesh = wedge_mesh
	wedge_inst.position = Vector3(st_start_x + step_dx * 0.5, 0.14, st_z)
	wedge_inst.material_override = stair_wood_mat
	house.add_child(wedge_inst)
	# Degraus limpos no topo (apenas o plano do degrau + espelho interno discreto)
	for si in range(num_steps):
		var sx_pos := st_start_x - float(si) * step_dx
		var step_h := float(si + 1) * step_dy
		_add_box_visual("StairStepFill", house, Vector3(sx_pos, 0.14 + step_h - step_dy * 0.5, st_z), Vector3(step_dx + 0.01, step_dy, stair_w - 0.04), stair_wood_mat)
		_add_box_visual("StairTreadTop", house, Vector3(sx_pos + 0.02, 0.14 + step_h, st_z), Vector3(step_dx + 0.04, 0.032, stair_w + 0.04), stair_wood_mat)
	# Colisor único suave da escada
	_add_collider_only("StairCol", house, Vector3(st_start_x - 1.4, 1.15, st_z), Vector3(3.1, 2.2, stair_w))
	# Corrimão marrom-mogno no lado interno (-Z) voltado para a sala + balaústres verticais
	var rail_len := sqrt(pow(float(num_steps - 1) * step_dx, 2.0) + pow(float(num_steps - 1) * step_dy, 2.0)) + 0.28
	var rail_ang := -rad_to_deg(atan2(step_dy, step_dx))
	var rail := _add_box_visual("StairHandrail", house, Vector3(st_start_x - 1.40, 0.14 + 1.12 + 0.72, st_z - stair_w * 0.5 + 0.04), Vector3(rail_len, 0.085, 0.085), stair_rail_mat)
	rail.rotation_degrees.z = rail_ang
	for pi in [0, 3, 6, 10]:
		var px_pos := st_start_x - float(pi) * step_dx
		var py_base := 0.14 + float(pi + 1) * step_dy
		_add_box_visual("StairPost", house, Vector3(px_pos, py_base + 0.36, st_z - stair_w * 0.5 + 0.04), Vector3(0.065, 0.76, 0.065), stair_rail_mat)

	# 3. Sofá de couro marrom-espresso escuro encostado na parede sul + poltrona norte-leste (corredor da porta 100% livre!)
	var leather_dark := PBRMaterials.make_pbr("fabric_canvas", Vector3(1.2, 1.2, 1.2), 0.48, 0.0, Color(0.28, 0.11, 0.07))
	var leather_hi := PBRMaterials.make_pbr("fabric_canvas", Vector3(1.2, 1.2, 1.2), 0.44, 0.0, Color(0.36, 0.15, 0.09))
	# Sofá 2 lugares ao longo da parede sul (+Z), voltado para -Z (sala), deixando z=[0.0..1.60] 100% livre até a porta!
	var sf := Vector3(2.38, 0.14, 2.52)
	_add_contact_shadow(house, sf + Vector3(0.0, 0.008, 0.0), Vector2(2.25, 1.25))
	_add_static_box("SofaBase", house, sf + Vector3(0.0, 0.16, 0.0), Vector3(1.92, 0.28, 0.86), leather_dark, true)
	for sx in [-0.42, 0.42]:
		_add_box_visual("SofaCushion", house, sf + Vector3(sx, 0.36, -0.08), Vector3(0.80, 0.18, 0.68), leather_hi)
		_add_box_visual("SofaBack", house, sf + Vector3(sx, 0.64, 0.30), Vector3(0.82, 0.50, 0.24), leather_dark)
	_add_box_visual("SofaArmW", house, sf + Vector3(-0.88, 0.46, 0.0), Vector3(0.20, 0.48, 0.86), leather_hi)
	_add_box_visual("SofaArmE", house, sf + Vector3(0.88, 0.46, 0.0), Vector3(0.20, 0.48, 0.86), leather_hi)
	# Poltrona marrom-espresso ao norte da porta (fora da passagem!)
	var ac := Vector3(3.18, 0.14, -1.05)
	_add_contact_shadow(house, ac + Vector3(0.0, 0.008, 0.0), Vector2(1.1, 1.1))
	_add_static_box("ArmchairBase", house, ac + Vector3(0.0, 0.16, 0.0), Vector3(0.86, 0.28, 0.88), leather_dark, true)
	_add_box_visual("ArmchairCushion", house, ac + Vector3(-0.08, 0.36, 0.0), Vector3(0.66, 0.18, 0.64), leather_hi)
	_add_box_visual("ArmchairBack", house, ac + Vector3(0.28, 0.64, 0.0), Vector3(0.24, 0.50, 0.84), leather_dark)
	_add_box_visual("ArmchairArmN", house, ac + Vector3(0.0, 0.46, -0.38), Vector3(0.84, 0.46, 0.16), leather_hi)
	_add_box_visual("ArmchairArmS", house, ac + Vector3(0.0, 0.46, 0.38), Vector3(0.84, 0.46, 0.16), leather_hi)

	# 4. Cozinha no lado DIREITO sobre cerâmica branca (+X, -Z): balcão de madeira + fogão 4 bocas + geladeira (EXATO jqahrr.jpg!)
	var cab_wood := PBRMaterials.make_pbr("wood_wall", Vector3(1.2, 1.0, 1.2), 0.55, 0.0, Color(0.58, 0.40, 0.24))
	_add_static_box("KitchenCounter", house, Vector3(1.55, 0.52, -2.52), Vector3(1.38, 0.88, 0.84), cab_wood, true)
	_add_box_visual("CounterTop", house, Vector3(1.55, 0.99, -2.52), Vector3(1.44, 0.06, 0.90), mats["concrete"])
	_add_box_visual("KitchenSink", house, Vector3(1.55, 1.03, -2.52), Vector3(0.62, 0.03, 0.48), mats["metal_door"])
	_add_box_visual("SinkBasin", house, Vector3(1.55, 1.045, -2.52), Vector3(0.48, 0.02, 0.38), mats["dark_metal"])
	# Fogão 4 bocas ao lado do balcão na parede -Z (EXATO jqahrr.jpg!)
	_add_static_box("StoveBody", house, Vector3(2.74, 0.54, -2.52), Vector3(0.88, 0.92, 0.86), mats["picket_white"], true)
	_add_box_visual("OvenWindow", house, Vector3(2.74, 0.48, -2.08), Vector3(0.60, 0.44, 0.03), mats["dark_metal"])
	for bx in [2.56, 2.92]:
		for bz in [-2.70, -2.34]:
			var burner := CylinderMesh.new()
			burner.top_radius = 0.12
			burner.bottom_radius = 0.12
			burner.height = 0.03
			var bi_m := MeshInstance3D.new()
			bi_m.mesh = burner
			bi_m.position = Vector3(bx, 1.02, bz)
			bi_m.material_override = mats["dark_metal"]
			house.add_child(bi_m)
	# Geladeira no canto direito-norte
	_add_static_box("FridgeBody", house, Vector3(3.58, 1.02, -2.52), Vector3(0.76, 1.82, 0.80), mats["picket_white"], true)
	_add_box_visual("FridgeSeam", house, Vector3(3.58, 1.26, -2.11), Vector3(0.74, 0.03, 0.02), mats["dark_metal"])
	_add_box_visual("FridgeHandle1", house, Vector3(3.30, 1.48, -2.09), Vector3(0.04, 0.28, 0.04), mats["metal_door"])
	_add_box_visual("FridgeHandle2", house, Vector3(3.30, 0.96, -2.09), Vector3(0.04, 0.42, 0.04), mats["metal_door"])

	# 5. TV CRT discreta atrás da escada (-X, +Z) deixando a parede de jantar 100% reboco sienna limpo (EXATO jqahrr.jpg!)
	_add_static_box("TVStand", house, Vector3(-3.55, 0.36, 2.35), Vector3(0.54, 0.50, 0.96), dark_oak_mat, true)
	_add_box_visual("TVBox", house, Vector3(-3.55, 0.84, 2.35), Vector3(0.44, 0.48, 0.68), mats["dark_metal"])
	tv_screen_mat = PBRMaterials.make_solid(Color(0.55, 0.78, 0.92), 0.2)
	tv_screen_mat.emission_enabled = true
	tv_screen_mat.emission = Color(0.45, 0.72, 0.90)
	tv_screen_mat.emission_energy_multiplier = 1.15
	_add_box_visual("TVScreen", house, Vector3(-3.32, 0.85, 2.35), Vector3(0.03, 0.34, 0.48), tv_screen_mat)
	var ant1 := _add_box_visual("TVAntL", house, Vector3(-3.55, 1.24, 2.25), Vector3(0.02, 0.36, 0.02), mats["metal_door"])
	ant1.rotation_degrees.x = -24.0
	var ant2 := _add_box_visual("TVAntR", house, Vector3(-3.55, 1.24, 2.45), Vector3(0.02, 0.36, 0.02), mats["metal_door"])
	ant2.rotation_degrees.x = 24.0

	loot_crates.append({
		"pos": center + Vector3(1.55, 0.0, -1.65),
		"label": "Armário da Cozinha",
		"item": "food",
		"qty": 2,
		"item_name": "Enlatado",
		"looted": false,
	})

	# Gerador Portátil Vermelho de Backup na lateral norte da casa (fora da borda inferior do Shot 1!)
	var gen_local := Vector3(-3.15, 0.0, -d * 0.5 - 0.62)
	generator_pos = center + gen_local
	_add_static_box("GeneratorTank", house, gen_local + Vector3(0.0, 0.48, 0.0), Vector3(0.76, 0.32, 0.54), mats["red_toolbox"], true)
	_add_box_visual("GeneratorEngine", house, gen_local + Vector3(0.0, 0.22, 0.0), Vector3(0.66, 0.30, 0.44), mats["dark_metal"])
	_add_box_visual("GeneratorFrameTop", house, gen_local + Vector3(0.0, 0.68, 0.0), Vector3(0.82, 0.05, 0.58), mats["dark_metal"])

	# Dois latões de lixo metálicos canelados com tampa arredondada e alça (tg7l36.jpg!)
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

	# Arbustos folhosos texturizados na fachada
	var bush_leaf_tex := PBRMaterials.load_tex("tree_leaves_green.png")
	var bush_flower_tex := PBRMaterials.load_tex("weed_flowers.png")
	for bush_spec in [
		[Vector3(-2.8, 0.06, d * 0.5 + 0.44), Color(0.68, 0.84, 0.56), false],
		[Vector3(-1.6, 0.06, d * 0.5 + 0.46), Color(0.76, 0.72, 0.92), true],
		[Vector3(1.4, 0.06, d * 0.5 + 0.44), Color(0.64, 0.82, 0.54), false],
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
		bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for k in range(3):
			var qm := QuadMesh.new()
			qm.size = Vector2(0.88, 0.76)
			var qi := MeshInstance3D.new()
			qi.mesh = qm
			qi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			qi.position = Vector3(cos(float(k) * 2.09) * 0.14, 0.36 + (k % 2) * 0.08, sin(float(k) * 2.09) * 0.14)
			qi.rotation_degrees = Vector3(-18.0 + (k % 3) * 12.0, float(k) * 60.0, 0.0)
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
				fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fi.position = Vector3(0.0, 0.44, 0.0)
				fi.rotation_degrees = Vector3(-12.0, 35.0 + float(fk) * 90.0, 0.0)
				fi.material_override = fmat
				bush_node.add_child(fi)

	# 2 lâmpadas difusas altas de teto (iluminação uniforme leve para mobile GLES3!)
	for lp in [
		Vector3(-1.55, 2.75, 0.10),
		Vector3(1.65, 2.75, -0.10),
	]:
		var lamp := OmniLight3D.new()
		lamp.position = lp
		lamp.light_color = Color(1.0, 0.87, 0.65)
		lamp.light_energy = 1.25
		lamp.omni_range = 10.5
		lamp.omni_attenuation = 0.95
		house.add_child(lamp)
		house_lights.append(lamp)

	_house_bounds = AABB(center + Vector3(-w * 0.5, -0.5, -d * 0.5), Vector3(w, h + 2.5, d))
	cutaway_structures.append({
		"bounds": _house_bounds,
		"node": cutaway,
		"stubs": cutaway_stubs,
		"meshes": fade_meshes,
		"alpha": 1.0,
	})


func _build_ndfhdb_estate(center: Vector3, mats: Dictionary) -> void:
	# RECRIAÇÃO 1:1 EXATA DE ndfhdb.jpg (18:00): Casa suburbana 2 andares taupe em L, telhado escuro,
	# janelas detalhadas PZ (window_pz.png), garagem c/ porta verde, caminho em cruz de pedras, gerador vermelho,
	# cortador de grama, fonte de pássaros, mudas douradas, cerca de cedro claro, bikes verde+amarela e cerca de arame!
	var est := Node3D.new()
	est.name = "NdfhdbEstate"
	est.position = center
	_world_root.add_child(est)

	var taupe: Material = mats["siding_taupe"]
	var roof_dark := PBRMaterials.make_pbr("roof_shingles", Vector3(3.2, 2.4, 3.2), 0.90, 0.022, Color(0.76, 0.70, 0.66), false, false)
	var fascia_off := PBRMaterials.make_solid(Color(0.78, 0.75, 0.70), 0.78)
	var win_sill := PBRMaterials.make_solid(Color(0.72, 0.70, 0.66), 0.72)
	var win_pz_mat: Material = mats["window_pz"]
	var brown_fence_mat: Material = mats["fence_cedar"]
	var tall_fence_mat := PBRMaterials.make_pbr("fence_cedar", Vector3(1.8, 1.4, 1.8), 0.85, 0.016, Color(0.66, 0.56, 0.44), false, false)
	var green_door_mat := PBRMaterials.make_pbr("metal_roof", Vector3(1.6, 2.4, 1.6), 0.70, 0.015, Color(0.42, 0.64, 0.44), false, false)

	# 1. Asa esquerda 1 andar (+Z = lado esquerdo na tela, x = -5.4..-2.4, z = +3.2..+5.8)
	_add_static_box("LeftWingBody", est, Vector3(-3.9, 1.45, 4.5), Vector3(3.0, 2.9, 2.6), taupe, true)
	var lw_roof := _add_box_visual("LeftWingRoof", est, Vector3(-3.8, 3.15, 4.5), Vector3(3.45, 0.16, 2.95), roof_dark)
	lw_roof.rotation_degrees.z = -18.0
	_add_box_visual("LeftWingFascia", est, Vector3(-2.22, 2.70, 4.5), Vector3(0.08, 0.20, 2.96), fascia_off)
	_add_box_visual("LeftWingTrimZ", est, Vector3(-3.9, 2.92, 5.82), Vector3(3.1, 0.16, 0.08), fascia_off)
	_add_box_visual("LeftWingCorner", est, Vector3(-2.40, 1.45, 5.80), Vector3(0.11, 2.92, 0.11), fascia_off)
	# Janelas detalhadas PZ da asa esquerda (+Z e +X)
	_add_pz_window(est, Vector3(-3.9, 1.55, 5.81), Vector2(0.86, 1.16), 0.0, win_pz_mat, win_sill)
	_add_pz_window(est, Vector3(-2.39, 1.55, 4.55), Vector2(0.86, 1.16), 90.0, win_pz_mat, win_sill)

	# 2. Corpo principal 2 andares (x = -6.0..-2.0, z = -1.8..+3.2, h = 5.5)
	_add_static_box("Main2StoryBody", est, Vector3(-4.0, 2.75, 0.7), Vector3(4.0, 5.5, 5.0), taupe, true)
	_add_box_visual("MainCornerSE", est, Vector3(-2.00, 2.75, 3.20), Vector3(0.11, 5.52, 0.11), fascia_off)
	# Telhado 2 águas escuro (cumeeira ao longo de Z!)
	var mr1 := _add_box_visual("MainRoofW", est, Vector3(-5.1, 6.42, 0.7), Vector3(2.85, 0.18, 5.6), roof_dark)
	mr1.rotation_degrees.z = 34.0
	var mr2 := _add_box_visual("MainRoofE", est, Vector3(-2.9, 6.42, 0.7), Vector3(2.85, 0.18, 5.6), roof_dark)
	mr2.rotation_degrees.z = -34.0
	_add_box_visual("MainRidge", est, Vector3(-4.0, 7.22, 0.7), Vector3(0.24, 0.18, 5.65), roof_dark)
	_add_box_visual("MainFasciaE", est, Vector3(-1.74, 5.62, 0.7), Vector3(0.08, 0.18, 5.62), fascia_off)
	var mgable := PrismMesh.new()
	mgable.size = Vector3(4.0, 1.72, 4.96)
	var mgi := MeshInstance3D.new()
	mgi.mesh = mgable
	mgi.position = Vector3(-4.0, 6.36, 0.7)
	mgi.material_override = taupe
	est.add_child(mgi)
	# Porta frontal marrom recuada + luz branca pequena de varanda (EXATO ndfhdb.jpg!)
	_add_box_visual("MainDoorFrame", est, Vector3(-1.98, 1.18, 1.4), Vector3(0.09, 2.28, 1.06), fascia_off)
	_add_box_visual("MainDoorPanel", est, Vector3(-1.96, 1.16, 1.4), Vector3(0.08, 2.16, 0.92), tall_fence_mat)
	_add_box_visual("MainDoorGlass", est, Vector3(-1.93, 1.70, 1.4), Vector3(0.03, 0.56, 0.48), PBRMaterials.make_solid(Color(0.52, 0.54, 0.50), 0.35))
	var porch_bulb_mat := PBRMaterials.make_solid(Color(0.95, 0.95, 0.92), 0.25)
	porch_bulb_mat.emission_enabled = true
	porch_bulb_mat.emission = Color(1.0, 0.96, 0.88)
	porch_bulb_mat.emission_energy_multiplier = 2.0
	_add_box_visual("PorchBulb", est, Vector3(-1.90, 2.18, 0.62), Vector3(0.18, 0.18, 0.18), porch_bulb_mat)
	# Janelas 2º andar detalhadas (window_pz.png) acima da porta e lateral esquerda!
	_add_pz_window(est, Vector3(-1.99, 4.15, 1.4), Vector2(0.88, 1.22), 90.0, win_pz_mat, win_sill)
	_add_pz_window(est, Vector3(-4.0, 4.15, 3.21), Vector2(0.88, 1.22), 0.0, win_pz_mat, win_sill)

	# 3. Asa direita 2 andares saliente em L (x = -4.2..+0.4, z = -4.4..-1.3, h = 5.5 — EXATO ndfhdb.jpg!)
	_add_static_box("RightWingBody", est, Vector3(-1.9, 2.75, -2.85), Vector3(4.6, 5.5, 3.1), taupe, true)
	_add_box_visual("RightCornerSE", est, Vector3(0.40, 2.75, -1.30), Vector3(0.11, 5.52, 0.11), fascia_off)
	_add_box_visual("RightCornerNE", est, Vector3(0.40, 2.75, -4.40), Vector3(0.11, 5.52, 0.11), fascia_off)
	var rr1 := _add_box_visual("RightRoofN", est, Vector3(-1.9, 6.22, -3.72), Vector3(5.2, 0.18, 2.35), roof_dark)
	rr1.rotation_degrees.x = -34.0
	var rr2 := _add_box_visual("RightRoofS", est, Vector3(-1.9, 6.22, -1.98), Vector3(5.2, 0.18, 2.35), roof_dark)
	rr2.rotation_degrees.x = 34.0
	_add_box_visual("RightRidge", est, Vector3(-1.9, 6.90, -2.85), Vector3(5.25, 0.18, 0.24), roof_dark)
	_add_box_visual("RightFasciaS", est, Vector3(-1.9, 5.58, -1.06), Vector3(5.22, 0.18, 0.08), fascia_off)
	var rgable := PrismMesh.new()
	rgable.size = Vector3(3.1, 1.42, 4.56)
	var rgi := MeshInstance3D.new()
	rgi.mesh = rgable
	rgi.position = Vector3(-1.9, 6.20, -2.85)
	rgi.rotation_degrees.y = 90.0
	rgi.material_override = taupe
	est.add_child(rgi)
	# 2 janelas empilhadas detalhadas (window_pz.png) na face +X da asa saliente (EXATO ndfhdb.jpg!)
	for rwy in [1.55, 4.10]:
		_add_pz_window(est, Vector3(0.41, rwy, -2.85), Vector2(0.88, 1.22), 90.0, win_pz_mat, win_sill)

	# 4. Cerca alta de tábuas escuras entre a casa e a garagem + Garagem separada c/ porta verde (EXATO ndfhdb.jpg!)
	_add_static_box("DarkBackFence", est, Vector3(-0.9, 1.28, -5.85), Vector3(0.16, 2.56, 3.1), tall_fence_mat, true)
	var gar_pos := Vector3(-1.8, 0.0, -9.4)
	_add_static_box("GarageBody", est, gar_pos + Vector3(0.0, 1.65, 0.0), Vector3(4.0, 3.3, 4.2), taupe, true)
	_add_box_visual("GarageRoof", est, gar_pos + Vector3(0.0, 3.45, 0.0), Vector3(4.5, 0.24, 4.6), roof_dark)
	_add_box_visual("GarageFasciaE", est, gar_pos + Vector3(2.22, 3.34, 0.0), Vector3(0.08, 0.16, 4.62), fascia_off)
	# Porta de garagem verde-salvia com moldura branca (EXATO ndfhdb.jpg!)
	_add_box_visual("GarageDoorTrim", est, gar_pos + Vector3(2.02, 1.25, 0.0), Vector3(0.08, 2.48, 2.86), fascia_off)
	_add_box_visual("GarageDoorGreen", est, gar_pos + Vector3(2.05, 1.22, 0.0), Vector3(0.07, 2.34, 2.66), green_door_mat)

	# 5. Caminho de pedras em CRUZ (+) com UV 100% proporcional nos 2 eixos (ZERO textura esticada — EXATO ndfhdb.jpg!)
	var cobble_mat_x := PBRMaterials.make_pbr("cobble_path", Vector3(8.8, 1.1, 1.0), 0.82, 0.015, Color(0.95, 0.93, 0.88), false, false)
	var cobble_mat_z := PBRMaterials.make_pbr("cobble_path", Vector3(1.1, 9.8, 1.0), 0.82, 0.015, Color(0.95, 0.93, 0.88), false, false)
	_add_box_visual("CobblePathMain", est, Vector3(2.45, 0.024, 1.4), Vector3(8.9, 0.025, 1.02), cobble_mat_x)
	_add_box_visual("CobblePathCross", est, Vector3(1.85, 0.026, -3.55), Vector3(1.02, 0.025, 9.8), cobble_mat_z)

	# 6. Cerca de privacidade marrom-cedro claro contornando o jardim frontal + cerca de troncos na asa esquerda (EXATO ndfhdb.jpg!)
	_add_static_box("LogFenceLeft", est, Vector3(-1.1, 1.02, 5.82), Vector3(2.7, 2.04, 0.14), tall_fence_mat, true)
	var fence_segs := [
		[center + Vector3(-9.0, 0.0, 6.2), center + Vector3(5.3, 0.0, 6.2)],
		[center + Vector3(5.3, 0.0, 6.2), center + Vector3(5.3, 0.0, 2.0)],
		[center + Vector3(5.3, 0.0, 0.8), center + Vector3(5.3, 0.0, -1.6)],
	]
	_build_picket_fence_multimesh("EstateBrownFenceMM", fence_segs, brown_fence_mat, 0.24, 1.18, 0.03)

	# 7. Gerador portátil vermelho + cortador de grama vermelho + fonte de pássaros + arbustos + mudas douradas (EXATO ndfhdb.jpg!)
	# Gerador vermelho junto à parede direita / cerca escura
	var g2 := Vector3(0.95, 0.0, -4.15)
	_add_contact_shadow(est, g2 + Vector3(0.0, 0.02, 0.0), Vector2(1.0, 0.8))
	_add_static_box("EstateGenTank", est, g2 + Vector3(0.0, 0.44, 0.0), Vector3(0.68, 0.28, 0.48), mats["red_toolbox"], true)
	_add_box_visual("EstateGenEng", est, g2 + Vector3(0.0, 0.20, 0.0), Vector3(0.60, 0.26, 0.40), mats["dark_metal"])
	_add_box_visual("EstateGenFrame", est, g2 + Vector3(0.0, 0.62, 0.0), Vector3(0.74, 0.04, 0.52), mats["dark_metal"])

	# Cortador de grama vermelho (Lawnmower) detalhado com alça tubular e 4 rodinhas!
	var lm := Vector3(0.25, 0.0, 0.55)
	_add_contact_shadow(est, lm + Vector3(0.0, 0.018, 0.0), Vector2(0.75, 0.65))
	_add_box_visual("MowerDeck", est, lm + Vector3(0.0, 0.16, 0.0), Vector3(0.52, 0.13, 0.42), mats["red_toolbox"])
	_add_box_visual("MowerEngine", est, lm + Vector3(0.0, 0.28, 0.0), Vector3(0.26, 0.14, 0.24), mats["dark_metal"])
	for mwx in [-0.20, 0.20]:
		for mwz in [-0.22, 0.22]:
			_add_box_visual("MowerWheel", est, lm + Vector3(mwx, 0.09, mwz), Vector3(0.14, 0.14, 0.05), mats["dark_metal"])
	for mhz in [-0.18, 0.18]:
		var mrail := _add_box_visual("MowerRail", est, lm + Vector3(-0.34, 0.46, mhz), Vector3(0.03, 0.66, 0.03), mats["dark_metal"])
		mrail.rotation_degrees.z = 36.0
	_add_box_visual("MowerGrip", est, lm + Vector3(-0.52, 0.72, 0.0), Vector3(0.035, 0.035, 0.40), mats["dark_metal"])

	# Fonte de pássaros de pedra (Birdbath) no meio do gramado!
	var bb := Vector3(1.15, 0.0, 4.15)
	_add_contact_shadow(est, bb + Vector3(0.0, 0.02, 0.0), Vector2(0.85, 0.85))
	var bb_col := CylinderMesh.new()
	bb_col.top_radius = 0.10
	bb_col.bottom_radius = 0.18
	bb_col.height = 0.74
	var bb_ci := MeshInstance3D.new()
	bb_ci.mesh = bb_col
	bb_ci.position = bb + Vector3(0.0, 0.37, 0.0)
	bb_ci.material_override = mats["concrete"]
	est.add_child(bb_ci)
	var bb_bowl := CylinderMesh.new()
	bb_bowl.top_radius = 0.36
	bb_bowl.bottom_radius = 0.16
	bb_bowl.height = 0.14
	var bb_bi := MeshInstance3D.new()
	bb_bi.mesh = bb_bowl
	bb_bi.position = bb + Vector3(0.0, 0.78, 0.0)
	bb_bi.material_override = mats["concrete"]
	est.add_child(bb_bi)

	# 2 bicicletas (verde-limão + amarelo-mostarda) encostadas FORA da cerca de madeira (EXATO ndfhdb.jpg!)
	for bk_spec in [
		[Vector3(5.95, 0.0, 3.35), Color(0.22, 0.78, 0.20), -18.0],
		[Vector3(5.95, 0.0, 2.55), Color(0.76, 0.62, 0.16), -12.0],
	]:
		var bk := Node3D.new()
		bk.position = bk_spec[0]
		bk.rotation_degrees.y = bk_spec[2]
		est.add_child(bk)
		_add_contact_shadow(bk, Vector3(0.0, 0.018, 0.0), Vector2(1.4, 0.55))
		var bmat := PBRMaterials.make_solid(bk_spec[1], 0.42, 0.25)
		for wx in [-0.46, 0.46]:
			var wh := CylinderMesh.new()
			wh.top_radius = 0.28
			wh.bottom_radius = 0.28
			wh.height = 0.05
			wh.radial_segments = 14
			var wi := MeshInstance3D.new()
			wi.mesh = wh
			wi.position = Vector3(wx, 0.28, 0.0)
			wi.rotation_degrees.x = 90.0
			wi.material_override = mats["dark_metal"]
			bk.add_child(wi)
		_add_box_visual("BikeFrame", bk, Vector3(0.0, 0.52, 0.0), Vector3(0.88, 0.055, 0.05), bmat)
		_add_box_visual("BikeFork", bk, Vector3(0.36, 0.56, 0.0), Vector3(0.055, 0.58, 0.05), bmat)
		_add_box_visual("BikeHandle", bk, Vector3(0.36, 0.86, 0.0), Vector3(0.05, 0.05, 0.44), mats["dark_metal"])
		_add_box_visual("BikeSeat", bk, Vector3(-0.22, 0.70, 0.0), Vector3(0.20, 0.06, 0.11), mats["dark_metal"])

	# Arbustos roxo + verdes junto à asa saliente e mudas douradas de outono (EXATO ndfhdb.jpg!)
	var leaf_green := PBRMaterials.load_tex("tree_leaves_green.png")
	var leaf_autumn := PBRMaterials.load_tex("tree_leaves_autumn.png")
	var flower_tex := PBRMaterials.load_tex("weed_flowers.png")
	for bsp in [
		[Vector3(0.92, 0.05, -2.05), Color(0.62, 0.76, 0.48), false, 0.85],
		[Vector3(0.95, 0.05, -2.85), Color(0.56, 0.70, 0.44), false, 0.82],
		[Vector3(0.95, 0.05, -3.45), Color(0.66, 0.54, 0.86), true, 0.90],
		[Vector3(-1.35, 0.05, 3.95), Color(0.58, 0.74, 0.44), false, 0.88],
	]:
		var bn := Node3D.new()
		bn.position = bsp[0]
		est.add_child(bn)
		var bm := StandardMaterial3D.new()
		bm.albedo_texture = flower_tex if bsp[2] else leaf_green
		bm.albedo_color = bsp[1]
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		bm.alpha_scissor_threshold = 0.40
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.roughness = 0.92
		for k in range(5):
			var qm := QuadMesh.new()
			qm.size = Vector2(0.88 * bsp[3], 0.78 * bsp[3])
			var qi := MeshInstance3D.new()
			qi.mesh = qm
			qi.position = Vector3(cos(float(k) * 1.25) * 0.14, 0.36 + (k % 2) * 0.08, sin(float(k) * 1.25) * 0.14)
			qi.rotation_degrees = Vector3(-16.0 + (k % 3) * 10.0, float(k) * 36.0, 0.0)
			qi.material_override = bm
			bn.add_child(qi)

	# 3 mudinhas douradas de outono (jardim + esquina + outro lado da rua — EXATO ndfhdb.jpg!)
	var sap_mat := StandardMaterial3D.new()
	sap_mat.albedo_texture = leaf_autumn
	sap_mat.albedo_color = Color(0.96, 0.86, 0.48)
	sap_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sap_mat.alpha_scissor_threshold = 0.40
	sap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sap_mat.roughness = 0.92
	for sap_spec in [
		[Vector3(0.45, 0.0, 5.15), 0.95],
		[Vector3(3.65, 0.0, -1.55), 0.85],
		[Vector3(13.6, 0.0, -0.4), 0.82],
	]:
		var sp_node := Node3D.new()
		sp_node.position = sap_spec[0]
		est.add_child(sp_node)
		var sc: float = sap_spec[1]
		_add_contact_shadow(sp_node, Vector3(0.0, 0.02, 0.0), Vector2(1.4 * sc, 1.4 * sc))
		var tr := CylinderMesh.new()
		tr.top_radius = 0.05 * sc
		tr.bottom_radius = 0.08 * sc
		tr.height = 1.25 * sc
		var ti := MeshInstance3D.new()
		ti.mesh = tr
		ti.position = Vector3(0.0, 0.62 * sc, 0.0)
		ti.material_override = mats["bark"]
		sp_node.add_child(ti)
		for k in range(8):
			var qm := QuadMesh.new()
			qm.size = Vector2(1.15 * sc, 1.10 * sc)
			var qi := MeshInstance3D.new()
			qi.mesh = qm
			qi.position = Vector3(cos(float(k) * 0.8) * 0.18 * sc, (1.45 + (k % 3) * 0.24) * sc, sin(float(k) * 0.8) * 0.18 * sc)
			qi.rotation_degrees = Vector3(-12.0 + (k % 3) * 14.0, float(k) * 45.0, 0.0)
			qi.material_override = sap_mat
			sp_node.add_child(qi)

	# Pequeno pinheiro conífero + cerca de arame baixa do outro lado da rua em L (EXATO ndfhdb.jpg!)
	_build_conifer_pine(center + Vector3(12.2, 0.0, 4.6), 0.65, mats)
	# Cerca baixa de mourões de madeira + 2 fios de arame ao longo do outro lado da estrada!
	var wire_mat: Material = mats["dark_metal"]
	for wseg in [
		[Vector3(14.8, 0.0, -7.0), Vector3(14.8, 0.0, 12.0)],
		[Vector3(-12.0, 0.0, 12.2), Vector3(2.5, 0.0, 12.2)],
	]:
		var wa: Vector3 = wseg[0]
		var wb: Vector3 = wseg[1]
		var wdiff := wb - wa
		var wlen := wdiff.length()
		var wyaw := atan2(wdiff.x, wdiff.z)
		var wn := Node3D.new()
		wn.position = (wa + wb) * 0.5
		wn.rotation.y = wyaw
		est.add_child(wn)
		for wy in [0.34, 0.68]:
			_add_box_visual("WireStrand", wn, Vector3(0.0, wy, 0.0), Vector3(0.025, 0.025, wlen), wire_mat)
		var posts := maxi(3, int(wlen / 2.4))
		for pi in range(posts + 1):
			var pz := -wlen * 0.5 + (float(pi) / float(posts)) * wlen
			_add_box_visual("WirePost", wn, Vector3(0.0, 0.44, pz), Vector3(0.09, 0.88, 0.09), tall_fence_mat)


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
	# 1. Cerca branca de ripas da casa inicial (termina em Z = 2.8 — ZERO invasão no quintal 1:1 ndfhdb.jpg!)
	var white_segments := [
		[Vector3(-17.0, 0.0, -13.1), Vector3(-11.8, 0.0, -13.1)],
		[Vector3(-5.6, 0.0, -13.1), Vector3(1.8, 0.0, -13.1)],
		[Vector3(-17.0, 0.0, -13.1), Vector3(-17.0, 0.0, 2.8)],
		[Vector3(-17.0, 0.0, 2.8), Vector3(-1.0, 0.0, 2.8)],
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

	# Postes de iluminação noturna azulados LIMPOS no meio-fio norte (apagam 100% no Apagão!)
	street_lamp_mat = PBRMaterials.make_solid(Color(0.14, 0.15, 0.16), 0.40)
	street_lamp_mat.emission = Color(0.75, 0.86, 1.0)
	street_lamp_mat.emission_energy_multiplier = 1.4
	street_lamp_mat.emission_enabled = false
	for pole_pos in [Vector3(-12.5, 0.0, -21.5), Vector3(0.0, 0.0, -21.5), Vector3(14.5, 0.0, -21.5)]:
		_add_static_box("StreetPole", _world_root, pole_pos + Vector3(0.0, 2.8, 0.0), Vector3(0.16, 5.6, 0.16), mats["dark_metal"], true)
		_add_box_visual("StreetArm", _world_root, pole_pos + Vector3(0.0, 5.4, 0.72), Vector3(0.10, 0.10, 1.45), mats["dark_metal"])
		_add_box_visual("StreetHead", _world_root, pole_pos + Vector3(0.0, 5.34, 1.38), Vector3(0.26, 0.12, 0.38), street_lamp_mat)
		var sl := OmniLight3D.new()
		sl.position = pole_pos + Vector3(0.0, 5.2, 1.35)
		sl.light_color = Color(0.46, 0.62, 1.0)
		sl.light_energy = 0.0
		sl.omni_range = 17.5
		sl.omni_attenuation = 1.65
		_world_root.add_child(sl)
		street_lights.append(sl)


func _build_instanced_trees(mats: Dictionary) -> void:
	# Pinheiros cônicos no jardim (ZERO sobreposição com rua/carros/ndfhdb/89zxyi!)
	_build_conifer_pine(Vector3(-15.5, 0.0, -10.8), 1.05, mats)
	_build_conifer_pine(Vector3(-16.2, 0.0, 1.8), 1.15, mats)
	_build_conifer_pine(Vector3(8.8, 0.0, -9.2), 1.08, mats)

	# Árvores caducas 100% em áreas gramadas (REMOVIDAS das áreas 1:1 ndfhdb e 89zxyi!)
	var tree_specs := [
		[Vector3(-20.2, 0.0, -9.5), 1.15, false],
		[Vector3(-19.8, 0.0, 3.8), 1.25, true],
		[Vector3(4.5, 0.0, 15.8), 1.28, true],
		[Vector3(14.5, 0.0, 16.2), 1.12, false],
		[Vector3(22.0, 0.0, 14.0), 1.08, false],
		[Vector3(-20.5, 0.0, -29.0), 1.22, false],
		[Vector3(17.5, 0.0, -29.5), 1.16, true],
		# Perímetro externo do mapa 96x96m
		[Vector3(-28.0, 0.0, -12.0), 1.32, false],
		[Vector3(-30.0, 0.0, 2.0), 1.24, true],
		[Vector3(-34.0, 0.0, 18.0), 1.30, false],
		[Vector3(12.0, 0.0, 26.0), 1.22, false],
		[Vector3(35.0, 0.0, 4.0), 1.30, true],
		[Vector3(34.0, 0.0, 17.0), 1.18, false],
		[Vector3(-26.0, 0.0, -34.0), 1.32, false],
		[Vector3(19.0, 0.0, -35.0), 1.22, true],
		[Vector3(38.0, 0.0, -29.0), 1.26, false],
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

		# Sombra suave AO da copa/tronco no chão!
		_add_contact_shadow(_world_root, pos + Vector3(0.0, 0.022, 0.0), Vector2(3.6 * sc, 3.6 * sc))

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
		trunk_m.top_radius = 0.14 * sc
		trunk_m.bottom_radius = 0.26 * sc
		trunk_m.height = 2.6 * sc
		trunk_m.radial_segments = 8
		var t_inst := MeshInstance3D.new()
		t_inst.mesh = trunk_m
		t_inst.position = Vector3(0.0, 1.3 * sc, 0.0)
		t_inst.material_override = mats["bark"]
		body.add_child(t_inst)

		# 3 galhos principais divergindo para a copa
		for b_i in range(3):
			var b_ang := float(b_i) * (TAU / 3.0) + rng.randf_range(-0.3, 0.3)
			var branch_m := CylinderMesh.new()
			branch_m.top_radius = 0.06 * sc
			branch_m.bottom_radius = 0.10 * sc
			branch_m.height = 1.45 * sc
			branch_m.radial_segments = 6
			var br := MeshInstance3D.new()
			br.mesh = branch_m
			br.position = Vector3(cos(b_ang) * 0.38 * sc, 2.35 * sc, sin(b_ang) * 0.38 * sc)
			br.rotation = Vector3(sin(b_ang) * 0.55, 0.0, -cos(b_ang) * 0.55)
			br.material_override = mats["bark"]
			body.add_child(br)

		# 48 cartas menores e mais finas formando copa orgânica densa estilo Project Zomboid!
		var target_arr := autumn_leaves if is_autumn else green_leaves
		var canopy_center := pos + Vector3(0.0, 3.10 * sc, 0.0)
		for _c in range(48):
			var theta := rng.randf_range(0.0, TAU)
			var phi := rng.randf_range(-0.42, 0.88)
			var rad := rng.randf_range(0.28, 1.65) * sc
			var offset := Vector3(
				cos(theta) * cos(phi) * rad,
				sin(phi) * rad * 0.85,
				sin(theta) * cos(phi) * rad
			)
			var card_scale := rng.randf_range(0.88, 1.38) * sc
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

	_create_multimesh("TreeCanopyGreenMM", leaf_quad, green_mat, green_leaves, Color(1.0, 1.0, 1.0), 0.14, false)
	_create_multimesh("TreeCanopyAutumnMM", leaf_quad, autumn_mat, autumn_leaves, Color(1.0, 1.0, 1.0), 0.14, false)


func _build_instanced_grass_and_weeds() -> void:
	# Tufos de grama + flores silvestres em 2 draw calls leves para GPU mobile!
	var grass_transforms: Array[Transform3D] = []
	var weed_transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001

	for _i in range(1350):
		var wx := rng.randf_range(-38.0, 38.0)
		var wz := rng.randf_range(-34.0, 36.0)
		if _is_grass_excluded(wx, wz):
			continue

		# Densidade maior perto de bordas (estradas, cercas, árvores) e manchas orgânicas
		var patch := 0.5 + 0.5 * sin(wx * 0.22) * cos(wz * 0.25)
		if rng.randf() > (0.45 + patch * 0.45):
			continue

		var is_weed := rng.randf() < 0.21
		var sc := rng.randf_range(0.45, 0.88) if not is_weed else rng.randf_range(0.55, 0.98)
		var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc, sc * rng.randf_range(0.75, 1.25), sc))
		var xf := Transform3D(b, Vector3(wx, 0.0, wz))
		if is_weed:
			weed_transforms.append(xf)
		else:
			grass_transforms.append(xf)

	# Tufos silvestres extras no gramado & acostamento da cena ndfhdb.jpg (X=-28..4, Z=12..36)
	for _j in range(200):
		var wx2 := rng.randf_range(-28.0, 4.0)
		var wz2 := rng.randf_range(12.0, 36.0)
		if _is_grass_excluded(wx2, wz2):
			continue
		var is_w2 := rng.randf() < 0.26
		var sc2 := rng.randf_range(0.42, 0.84)
		var b2 := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc2, sc2 * rng.randf_range(0.70, 1.20), sc2))
		if is_w2:
			weed_transforms.append(Transform3D(b2, Vector3(wx2, 0.0, wz2)))
		else:
			grass_transforms.append(Transform3D(b2, Vector3(wx2, 0.0, wz2)))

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
	mat.set_shader_parameter("wind_strength", 0.028 if is_canopy else 0.036)
	mat.set_shader_parameter("wind_speed", 0.90 if is_canopy else 1.15)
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
	_add_contact_shadow(_world_root, pos + Vector3(0.0, 0.022, 0.0), Vector2(2.6 * sc, 2.6 * sc))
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
	pmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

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
	house_window_mats.append(g_mat)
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
	rain_particles.amount = 220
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


func _add_contact_shadow(parent_node: Node3D, pos: Vector3, sz: Vector2) -> MeshInstance3D:
	var sh := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz
	sh.mesh = q
	sh.position = pos
	sh.rotation_degrees.x = -90.0
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = PBRMaterials.load_tex("contact_shadow.png")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh.material_override = mat
	parent_node.add_child(sh)
	return sh


func _build_organic_hedge(h_name: String, a: Vector3, b: Vector3, mats: Dictionary) -> void:
	# Sebe aparada orgânica com topo arredondado, folhagem saltando nas bordas e sombra AO no chão (EXATO 3f7y19.jpg!)
	var diff := b - a
	var length := diff.length()
	var center := (a + b) * 0.5
	var yaw := atan2(diff.x, diff.z)

	var body := StaticBody3D.new()
	body.name = h_name
	body.position = center
	body.rotation.y = yaw
	_world_root.add_child(body)

	var col := CollisionShape3D.new()
	var csh := BoxShape3D.new()
	csh.size = Vector3(0.86, 0.96, length)
	col.shape = csh
	col.position = Vector3(0.0, 0.48, 0.0)
	body.add_child(col)

	# Sombra AO na base da sebe
	_add_contact_shadow(body, Vector3(0.0, 0.020, 0.0), Vector2(1.45, length + 0.65))

	# Miolo aparado com topo arredondado (cilindro longitudinal sobre base — ZERO bloco de Lego!)
	_add_box_visual("HedgeCore", body, Vector3(0.0, 0.36, 0.0), Vector3(0.76, 0.70, length), mats["hedge_leaves"])
	var crown := CylinderMesh.new()
	crown.top_radius = 0.39
	crown.bottom_radius = 0.39
	crown.height = length
	crown.radial_segments = 12
	var ci := MeshInstance3D.new()
	ci.mesh = crown
	ci.position = Vector3(0.0, 0.68, 0.0)
	ci.rotation_degrees.x = 90.0
	ci.scale = Vector3(1.0, 1.0, 0.72)
	ci.material_override = mats["hedge_leaves"]
	body.add_child(ci)

	# Tufos orgânicos de folhas saltando no topo e laterais (dá silhueta viva de cerca-viva!)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_texture = PBRMaterials.load_tex("tree_leaves_green.png")
	leaf_mat.albedo_color = Color(0.72, 0.86, 0.56)
	leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf_mat.alpha_scissor_threshold = 0.42
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf_mat.roughness = 0.92
	var rng := RandomNumberGenerator.new()
	rng.seed = h_name.hash()
	var tuft_count := maxi(8, int(length * 2.6))
	for i in range(tuft_count):
		var tz := -length * 0.48 + (float(i) / float(maxi(1, tuft_count - 1))) * length * 0.96
		var qm := QuadMesh.new()
		qm.size = Vector2(rng.randf_range(0.58, 0.84), rng.randf_range(0.52, 0.76))
		var qi := MeshInstance3D.new()
		qi.mesh = qm
		qi.position = Vector3(rng.randf_range(-0.24, 0.24), rng.randf_range(0.54, 0.84), tz)
		qi.rotation_degrees = Vector3(rng.randf_range(-24.0, 24.0), rng.randf_range(0.0, 180.0), rng.randf_range(-18.0, 18.0))
		qi.material_override = leaf_mat
		body.add_child(qi)


func _build_street_details(mats: Dictionary) -> void:
	# Faixas amarelas duplas INTERROMPIDAS ANTES do cruzamento 4 vias (27, -18) — ZERO faixa cortando a faixa de pedestres (EXATO 89zxyi.png!)
	var yel_mat := StandardMaterial3D.new()
	yel_mat.albedo_texture = PBRMaterials.load_tex("yellow_line.png")
	yel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	yel_mat.roughness = 0.92
	yel_mat.uv1_scale = Vector3(1.0, 22.0, 1.0)
	for dy in [-0.11, 0.11]:
		# Pista Leste-Oeste dividida em 2 trechos (Oeste: X=-44..19.6 | Leste: X=34.4..46)
		for seg_x in [[-12.2, 63.6], [40.2, 11.6]]:
			var ym := MeshInstance3D.new()
			var yq := QuadMesh.new()
			yq.size = Vector2(0.10, seg_x[1])
			ym.mesh = yq
			ym.position = Vector3(seg_x[0], 0.017, -18.0 + dy)
			ym.rotation_degrees = Vector3(-90.0, 90.0, 0.0)
			ym.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ym.material_override = yel_mat
			_world_root.add_child(ym)
		# Pista Norte-Sul dividida em 2 trechos (Norte: Z=-44..-32.0 fora do corte 89zxyi | Sul: Z=-11.6..44)
		for seg_z in [[-38.0, 12.0], [16.2, 55.6]]:
			var yme := MeshInstance3D.new()
			var yqe := QuadMesh.new()
			yqe.size = Vector2(0.10, seg_z[1])
			yme.mesh = yqe
			yme.position = Vector3(27.0 + dy, 0.017, seg_z[0])
			yme.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			yme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			yme.material_override = yel_mat
			_world_root.add_child(yme)

	# Calçadas de concreto com meio-fio 3D elevado + sarjeta sombreada (EXATO 89zxyi.png & 3f7y19.jpg!)
	var curb_mat := PBRMaterials.make_solid(Color(0.56, 0.55, 0.50), 0.88)
	var gutter_mat := PBRMaterials.make_solid(Color(0.22, 0.21, 0.20), 0.94)
	_add_box_visual("SidewalkSouth", _world_root, Vector3(-11.0, 0.036, -13.15), Vector3(68.0, 0.072, 1.7), mats["sidewalk"])
	_add_box_visual("CurbSouth", _world_root, Vector3(-11.0, 0.048, -14.02), Vector3(68.0, 0.096, 0.16), curb_mat)
	_add_box_visual("GutterSouth", _world_root, Vector3(-11.0, 0.014, -14.18), Vector3(68.0, 0.01, 0.22), gutter_mat)

	_add_box_visual("SidewalkNorth", _world_root, Vector3(-11.0, 0.036, -22.85), Vector3(68.0, 0.072, 1.7), mats["sidewalk"])
	_add_box_visual("CurbNorth", _world_root, Vector3(-11.0, 0.048, -21.98), Vector3(68.0, 0.096, 0.16), curb_mat)
	_add_box_visual("GutterNorth", _world_root, Vector3(-11.0, 0.014, -21.82), Vector3(68.0, 0.01, 0.22), gutter_mat)

	# 4 Esquinas largas de calçada de concreto quadriculado do cruzamento 1:1 89zxyi.png!
	# NW (X<=23.0, Z<=-22.0 = TOP-LEFT na tela!) | NE (X>=31.0, Z<=-22.0 = BOTTOM-RIGHT na tela!)
	# SW (X<=23.0, Z>=-14.0) | SE (X>=31.0, Z>=-14.0)
	var sw_corner_mat := PBRMaterials.make_pbr("sidewalk", Vector3(4.5, 4.5, 4.5), 0.62, 0.012, Color(0.98, 0.97, 0.92), false, false)
	for c_spec in [
		["CornerNW", Vector3(20.0, 0.042, -25.0), Vector3(6.0, 0.084, 6.0), Vector3(23.0, 0.050, -25.0), Vector3(0.18, 0.10, 6.16), Vector3(20.0, 0.050, -22.0), Vector3(6.16, 0.10, 0.18)],
		["CornerNE", Vector3(34.0, 0.042, -25.0), Vector3(6.0, 0.084, 6.0), Vector3(31.0, 0.050, -25.0), Vector3(0.18, 0.10, 6.16), Vector3(34.0, 0.050, -22.0), Vector3(6.16, 0.10, 0.18)],
		["CornerSW", Vector3(20.0, 0.042, -11.0), Vector3(6.0, 0.084, 6.0), Vector3(23.0, 0.050, -11.0), Vector3(0.18, 0.10, 6.16), Vector3(20.0, 0.050, -14.0), Vector3(6.16, 0.10, 0.18)],
		["CornerSE", Vector3(34.0, 0.042, -11.0), Vector3(6.0, 0.084, 6.0), Vector3(31.0, 0.050, -11.0), Vector3(0.18, 0.10, 6.16), Vector3(34.0, 0.050, -14.0), Vector3(6.16, 0.10, 0.18)],
	]:
		_add_box_visual(c_spec[0], _world_root, c_spec[1], c_spec[2], sw_corner_mat)
		_add_box_visual(c_spec[0] + "CurbX", _world_root, c_spec[3], c_spec[4], curb_mat)
		_add_box_visual(c_spec[0] + "CurbZ", _world_root, c_spec[5], c_spec[6], curb_mat)

	# Poste cilíndrico cinza na esquina NW (TOP-LEFT na tela — EXATO 89zxyi.png!)
	var nw_pole := CylinderMesh.new()
	nw_pole.top_radius = 0.13
	nw_pole.bottom_radius = 0.16
	nw_pole.height = 4.6
	nw_pole.radial_segments = 14
	var nw_pi := MeshInstance3D.new()
	nw_pi.mesh = nw_pole
	nw_pi.position = Vector3(22.15, 2.35, -24.15)
	nw_pi.material_override = PBRMaterials.make_solid(Color(0.42, 0.43, 0.42), 0.72, 0.15)
	_world_root.add_child(nw_pi)

	for sx in [-8.0, -3.5, 1.0, 5.5, 10.0]:
		_add_box_visual("ParkingLine", _world_root, Vector3(sx, 0.018, -25.2), Vector3(0.10, 0.01, 4.4), mats["yellow_paint"])

	# 2 Faixas de pedestres desgastadas 1:1 89zxyi.png (7 listras limpas cada, SEM linha amarela cortando!)
	var cw_mat := StandardMaterial3D.new()
	cw_mat.albedo_texture = PBRMaterials.load_tex("crosswalk_stripe.png")
	cw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cw_mat.roughness = 0.90
	# Faixa Principal (entre NW e NE: X = 23.6..30.4 em Z = -20.5, barras alongadas em Z!)
	for i in range(7):
		var cw_x := 23.75 + float(i) * 1.08
		var cwi := MeshInstance3D.new()
		var cwq := QuadMesh.new()
		cwq.size = Vector2(2.35, 0.56)
		cwi.mesh = cwq
		cwi.position = Vector3(cw_x, 0.020, -20.55)
		cwi.rotation_degrees = Vector3(-90.0, 90.0, 0.0)
		cwi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cwi.material_override = cw_mat
		_world_root.add_child(cwi)
	# Faixa Secundária à esquerda (entre NW e SW: Z = -21.3..-14.7 em X = 21.55, barras alongadas em X!)
	for i in range(7):
		var cw_z := -21.25 + float(i) * 1.08
		var cwi2 := MeshInstance3D.new()
		var cwq2 := QuadMesh.new()
		cwq2.size = Vector2(2.35, 0.56)
		cwi2.mesh = cwq2
		cwi2.position = Vector3(21.55, 0.020, cw_z)
		cwi2.rotation_degrees.x = -90.0
		cwi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cwi2.material_override = cw_mat
		_world_root.add_child(cwi2)

	# Tampa de bueiro circular de ferro no asfalto (EXATO 3f7y19.jpg!)
	for mh_pos in [Vector3(-1.8, 0.018, -18.9), Vector3(14.5, 0.018, -17.2)]:
		var mh := CylinderMesh.new()
		mh.top_radius = 0.42
		mh.bottom_radius = 0.42
		mh.height = 0.016
		mh.radial_segments = 16
		var mhi := MeshInstance3D.new()
		mhi.mesh = mh
		mhi.position = mh_pos
		mhi.material_override = mats["dark_metal"]
		_world_root.add_child(mhi)

	# Poste fino cinza-claro com 2 hastes horizontais + caixa marrom-amarelada vertical em primeiro plano (EXATO 89zxyi.png — livre do para-choque!)
	var tl := Node3D.new()
	tl.position = Vector3(29.45, 0.04, -12.75)
	_world_root.add_child(tl)
	_add_contact_shadow(tl, Vector3(0.0, 0.02, 0.0), Vector2(0.55, 0.55))
	var pole_gray := PBRMaterials.make_solid(Color(0.58, 0.60, 0.58), 0.58, 0.25)
	var signal_housing := PBRMaterials.make_solid(Color(0.36, 0.30, 0.16), 0.72, 0.12)
	var signal_trim := PBRMaterials.make_solid(Color(0.76, 0.62, 0.18), 0.65, 0.10)
	var tl_cyl := CylinderMesh.new()
	tl_cyl.top_radius = 0.068
	tl_cyl.bottom_radius = 0.075
	tl_cyl.height = 4.65
	tl_cyl.radial_segments = 12
	var tl_ci := MeshInstance3D.new()
	tl_ci.mesh = tl_cyl
	tl_ci.position = Vector3(0.0, 2.32, 0.0)
	tl_ci.material_override = pole_gray
	tl.add_child(tl_ci)
	_add_collider_only("TrafficPoleCol", tl, Vector3(0.0, 2.2, 0.0), Vector3(0.18, 4.4, 0.18))
	# 2 hastes finas horizontais apontando para cima-direita (-Z) ligando o poste à caixa vertical!
	for ay in [3.95, 3.12]:
		_add_box_visual("TrafficBar", tl, Vector3(0.0, ay, -0.34), Vector3(0.045, 0.045, 0.68), pole_gray)
	_add_box_visual("TrafficBoxBody", tl, Vector3(0.0, 3.54, -0.74), Vector3(0.28, 1.02, 0.34), signal_housing)
	_add_box_visual("TrafficBoxTop", tl, Vector3(0.0, 4.06, -0.74), Vector3(0.30, 0.06, 0.36), signal_trim)
	_add_box_visual("TrafficVisor", tl, Vector3(-0.15, 3.54, -0.74), Vector3(0.04, 0.96, 0.28), signal_trim)

	# Sebes verdes aparadas orgânicas (cercas-vivas) bordando o quintal leste (mantidas longe da esquina 89zxyi!)
	_build_organic_hedge("TrimmedHedge1", Vector3(4.8, 0.0, -12.6), Vector3(16.6, 0.0, -12.6), mats)
	_build_organic_hedge("TrimmedHedge2", Vector3(18.6, 0.0, -12.0), Vector3(18.6, 0.0, -4.4), mats)

	# Churrasqueira redonda vermelha (Kettle BBQ) no quintal sul (EXATO j83gxx.jpg!)
	var bbq := Node3D.new()
	bbq.position = Vector3(-5.2, 0.0, 1.5)
	_world_root.add_child(bbq)
	_add_contact_shadow(bbq, Vector3(0.0, 0.02, 0.0), Vector2(1.05, 1.05))
	var kettle := SphereMesh.new()
	kettle.radius = 0.32
	kettle.height = 0.56
	kettle.radial_segments = 14
	kettle.rings = 8
	var ki := MeshInstance3D.new()
	ki.mesh = kettle
	ki.position = Vector3(0.0, 0.72, 0.0)
	ki.material_override = mats["red_toolbox"]
	bbq.add_child(ki)
	_add_box_visual("BBQRim", bbq, Vector3(0.0, 0.72, 0.0), Vector3(0.68, 0.05, 0.68), mats["dark_metal"])
	_add_box_visual("BBQHandle", bbq, Vector3(0.0, 1.04, 0.0), Vector3(0.18, 0.05, 0.05), mats["dark_metal"])
	for bl in [Vector3(-0.18, 0.34, -0.16), Vector3(0.18, 0.34, -0.16), Vector3(0.0, 0.34, 0.20)]:
		_add_box_visual("BBQLeg", bbq, bl, Vector3(0.04, 0.68, 0.04), mats["metal_door"])

	# Hidrante vermelho clássico na guia externa da calçada (livre da cerca!)
	var hyd := Node3D.new()
	hyd.position = Vector3(-4.8, 0.04, -14.00)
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

	# Letreiro neon "OPEN" controlado pela rede elétrica (apaga no Apagão!)
	neon_mat = PBRMaterials.make_solid(Color(1.0, 0.32, 0.62), 0.2)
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
	# 8 carros 3D esculpidos com posições & ângulos 1:1 exatos de 89zxyi.png, ndfhdb.jpg, blljb9.jpg e tg7l36.jpg!
	var specs := [
		[Vector3(-7.4, 0.02, -10.8), -12.0, ZomboidVehicle.VehicleStyle.PICKUP_RED],       # Hatchback vermelho na garagem (tg7l36!)
		[Vector3(-7.6, 0.02, -16.4), -90.0, ZomboidVehicle.VehicleStyle.SEDAN_BLUE],       # Sedan azul na pista sul
		[Vector3(2.2, 0.02, -16.4), 90.0, ZomboidVehicle.VehicleStyle.POLICE_CRUISER],     # Viatura Polícia Knox
		[Vector3(26.15, 0.02, -20.65), 165.0, ZomboidVehicle.VehicleStyle.MUSCLE_GOLD],    # Muscle Car Dourado diagonal na faixa (EXATO 89zxyi.png!)
		[Vector3(-11.8, 0.02, 15.6), -90.0, ZomboidVehicle.VehicleStyle.SUV_WHITE],        # SUV Branco 90s na entrada de terra (EXATO ndfhdb.jpg!)
		[Vector3(-7.1, 0.02, 20.2), -90.0, ZomboidVehicle.VehicleStyle.SUV_TAN],           # SUV Bege 4x4 na estrada L (EXATO ndfhdb.jpg!)
		[Vector3(5.6, 0.02, -25.2), 90.0, ZomboidVehicle.VehicleStyle.DELIVERY_VAN],       # Van no estacionamento
		[Vector3(-16.5, 0.02, -19.8), 90.0, ZomboidVehicle.VehicleStyle.SEDAN_BURGUNDY],   # Sedan Vinho na pista norte (blljb9!)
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
	# Zumbis na rua principal e fazenda (100% fora do cruzamento 89zxyi e da casa 1:1 ndfhdb!)
	var positions: Array[Vector3] = [
		Vector3(-3.8, 0.05, -18.8),
		Vector3(-2.1, 0.05, -17.6),
		Vector3(-0.8, 0.05, -19.4),
		Vector3(6.8, 0.05, -18.6),
		Vector3(8.2, 0.05, -19.6),
		Vector3(-11.8, 0.05, -24.5),
		Vector3(-7.0, 0.05, -25.5),
		Vector3(10.6, 0.05, -24.8),
		Vector3(12.2, 0.05, -18.8),
		Vector3(25.2, 0.05, -5.5),
		Vector3(25.5, 0.05, 4.2),
		Vector3(-22.0, 0.05, -16.8),
		Vector3(7.2, 0.05, 13.8),
		Vector3(11.4, 0.05, 14.6),
	]
	for i in range(positions.size()):
		var z := ZomboidZombie.new()
		z.name = "Zombie_%d" % (i + 1)
		z.position = positions[i]
		_world_root.add_child(z)
		zombies.append(z)


func _add_pz_window(
	parent_node: Node3D,
	pos: Vector3,
	size_wh: Vector2,
	rot_y: float,
	win_mat: Material,
	sill_mat: Material
) -> void:
	# Janela PZ detalhada (window_pz.png) com moldura saliente e peitoril — ZERO buraco preto chapado!
	var win := Node3D.new()
	win.position = pos
	win.rotation_degrees.y = rot_y
	parent_node.add_child(win)
	var qm := QuadMesh.new()
	qm.size = size_wh
	var qi := MeshInstance3D.new()
	qi.name = "PZWindowQuad"
	qi.mesh = qm
	qi.position = Vector3(0.0, 0.0, 0.025)
	qi.material_override = win_mat
	win.add_child(qi)
	# Peitoril e cabeçote sutis em 3D
	_add_box_visual("WinSill", win, Vector3(0.0, -size_wh.y * 0.5 - 0.02, 0.045), Vector3(size_wh.x + 0.08, 0.055, 0.09), sill_mat)
	_add_box_visual("WinHead", win, Vector3(0.0, size_wh.y * 0.5 + 0.015, 0.03), Vector3(size_wh.x + 0.06, 0.045, 0.06), sill_mat)


func _create_stair_wedge_mesh(total_len: float, total_h: float, width: float) -> ArrayMesh:
	# Prisma inclinado maciço e contínuo sob os degraus (lateral de carvalho liso como jqahrr.jpg!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var p0 := Vector3(0.0, 0.0, 0.0)
	var p1 := Vector3(-total_len, 0.0, 0.0)
	var p2 := Vector3(-total_len, total_h, 0.0)
	var p3 := Vector3(0.0, 0.14, 0.0)

	# Lado +Z (voltado para a câmera isométrica na frente-esquerda — normal levemente inclinada pra cima p/ pegar a luz do teto igual jqahrr.jpg!)
	var a := p0 + Vector3(0.0, 0.0, hw)
	var b := p1 + Vector3(0.0, 0.0, hw)
	var c := p2 + Vector3(0.0, 0.0, hw)
	var d := p3 + Vector3(0.0, 0.0, hw)
	st.set_normal(Vector3(0.0, 0.65, 0.76).normalized())
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(a)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(a)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c)
	st.set_uv(Vector2(1.0, 0.92)); st.add_vertex(d)

	# Lado -Z (voltado para o interior da sala!)
	var a2 := p0 + Vector3(0.0, 0.0, -hw)
	var b2 := p1 + Vector3(0.0, 0.0, -hw)
	var c2 := p2 + Vector3(0.0, 0.0, -hw)
	var d2 := p3 + Vector3(0.0, 0.0, -hw)
	st.set_normal(Vector3(0.0, 0.0, -1.0))
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(a2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c2)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b2)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(a2)
	st.set_uv(Vector2(1.0, 0.92)); st.add_vertex(d2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c2)

	# Parede traseira em -total_len
	st.set_normal(Vector3(-1.0, 0.0, 0.0))
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b2)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(c2)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(c2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c)

	return st.commit()


func _build_materials() -> Dictionary:
	var mats: Dictionary = {}
	mats["wood_floor"] = PBRMaterials.make_pbr("wood_floor", Vector3(2.8, 2.8, 2.8), 0.72, 0.018, Color.WHITE, false, false)
	mats["wood_wall"] = PBRMaterials.make_pbr("wood_wall", Vector3(2.4, 1.4, 2.4), 0.78, 0.020, Color.WHITE, false, false)
	mats["fence_cedar"] = PBRMaterials.make_pbr("fence_cedar", Vector3(1.6, 1.0, 1.6), 0.65, 0.012, Color(1.04, 1.0, 0.95), false, false)
	mats["stair_oak_side"] = PBRMaterials.make_pbr("stair_oak_side", Vector3(1.4, 1.4, 1.4), 0.48, 0.0, Color(1.05, 0.98, 0.88), false, false)
	mats["plaster_warm"] = PBRMaterials.make_pbr("plaster_warm", Vector3(2.4, 1.0, 2.4), 0.65, 0.012, Color.WHITE, false, false)
	mats["kitchen_tile"] = PBRMaterials.make_pbr("kitchen_tile", Vector3(2.0, 2.2, 2.0), 0.60, 0.012, Color.WHITE, false, false)
	mats["paver_stone"] = PBRMaterials.make_pbr("paver_stone", Vector3(1.4, 2.0, 1.4), 0.80, 0.018, Color.WHITE, false, false)
	mats["cobble_path"] = PBRMaterials.make_pbr("cobble_path", Vector3(2.0, 2.0, 2.0), 0.85, 0.018, Color.WHITE, false, false)
	mats["hedge_leaves"] = PBRMaterials.make_pbr("hedge_leaves", Vector3(6.0, 1.0, 1.0), 0.90, 0.020, Color.WHITE, false, false)
	mats["brick_red"] = PBRMaterials.make_pbr("brick_red", Vector3(4.2, 2.0, 4.2), 0.85, 0.022, Color.WHITE, false, false)
	mats["sidewalk"] = PBRMaterials.make_pbr("sidewalk", Vector3(14.0, 1.0, 1.0), 0.58, 0.014, Color.WHITE, false, false)
	mats["siding_white"] = PBRMaterials.make_pbr("siding_white", Vector3(2.2, 1.0, 2.2), 0.76, 0.018, Color(0.96, 0.96, 0.94), false, false)
	mats["siding_taupe"] = PBRMaterials.make_pbr("siding_taupe", Vector3(2.2, 2.0, 2.2), 0.56, 0.012, Color(0.96, 0.92, 0.86), false, false)
	mats["roof_shingles"] = PBRMaterials.make_pbr("roof_shingles", Vector3(3.6, 2.6, 3.6), 0.95, 0.026, Color.WHITE, false, false)
	mats["metal_roof"] = PBRMaterials.make_pbr("metal_roof", Vector3(2.2, 2.2, 2.2), 0.82, 0.020, Color.WHITE, false, false)
	mats["hay"] = PBRMaterials.make_pbr("hay", Vector3(2.0, 2.0, 2.0), 0.72, 0.018, Color.WHITE, false, false)
	mats["crate"] = PBRMaterials.make_pbr("wood_floor", Vector3(1.0, 1.0, 1.0), 0.60, 0.014, Color(0.95, 0.88, 0.78), false, false)
	mats["wood_table"] = PBRMaterials.make_pbr("wood_wall", Vector3(1.2, 1.2, 1.2), 0.56, 0.012, Color(0.84, 0.76, 0.66), false, false)
	mats["coop_wall"] = PBRMaterials.make_pbr("wood_wall", Vector3(1.5, 1.2, 1.5), 0.62, 0.014, Color(1.14, 1.12, 1.04), false, false)
	mats["concrete"] = PBRMaterials.make_pbr("sidewalk", Vector3(2.0, 2.0, 2.0), 0.48, 0.012, Color(0.96, 0.96, 0.93), false, false)
	mats["bark"] = PBRMaterials.make_pbr("wood_wall", Vector3(1.4, 2.0, 1.4), 0.82, 0.018, Color(0.66, 0.56, 0.46), false, false)
	mats["sofa"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(1.6, 1.6, 1.6), 0.65, 0.0, Color(0.92, 0.84, 0.72))

	var win_pz := StandardMaterial3D.new()
	win_pz.albedo_texture = PBRMaterials.load_tex("window_pz.png")
	win_pz.roughness = 0.42
	win_pz.metallic = 0.06
	win_pz.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mats["window_pz"] = win_pz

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
