class_name PZSystems
extends Node

# Simulação de Mundo, Base 3D Artística (PZArtModels), Clima, Eventos Meta, Fogo Vivo, Horta e Sobrevivência PZ (v12)!

signal world_toast(msg: String)
signal broadcast_noise(origin: Vector3, radius: float)
signal prop_built_net(kind: String, pos: Vector3, extra: int)

var player: ZomboidPlayer
var stats: SurvivalStats
var world_builder: TestWorldBuilder

# Estado do mundo (#25, #43, #45, #46, #58, #61, #62, #81, #86, #87, #89)
var curtains_closed: bool = false
var barricades: Dictionary = {}             # door_index -> plank_count
var barricade_nodes: Array[Node3D] = []
var fires: Array[Dictionary] = []           # {"pos", "life", "node", "light", "is_campfire"}
var rain_collectors: Array[Dictionary] = [] # {"pos", "water", "node"}
var sheet_ropes: Array[Node3D] = []
var grave_nodes: Array[Node3D] = []
var crop_node: Node3D = null
var crops_stage: int = 0                    # 0=arado, 1=broto, 2=crescendo, 3=maduro
var erosion_pct: float = 0.0
var alarm_timer: float = 0.0
var alarm_pos: Vector3 = Vector3.ZERO
var heli_timer: float = 0.0
var heli_done: bool = false
var _meta_event_timer: float = 55.0
var _thunder_timer: float = 18.0
var _fire_tick: float = 0.0
var _is_storm: bool = false
var _curtain_node: Node3D = null
var _sway_time: float = 0.0


func setup(p: ZomboidPlayer, s: SurvivalStats, wb: TestWorldBuilder) -> void:
	player = p
	stats = s
	world_builder = wb


func step(delta: float, is_raining: bool, is_storm: bool) -> void:
	_is_storm = is_storm
	_sway_time += delta
	erosion_pct = clampf(float(stats.day_count - 1) * 3.5 + (stats.game_minutes / 1440.0) * 3.5, 0.0, 100.0)

	# Balanço suave no vento nas cordas de lençol
	for sr in sheet_ropes:
		if is_instance_valid(sr):
			sr.rotation.z = sin(_sway_time * 1.9 + sr.position.x) * (0.09 if is_storm else 0.035)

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

	# Coletores de chuva enchendo água + nível visual da água subindo dentro do barril (#61, #98)
	if not rain_collectors.is_empty():
		for rc in rain_collectors:
			if is_raining:
				rc["water"] = minf(100.0, float(rc["water"]) + delta * 4.5)
			var bnode: Node3D = rc.get("node", null)
			if is_instance_valid(bnode) and bnode.has_meta("water_mesh"):
				var wm: MeshInstance3D = bnode.get_meta("water_mesh") as MeshInstance3D
				var base_h: float = float(bnode.get_meta("base_h", 0.20))
				if is_instance_valid(wm):
					var fill_t := clampf(float(rc["water"]) / 100.0, 0.05, 1.0)
					wm.position.y = base_h + lerpf(0.36, 0.78, fill_t)

	# Fogo / Fogueira / Molotov: luz cintilante orgânica + aquecimento do sobrevivente + dano em zumbis (#47, #87)
	_fire_tick += delta
	if _fire_tick >= 0.08:
		var dt_f := _fire_tick
		_fire_tick = 0.0
		var alive_fires: Array[Dictionary] = []
		var now_s := Time.get_ticks_msec() * 0.001
		var near_campfire := false
		for f in fires:
			f["life"] = float(f["life"]) - dt_f
			var fl: OmniLight3D = f.get("light", null)
			if is_instance_valid(fl):
				var wave := sin(now_s * 11.5 + float(f["pos"].x)) * 0.42 + sin(now_s * 23.0) * 0.24
				fl.light_energy = clampf(2.7 + wave + randf_range(-0.18, 0.18), 1.6, 3.8)
			var fpos: Vector3 = f["pos"]
			if is_instance_valid(player) and player.global_position.distance_to(fpos) < 3.4:
				near_campfire = true
			for z in world_builder.zombies:
				if is_instance_valid(z) and z.ai_state != ZomboidZombie.AIState.DEAD:
					if z.global_position.distance_to(fpos) < 2.05:
						z.apply_damage(3.6, (z.global_position - fpos).normalized(), false, false)
						if randf() < 0.22:
							z.show_floating_text("FOGO!", Color(1.0, 0.48, 0.12))
			if float(f["life"]) > 0.0:
				alive_fires.append(f)
			elif is_instance_valid(f["node"]):
				(f["node"] as Node).queue_free()
		fires = alive_fires

		# Fogueira aquece e seca o sobrevivente no frio/chuva!
		if near_campfire and is_instance_valid(stats):
			stats.wetness = maxf(0.0, stats.wetness - dt_f * 9.0)
			stats.body_temp = lerpf(stats.body_temp, 37.1, dt_f * 0.25)


func is_near_fire(pos: Vector3, radius: float = 4.5) -> bool:
	for f in fires:
		if pos.distance_to(f["pos"]) <= radius:
			return true
	return false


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
			_spawn_wood_splinters(last.global_position)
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


# Encontra posição limpa sem sobrepor fogueira/barril/cova/varanda
func _find_clear_ground_pos(base_pos: Vector3, min_sep: float = 1.45) -> Vector3:
	var cand := Vector3(base_pos.x, 0.0, base_pos.z)
	for attempt in range(8):
		var blocked := false
		for f in fires:
			if cand.distance_to(f["pos"]) < min_sep:
				blocked = true
				break
		if not blocked:
			for rc in rain_collectors:
				if cand.distance_to(rc["pos"]) < min_sep:
					blocked = true
					break
		if not blocked:
			return cand
		var ang := float(attempt) * 0.92 + 0.5
		cand = Vector3(base_pos.x + cos(ang) * (min_sep + 0.3), 0.0, base_pos.z + sin(ang) * (min_sep + 0.3))
	return cand


# === AÇÕES DE BASE 3D ARTÍSTICA, CRAFTING E SOBREVIVÊNCIA ===
func craft_or_action(action_id: String) -> void:
	match action_id:
		"barricade":
			if int(stats.inventory.get("plank", 0)) < 1 or int(stats.inventory.get("nails", 0)) < 1:
				world_toast.emit("Precisa de 1 Tábua + 1 Pregos!")
				return
			stats.inventory["plank"] = int(stats.inventory["plank"]) - 1
			stats.inventory["nails"] = int(stats.inventory["nails"]) - 1
			# Fecha a porta automaticamente ao pregar barricada para não atravessar a folha aberta!
			if not world_builder.interactive_doors.is_empty():
				var front_door: Dictionary = world_builder.interactive_doors[0]
				if bool(front_door.get("is_open", false)):
					world_builder.toggle_door(front_door)
			var bi := int(barricades.get(0, 0)) + 1
			barricades[0] = bi
			_spawn_barricade_plank(bi)
			prop_built_net.emit("barricade", Vector3(-6.34, 0.0, -3.80), bi)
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
			prop_built_net.emit("sheet_rope", Vector3(-8.40, 2.35, -1.16), 0)
			world_toast.emit("Corda de Lençol com nós pendurada na janela!")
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
			var has_heat := is_near_fire(player.global_position, 5.5) or world_builder.grid_power_on or world_builder.generator_running
			if not has_heat:
				world_toast.emit("Sem calor! Acenda uma Fogueira perto ou ligue o Gerador para ferver!")
				return
			stats.inventory["tainted_water"] = int(stats.inventory["tainted_water"]) - 1
			stats.inventory["water"] = int(stats.inventory["water"]) + 1
			stats.add_xp("cooking", 8.0)
			world_toast.emit("Ferveu água na panela! Agora está limpa e segura!")
		"rain_collector":
			if int(stats.inventory.get("plank", 0)) < 2:
				world_toast.emit("Precisa de 2 Tábuas!")
				return
			stats.inventory["plank"] = int(stats.inventory["plank"]) - 2
			var raw_pos := player.global_position + player._facing_dir * 1.65 + Vector3(0.45, 0.0, 0.35)
			var bpos := _find_clear_ground_pos(raw_pos, 1.45)
			var bnode := _spawn_rain_barrel(bpos)
			rain_collectors.append({"pos": bpos, "water": 38.0, "node": bnode})
			prop_built_net.emit("rain_collector", bpos, 0)
			stats.add_xp("carpentry", 20.0)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("hammer", -6.0)
			world_toast.emit("Barril Coletor artesanal construído!")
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
			spawn_fire(tpos, 14.0, false)
			prop_built_net.emit("molotov", tpos, 0)
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("glass_break", -4.0)
			broadcast_noise.emit(tpos, 16.0)
			world_toast.emit("MOLOTOV lançado! Chamas se espalhando!")
		"campfire":
			var raw_c := player.global_position + player._facing_dir * 2.15 + Vector3(-0.35, 0.0, 0.25)
			var cpos := _find_clear_ground_pos(raw_c, 1.65)
			spawn_fire(cpos, 48.0, true)
			prop_built_net.emit("campfire", cpos, 0)
			world_toast.emit("Fogueira com tripé e panela acesa! Aquece e ferve água.")
		"farm":
			crops_stage = (crops_stage + 1) % 4
			_update_visual_crops(crops_stage)
			prop_built_net.emit("farm", Vector3(-3.0, 0.0, 2.2), crops_stage)
			if crops_stage == 3:
				stats.inventory["berries"] = int(stats.inventory.get("berries", 0)) + 3
				stats.add_xp("farming", 18.0)
				world_toast.emit("Tomates maduros prontos! +3 Vegetais Frescos colhidos!")
			else:
				stats.add_xp("farming", 6.0)
				var st_names := ["Terra Arada", "Brotos Plantados", "Horta Regada (Crescendo)"]
				world_toast.emit("Horta 3D: %s" % st_names[crops_stage])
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
			prop_built_net.emit("curtains", Vector3.ZERO, 1 if curtains_closed else 0)
			world_toast.emit("Cortinas FECHADAS (zumbis não veem dentro!)" if curtains_closed else "Cortinas ABERTAS")
		"watch_tv":
			if not world_builder.grid_power_on and not world_builder.generator_running:
				world_toast.emit("Sem energia elétrica para ligar a TV! (Ligue o Gerador)")
				return
			stats.add_xp("carpentry", 24.0)
			stats.add_xp("cooking", 18.0)
			stats.boredom = maxf(0.0, stats.boredom - 30.0)
			world_toast.emit("Assistiu Life & Living TV (+Carpintaria, +Culinária)!")
		"safehouse":
			if has_node("/root/PZConfig"):
				var cfg := get_node("/root/PZConfig")
				cfg.safehouse_claimed = true
				cfg.safehouse_owner = str(get_node("/root/NetManager").local_name) if has_node("/root/NetManager") else "Você"
				prop_built_net.emit("safehouse", Vector3.ZERO, 1)
				world_toast.emit("Safehouse reivindicada: Casa Inicial protegida!")
		"bury_corpses":
			var removed := 0
			for z in world_builder.zombies:
				if is_instance_valid(z) and z.visible and z.ai_state == ZomboidZombie.AIState.DEAD and z.global_position.distance_to(player.global_position) < 6.5:
					var gpos := _find_clear_ground_pos(z.global_position, 1.35)
					_spawn_grave_mound(gpos)
					prop_built_net.emit("grave", gpos, 0)
					z.visible = false
					removed += 1
			world_toast.emit("Enterrou %d cadáver(es) em cova(s)!" % removed if removed > 0 else "Nenhum cadáver morto perto (6.5m).")
		"window_jump":
			_perform_animated_vault()
	stats.stats_changed.emit()


# Sincronização remota de construções/props recebidas via Multiplayer Co-op!
func apply_remote_build(kind: String, pos: Vector3, extra: int) -> void:
	match kind:
		"barricade":
			barricades[0] = maxi(int(barricades.get(0, 0)), extra)
			_spawn_barricade_plank(extra)
		"campfire":
			spawn_fire(pos, 48.0, true)
		"molotov":
			spawn_fire(pos, 14.0, false)
		"rain_collector":
			var bnode := _spawn_rain_barrel(pos)
			rain_collectors.append({"pos": pos, "water": 38.0, "node": bnode})
		"grave":
			_spawn_grave_mound(pos)
		"sheet_rope":
			_spawn_sheet_rope()
		"curtains":
			curtains_closed = extra == 1
			_toggle_visual_curtains(curtains_closed)
		"farm":
			crops_stage = extra
			_update_visual_crops(crops_stage)
		"safehouse":
			if has_node("/root/PZConfig"):
				get_node("/root/PZConfig").safehouse_claimed = extra == 1


func get_world_snapshot() -> Dictionary:
	var fire_arr: Array = []
	for f in fires:
		fire_arr.append({"x": f["pos"].x, "z": f["pos"].z, "camp": bool(f.get("is_campfire", true))})
	var barrel_arr: Array = []
	for rc in rain_collectors:
		barrel_arr.append({"x": rc["pos"].x, "z": rc["pos"].z, "w": float(rc["water"])})
	return {
		"barricades": int(barricades.get(0, 0)),
		"curtains": curtains_closed,
		"crops": crops_stage,
		"fires": fire_arr,
		"barrels": barrel_arr,
		"safehouse": has_node("/root/PZConfig") and bool(get_node("/root/PZConfig").safehouse_claimed),
	}


func apply_world_snapshot(snap: Dictionary) -> void:
	var bcount := int(snap.get("barricades", 0))
	while int(barricades.get(0, 0)) < bcount:
		var next_b := int(barricades.get(0, 0)) + 1
		barricades[0] = next_b
		_spawn_barricade_plank(next_b)
	if bool(snap.get("curtains", false)) != curtains_closed:
		curtains_closed = bool(snap.get("curtains", false))
		_toggle_visual_curtains(curtains_closed)
	var cs := int(snap.get("crops", 0))
	if cs != crops_stage:
		crops_stage = cs
		_update_visual_crops(crops_stage)
	if bool(snap.get("safehouse", false)) and has_node("/root/PZConfig"):
		get_node("/root/PZConfig").safehouse_claimed = true
	for fd in snap.get("fires", []):
		var fp := Vector3(float(fd["x"]), 0.0, float(fd["z"]))
		if not is_near_fire(fp, 0.8):
			spawn_fire(fp, 40.0, bool(fd.get("camp", true)))
	for bd in snap.get("barrels", []):
		var bp := Vector3(float(bd["x"]), 0.0, float(bd["z"]))
		var exists := false
		for rc in rain_collectors:
			if rc["pos"].distance_to(bp) < 0.8:
				exists = true
				break
		if not exists:
			var bn := _spawn_rain_barrel(bp)
			rain_collectors.append({"pos": bp, "water": float(bd.get("w", 38.0)), "node": bn})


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
	# Chance de tropeço / corte no vidro aumenta se estiver correndo exausto (#4, #95)
	var risk := 0.18 + (0.20 if player.is_sprinting and stats.stamina < 30.0 else 0.0)
	if randf() < risk:
		stats.take_damage(10.0, "glass", "Pé D.")
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("glass_break", -6.0)
	else:
		world_toast.emit("Pulou a janela / cerca baixa!")


func _spawn_barricade_plank(slot: int) -> void:
	var door_pos := Vector3(-6.32, 0.0, -3.80)
	var plank := PZArtModels.create_barricade_plank(door_pos, slot)
	world_builder.add_child(plank)
	barricade_nodes.append(plank)


func _spawn_wood_splinters(pos: Vector3) -> void:
	var wood_mat := PBRMaterials.make_pbr("wood_wall", Vector3.ONE, 0.6, 0.0, Color(0.80, 0.64, 0.42))
	for _i in range(6):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.03, 0.04, 0.24)
		sp.mesh = bm
		sp.material_override = wood_mat
		sp.position = pos
		world_builder.add_child(sp)
		var dest := pos + Vector3(randf_range(-1.1, 1.1), 0.04 - pos.y, randf_range(-1.1, 1.1))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "position", dest, 0.38)
		tw.tween_property(sp, "rotation_degrees", Vector3(randf_range(-180, 180), randf_range(-180, 180), 0.0), 0.38)
		tw.chain().tween_callback(sp.queue_free)


func _spawn_sheet_rope() -> void:
	var rope := PZArtModels.create_sheet_rope(Vector3(-8.40, 2.38, -1.16))
	world_builder.add_child(rope)
	sheet_ropes.append(rope)


func _spawn_rain_barrel(pos: Vector3) -> Node3D:
	var b := PZArtModels.create_rain_barrel(pos)
	world_builder.add_child(b)
	return b


func _spawn_grave_mound(pos: Vector3) -> void:
	var g := PZArtModels.create_grave_mound(pos)
	world_builder.add_child(g)
	grave_nodes.append(g)


func _toggle_visual_curtains(closed: bool) -> void:
	if not is_instance_valid(_curtain_node):
		_curtain_node = PZArtModels.create_pleated_curtain(Vector3(-7.65, 1.72, -7.58))
		world_builder.add_child(_curtain_node)
	_curtain_node.visible = closed


func _update_visual_crops(stage: int) -> void:
	if is_instance_valid(crop_node):
		crop_node.queue_free()
	crop_node = PZArtModels.create_crop_cluster(Vector3(-1.4, 0.04, -3.6), stage)
	world_builder.add_child(crop_node)


func spawn_fire(pos: Vector3, life_sec: float, with_logs: bool = false) -> void:
	var built: Dictionary = PZArtModels.create_campfire(pos, true) if with_logs else PZArtModels.create_molotov_fire(pos)
	var fire_node: Node3D = built["node"]
	var fl: OmniLight3D = built["light"]
	world_builder.add_child(fire_node)
	fires.append({
		"pos": Vector3(pos.x, 0.0, pos.z),
		"life": life_sec,
		"node": fire_node,
		"light": fl,
		"is_campfire": with_logs,
	})
