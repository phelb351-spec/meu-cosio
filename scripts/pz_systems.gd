class_name PZSystems
extends Node

# Simulação de Mundo, Base 3D, Clima, Eventos Meta, Fogo, Coleta, Horta e Sobrevivência PZ (v11)!

signal world_toast(msg: String)
signal broadcast_noise(origin: Vector3, radius: float)

var player: ZomboidPlayer
var stats: SurvivalStats
var world_builder: TestWorldBuilder

# Estado do mundo (#25, #43, #45, #46, #58, #61, #62, #81, #86, #87, #89)
var curtains_closed: bool = false
var barricades: Dictionary = {}             # door_index -> plank_count
var barricade_nodes: Array[Node3D] = []
var fires: Array[Dictionary] = []           # {"pos", "life", "node", "light"}
var rain_collectors: Array[Dictionary] = [] # {"pos", "water", "node"}
var crops_stage: int = 0                    # 0=arado, 1=plantado, 2=regado, 3=maduro
var erosion_pct: float = 0.0
var alarm_timer: float = 0.0
var alarm_pos: Vector3 = Vector3.ZERO
var heli_timer: float = 0.0
var heli_done: bool = false
var _meta_event_timer: float = 55.0
var _thunder_timer: float = 18.0
var _fire_tick: float = 0.0
var _is_storm: bool = false
var _curtain_node: MeshInstance3D = null


func setup(p: ZomboidPlayer, s: SurvivalStats, wb: TestWorldBuilder) -> void:
	player = p
	stats = s
	world_builder = wb


func step(delta: float, is_raining: bool, is_storm: bool) -> void:
	_is_storm = is_storm
	erosion_pct = clampf(float(stats.day_count - 1) * 3.5 + (stats.game_minutes / 1440.0) * 3.5, 0.0, 100.0)

	# Alarme de casa / carro (#81)
	if alarm_timer > 0.0:
		alarm_timer -= delta
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").set_alarm_active(true)
		if int(alarm_timer * 10.0) % 15 == 0:
			broadcast_noise.emit(alarm_pos, 32.0)
		if alarm_timer <= 0.0 and has_node("/root/PZAudio"):
			get_node("/root/PZAudio").set_alarm_active(false)

	# Evento do Helicóptero (#25)
	if heli_timer > 0.0:
		heli_timer -= delta
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").set_heli_active(true, -9.0)
		if int(heli_timer * 10.0) % 18 == 0:
			broadcast_noise.emit(player.global_position, 42.0)
		if heli_timer <= 0.0:
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").set_heli_active(false)
			world_toast.emit("O helicóptero se afastou... mas deixou zumbis na região.")
	elif not heli_done and stats.day_count >= 2 and stats.game_minutes > 600.0:
		if not has_node("/root/PZConfig") or bool(get_node("/root/PZConfig").sandbox.get("helicopter_event", true)):
			heli_done = true
			trigger_helicopter_event()

	# Meta-eventos periódicos (tiro distante / grito / vidro estourando — #25, #100)
	_meta_event_timer -= delta
	if _meta_event_timer <= 0.0:
		_meta_event_timer = randf_range(55.0, 110.0)
		_trigger_random_meta_event()

	# Trovões na tempestade (#43)
	if _is_storm:
		_thunder_timer -= delta
		if _thunder_timer <= 0.0:
			_thunder_timer = randf_range(12.0, 26.0)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("thunder", -6.0, 0.14)
			world_toast.emit("TROVÃO! Tempestade forte lá fora.")

	# Coletores de chuva enchendo água contaminada (#61, #98)
	if is_raining and not rain_collectors.is_empty():
		for rc in rain_collectors:
			rc["water"] = minf(100.0, float(rc["water"]) + delta * 4.5)

	# Fogo / Molotov queimando zumbis + luz cintilante realista (#47, #87)
	_fire_tick += delta
	if _fire_tick >= 0.14:
		var dt_f := _fire_tick
		_fire_tick = 0.0
		var alive_fires: Array[Dictionary] = []
		for f in fires:
			f["life"] = float(f["life"]) - dt_f
			var fl: OmniLight3D = f.get("light", null)
			if is_instance_valid(fl):
				fl.light_energy = 2.6 + sin(Time.get_ticks_msec() * 0.015) * 0.55 + randf_range(-0.25, 0.25)
			var fpos: Vector3 = f["pos"]
			for z in world_builder.zombies:
				if is_instance_valid(z) and z.ai_state != ZomboidZombie.AIState.DEAD:
					if z.global_position.distance_to(fpos) < 2.1:
						z.apply_damage(6.0, (z.global_position - fpos).normalized(), false, false)
						if randf() < 0.35:
							z.show_floating_text("FOGO!", Color(1.0, 0.48, 0.12))
			if float(f["life"]) > 0.0:
				alive_fires.append(f)
			elif is_instance_valid(f["node"]):
				(f["node"] as Node).queue_free()
		fires = alive_fires


func get_corpse_nausea_at(pos: Vector3) -> float:
	var dead_near := 0
	for z in world_builder.zombies:
		if is_instance_valid(z) and z.visible and z.ai_state == ZomboidZombie.AIState.DEAD:
			if z.global_position.distance_to(pos) < 4.5:
				dead_near += 1
	return maxf(0.0, float(dead_near - 1) * 0.45)


func damage_barricade(door_idx: int) -> bool:
	var cur := int(barricades.get(door_idx, 0))
	if cur <= 0:
		return false
	cur -= 1
	barricades[door_idx] = cur
	if not barricade_nodes.is_empty():
		var last: Node3D = barricade_nodes.pop_back()
		if is_instance_valid(last):
			last.queue_free()
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("door_break", -5.0)
	world_toast.emit("Zumbis arrancaram uma tábua da barricada! (%d restante(s))" % cur)
	return true


func trigger_alarm(pos: Vector3) -> void:
	alarm_pos = pos
	alarm_timer = 14.0
	broadcast_noise.emit(pos, 32.0)
	world_toast.emit("ALARME DISPARADO! Zumbis vindo de longe!")


func trigger_helicopter_event() -> void:
	heli_timer = 22.0
	world_toast.emit("HELICÓPTERO! As pás estão atraindo a horda pra cá!")


func _trigger_random_meta_event() -> void:
	var r := randi() % 3
	var offset := Vector3(randf_range(-18.0, 18.0), 0.0, randf_range(-18.0, 18.0))
	var ev_pos := player.global_position + offset
	if r == 0:
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("gunshot", -15.0, 0.12)
		broadcast_noise.emit(ev_pos, 24.0)
		world_toast.emit("Você ouviu disparos distantes...")
	elif r == 1:
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("glass_break", -14.0, 0.12)
		broadcast_noise.emit(ev_pos, 18.0)
		world_toast.emit("Som de vidro estourando por perto!")
	else:
		broadcast_noise.emit(ev_pos, 20.0)
		world_toast.emit("Grito distante ecoou pela vizinhança...")


# === AÇÕES DE BASE 3D, CRAFTING E SOBREVIVÊNCIA ===
func craft_or_action(action_id: String) -> void:
	match action_id:
		"barricade":
			if int(stats.inventory.get("plank", 0)) < 1 or int(stats.inventory.get("nails", 0)) < 1:
				world_toast.emit("Precisa de 1 Tábua + 1 Pregos!")
				return
			stats.inventory["plank"] = int(stats.inventory["plank"]) - 1
			stats.inventory["nails"] = int(stats.inventory["nails"]) - 1
			var bi := int(barricades.get(0, 0)) + 1
			barricades[0] = bi
			_spawn_barricade_plank(bi)
			stats.add_xp("carpentry", 14.0)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("hammer", -5.0, 0.10)
			broadcast_noise.emit(player.global_position, 9.5)
			world_toast.emit("Tábua pregada na porta! (%d de reforço)" % bi)
		"disassemble":
			stats.inventory["plank"] = int(stats.inventory["plank"]) + 2
			stats.inventory["nails"] = int(stats.inventory["nails"]) + 1
			stats.add_xp("carpentry", 16.0)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("hammer", -7.0, 0.14)
			broadcast_noise.emit(player.global_position, 10.0)
			world_toast.emit("Desmontou móvel: +2 Tábuas, +1 Pregos!")
		"rip_clothes":
			stats.inventory["ripped_sheet"] = int(stats.inventory.get("ripped_sheet", 0)) + 2
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("vault", -8.0)
			world_toast.emit("Rasgou roupa: +2 Tecidos Rasgados!")
		"sheet_rope":
			if int(stats.inventory.get("ripped_sheet", 0)) < 2:
				world_toast.emit("Precisa de 2 Tecidos Rasgados!")
				return
			stats.inventory["ripped_sheet"] = int(stats.inventory.get("ripped_sheet", 0)) - 2
			stats.inventory["sheet_rope"] = int(stats.inventory.get("sheet_rope", 0)) + 1
			_spawn_sheet_rope()
			world_toast.emit("Corda de Lençol pendurada na janela!")
		"sterilize":
			if int(stats.inventory.get("bandage", 0)) < 1 or int(stats.inventory.get("alcohol", 0)) < 1:
				world_toast.emit("Precisa de 1 Bandagem + 1 Álcool!")
				return
			stats.inventory["bandage"] = int(stats.inventory["bandage"]) - 1
			stats.inventory["alcohol"] = int(stats.inventory["alcohol"]) - 1
			stats.inventory["sterilized_bandage"] = int(stats.inventory.get("sterilized_bandage", 0)) + 1
			stats.add_xp("medical", 10.0)
			world_toast.emit("Criou Bandagem Esterilizada!")
		"splint":
			if int(stats.inventory.get("branch", 0)) < 1 and int(stats.inventory.get("plank", 0)) < 1:
				world_toast.emit("Precisa de 1 Galho ou Tábua!")
				return
			if int(stats.inventory.get("branch", 0)) > 0:
				stats.inventory["branch"] = int(stats.inventory["branch"]) - 1
			else:
				stats.inventory["plank"] = int(stats.inventory["plank"]) - 1
			stats.inventory["splint"] = int(stats.inventory["splint"]) + 1
			world_toast.emit("Criou Tala Improvisada!")
		"boil_water":
			if int(stats.inventory.get("tainted_water", 0)) <= 0:
				world_toast.emit("Você não tem Água Contaminada para ferver.")
				return
			stats.inventory["tainted_water"] = int(stats.inventory["tainted_water"]) - 1
			stats.inventory["water"] = int(stats.inventory["water"]) + 1
			stats.add_xp("cooking", 8.0)
			world_toast.emit("Ferveu água! Agora está limpa e segura!")
		"rain_collector":
			if int(stats.inventory.get("plank", 0)) < 2:
				world_toast.emit("Precisa de 2 Tábuas!")
				return
			stats.inventory["plank"] = int(stats.inventory["plank"]) - 2
			var bpos := player.global_position + player._facing_dir * 1.35
			var bnode := _spawn_rain_barrel(bpos)
			rain_collectors.append({"pos": bpos, "water": 25.0, "node": bnode})
			stats.add_xp("carpentry", 20.0)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("hammer", -6.0)
			world_toast.emit("Barril Coletor 3D construído!")
		"collect_rain":
			stats.inventory["tainted_water"] = int(stats.inventory.get("tainted_water", 0)) + 1
			world_toast.emit("Coletou Água de Chuva (Contaminada — ferva antes!)")
		"molotov":
			if int(stats.inventory.get("alcohol", 0)) < 1 or int(stats.inventory.get("ripped_sheet", 0)) < 1:
				world_toast.emit("Precisa de 1 Álcool + 1 Tecido Rasgado!")
				return
			stats.inventory["alcohol"] = int(stats.inventory["alcohol"]) - 1
			stats.inventory["ripped_sheet"] = int(stats.inventory["ripped_sheet"]) - 1
			stats.inventory["molotov"] = int(stats.inventory["molotov"]) + 1
			world_toast.emit("Criou Coquetel Molotov!")
		"throw_molotov":
			if int(stats.inventory.get("molotov", 0)) <= 0:
				world_toast.emit("Sem Coquetel Molotov na mochila!")
				return
			stats.inventory["molotov"] = int(stats.inventory["molotov"]) - 1
			var tpos := player.global_position + player._facing_dir * 4.5
			spawn_fire(tpos, 12.0, false)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("glass_break", -4.0)
			broadcast_noise.emit(tpos, 16.0)
			world_toast.emit("MOLOTOV lançado! Fogo espalhando!")
		"campfire":
			spawn_fire(player.global_position + player._facing_dir * 1.85, 32.0, true)
			world_toast.emit("Fogueira 3D acesa! (Ferve água e aquece no frio)")
		"farm":
			crops_stage = (crops_stage + 1) % 4
			if crops_stage == 3:
				stats.inventory["berries"] = int(stats.inventory.get("berries", 0)) + 3
				stats.add_xp("farming", 18.0)
				crops_stage = 0
				world_toast.emit("Colheita pronta! +3 Frutas Frescas!")
			else:
				stats.add_xp("farming", 6.0)
				var st_names := ["Arado", "Plantado", "Regado"]
				world_toast.emit("Horta: %s (use mais vezes até colher)" % st_names[crops_stage])
		"forage":
			stats.add_xp("sneaking", 5.0)
			if randf() < 0.55:
				stats.inventory["branch"] = int(stats.inventory.get("branch", 0)) + 1
				world_toast.emit("Coletou na mata: +1 Galho/Graveto!")
			else:
				stats.inventory["berries"] = int(stats.inventory.get("berries", 0)) + 1
				world_toast.emit("Coletou na mata: +1 Frutas Silvestres!")
		"clean_bleach":
			if int(stats.inventory.get("bleach", 0)) <= 0:
				world_toast.emit("Sem alvejante!")
				return
			stats.inventory["bleach"] = int(stats.inventory["bleach"]) - 1
			world_toast.emit("Sangue e sujeira da base limpos!")
		"curtains":
			curtains_closed = not curtains_closed
			_toggle_visual_curtains(curtains_closed)
			world_toast.emit("Cortinas FECHADAS (zumbis não veem dentro!)" if curtains_closed else "Cortinas ABERTAS")
		"watch_tv":
			stats.add_xp("carpentry", 24.0)
			stats.add_xp("cooking", 18.0)
			stats.boredom = maxf(0.0, stats.boredom - 30.0)
			world_toast.emit("Assistiu Life & Living TV (+Carpintaria, +Culinária)!")
		"safehouse":
			if has_node("/root/PZConfig"):
				var cfg := get_node("/root/PZConfig")
				cfg.safehouse_claimed = true
				cfg.safehouse_owner = str(get_node("/root/NetManager").local_name) if has_node("/root/NetManager") else "Você"
				world_toast.emit("Safehouse reivindicada: Casa Inicial protegida!")
		"bury_corpses":
			var removed := 0
			for z in world_builder.zombies:
				if is_instance_valid(z) and z.visible and z.ai_state == ZomboidZombie.AIState.DEAD and z.global_position.distance_to(player.global_position) < 6.5:
					_spawn_grave_mound(z.global_position)
					z.visible = false
					removed += 1
			world_toast.emit("Enterrou %d cadáver(es) em cova(s)!" % removed if removed > 0 else "Nenhum cadáver morto perto (6.5m).")
		"window_jump":
			_perform_animated_vault()
	stats.stats_changed.emit()


func _perform_animated_vault() -> void:
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("vault", -5.0, 0.12)
	var start := player.global_position
	var end := start + player._facing_dir * 2.15
	end.y = 0.08
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		var p := start.lerp(end, t)
		p.y += sin(t * PI) * 0.92
		player.global_position = p
	, 0.0, 1.0, 0.34)
	if randf() < 0.24:
		stats.take_damage(10.0, "glass", "Pé D.")
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("glass_break", -6.0)
	else:
		world_toast.emit("Pulou a janela / cerca baixa!")


func _spawn_barricade_plank(slot: int) -> void:
	var door_pos := Vector3(-6.34, 0.92 + float((slot - 1) % 4) * 0.34, -3.80)
	var plank := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.22, 1.54)
	plank.mesh = bm
	plank.material_override = PBRMaterials.make_pbr("wood_wall", Vector3(1.0, 1.0, 1.0), 0.55, 0.0, Color(0.84, 0.68, 0.44))
	plank.position = door_pos
	plank.rotation_degrees.x = -7.0 if (slot % 2 == 0) else 8.0
	world_builder.add_child(plank)
	barricade_nodes.append(plank)


func _spawn_sheet_rope() -> void:
	var rope := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 2.35, 0.08)
	rope.mesh = bm
	rope.material_override = PBRMaterials.make_solid(Color(0.88, 0.86, 0.80), 0.92)
	rope.position = Vector3(-8.40, 1.25, -1.22)
	world_builder.add_child(rope)


func _spawn_rain_barrel(pos: Vector3) -> Node3D:
	var root_n := Node3D.new()
	root_n.position = Vector3(pos.x, 0.0, pos.z)
	var cyl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.38
	cm.height = 0.92
	cm.radial_segments = 14
	cyl.mesh = cm
	cyl.position = Vector3(0.0, 0.46, 0.0)
	cyl.material_override = PBRMaterials.make_pbr("wood_wall", Vector3(1.4, 1.0, 1.4), 0.6, 0.0, Color(0.68, 0.54, 0.38))
	root_n.add_child(cyl)
	var water := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.36
	wm.bottom_radius = 0.36
	wm.height = 0.04
	water.mesh = wm
	water.position = Vector3(0.0, 0.86, 0.0)
	water.material_override = PBRMaterials.make_solid(Color(0.24, 0.44, 0.52), 0.16, 0.1)
	root_n.add_child(water)
	world_builder.add_child(root_n)
	return root_n


func _spawn_grave_mound(pos: Vector3) -> void:
	var g := Node3D.new()
	g.position = Vector3(pos.x, 0.0, pos.z)
	var mound := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.85, 0.18, 1.75)
	mound.mesh = bm
	mound.position = Vector3(0.0, 0.08, 0.0)
	mound.material_override = PBRMaterials.make_pbr("farm_dirt", Vector3(1.0, 1.0, 1.0), 0.7, 0.0, Color(0.62, 0.48, 0.34))
	g.add_child(mound)
	# Cruz simples de madeira
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.09, 0.78, 0.07)
	post.mesh = pm
	post.position = Vector3(0.0, 0.42, -0.78)
	post.material_override = PBRMaterials.make_solid(Color(0.46, 0.34, 0.22), 0.88)
	g.add_child(post)
	var bar := MeshInstance3D.new()
	var brm := BoxMesh.new()
	brm.size = Vector3(0.44, 0.08, 0.07)
	bar.mesh = brm
	bar.position = Vector3(0.0, 0.56, -0.78)
	bar.material_override = post.material_override
	g.add_child(bar)
	world_builder.add_child(g)


func _toggle_visual_curtains(closed: bool) -> void:
	if not is_instance_valid(_curtain_node):
		_curtain_node = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.36, 1.38, 0.05)
		_curtain_node.mesh = bm
		_curtain_node.position = Vector3(-7.65, 1.72, -7.62)
		_curtain_node.material_override = PBRMaterials.make_solid(Color(0.76, 0.68, 0.56), 0.94)
		world_builder.add_child(_curtain_node)
	_curtain_node.visible = closed


func spawn_fire(pos: Vector3, life_sec: float, with_logs: bool = false) -> void:
	var fire_node := Node3D.new()
	fire_node.position = Vector3(pos.x, 0.04, pos.z)
	if with_logs:
		var log_mat := PBRMaterials.make_solid(Color(0.28, 0.18, 0.10), 0.92)
		for ang in [0.0, 60.0, 120.0]:
			var l := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.14, 0.12, 0.95)
			l.mesh = lm
			l.position = Vector3(0.0, 0.08, 0.0)
			l.rotation_degrees.y = ang
			l.material_override = log_mat
			fire_node.add_child(l)
	var mesh_i := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.06
	cone.bottom_radius = 0.48
	cone.height = 1.05
	mesh_i.mesh = cone
	mesh_i.position = Vector3(0.0, 0.52, 0.0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.45, 0.08, 0.88)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.42, 0.05)
	fm.emission_energy_multiplier = 2.6
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_i.material_override = fm
	fire_node.add_child(mesh_i)

	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.55, 0.16)
	fl.light_energy = 2.8
	fl.omni_range = 8.5
	fl.position = Vector3(0.0, 0.72, 0.0)
	fire_node.add_child(fl)

	world_builder.add_child(fire_node)
	fires.append({"pos": Vector3(pos.x, 0.0, pos.z), "life": life_sec, "node": fire_node, "light": fl})
