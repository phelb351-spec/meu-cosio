class_name SurvivalStats
extends Node

signal stats_changed
signal status_message(msg: String)
signal player_died

const BODY_PARTS := [
	"Cabeça", "Pescoço", "Tórax", "Abdômen",
	"Braço E.", "Braço D.", "Mão E.", "Mão D.",
	"Perna E.", "Perna D.", "Pé E.", "Pé D.",
]

const ITEM_META := {
	"bandage": {"name": "Bandagem Limpa", "w": 0.1},
	"dirty_bandage": {"name": "Bandagem Suja", "w": 0.1},
	"ripped_sheet": {"name": "Tecido Rasgado", "w": 0.08},
	"sterilized_bandage": {"name": "Bandagem Estéril", "w": 0.1},
	"alcohol": {"name": "Álcool Desinfetante", "w": 0.4},
	"needle": {"name": "Agulha e Linha", "w": 0.1},
	"splint": {"name": "Tala de Madeira", "w": 0.5},
	"food": {"name": "Enlatado (Fresco)", "w": 0.7},
	"food_stale": {"name": "Comida Velha", "w": 0.7},
	"food_rotten": {"name": "Comida Podre", "w": 0.7},
	"water": {"name": "Água Limpa", "w": 0.6},
	"tainted_water": {"name": "Água Contaminada", "w": 0.6},
	"fuel": {"name": "Galão Gasolina", "w": 2.2},
	"ammo": {"name": "Balas 9mm Soltas", "w": 0.03},
	"mag": {"name": "Pente Extra 9mm", "w": 0.25},
	"plank": {"name": "Tábua de Madeira", "w": 1.2},
	"nails": {"name": "Caixa de Pregos", "w": 0.2},
	"sheet_rope": {"name": "Corda de Lençol", "w": 0.4},
	"bleach": {"name": "Alvejante", "w": 0.8},
	"painkiller": {"name": "Analgésicos", "w": 0.1},
	"vitamins": {"name": "Vitaminas", "w": 0.1},
	"antibiotics": {"name": "Antibióticos", "w": 0.1},
	"cigarettes": {"name": "Cigarros", "w": 0.1},
	"battery": {"name": "Pilha Lanterna", "w": 0.15},
	"molotov": {"name": "Coquetel Molotov", "w": 0.6},
	"vhs_carp": {"name": "VHS Carpintaria", "w": 0.2},
	"mag_gen": {"name": "Revista Geradores", "w": 0.25},
	"branch": {"name": "Galho / Graveto", "w": 0.3},
	"berries": {"name": "Frutas Silvestres", "w": 0.2},
}

# Vitais e necessidades (#26–#35, #82, #96–#98)
var health: float = 100.0
var stamina: float = 100.0
var hunger: float = 16.0
var thirst: float = 20.0
var panic: float = 0.0
var fatigue: float = 12.0        # Sono (#34)
var stress: float = 8.0          # Estresse / Fumante (#31, #75)
var boredom: float = 10.0        # Tédio (#31)
var depression: float = 4.0      # Depressão (#31)
var nausea: float = 0.0          # Náusea / cadáveres / comida podre (#86, #98)
var pain: float = 0.0            # Dor (#31)
var fever: float = 0.0           # Febre (#31)
var soreness: float = 0.0        # Dor muscular pós-exercício (#96)
var wetness: float = 0.0         # Umidade chuva (#33, #44)
var body_temp: float = 36.8      # Temperatura corporal (#33)
var calories: float = 1800.0     # Calorias / peso (#32)
var weight_kg: float = 78.0      # Peso corporal (#32)

# Ferimentos por parte do corpo (#26–#30)
var body_parts: Dictionary = {}
var bleeding_rate: float = 0.0
var infected: bool = false
var infection_progress: float = 0.0
var bacteria_infected: bool = false
var has_cold: bool = false
var know_generator: bool = false

# Combate & armas (#9, #13, #14, #97)
var kills: int = 0
var weapon_durability: float = 100.0
var pistol_mag: int = 15
var pistol_max_mag: int = 15
var pistol_reserve: int = 45
var pistol_jammed: bool = false
var flashlight_battery: float = 100.0

# Tempo & ambiente (#37, #43, #73)
var game_minutes: float = 9.0 * 60.0 + 30.0
var day_count: int = 1
var temperature_c: float = 21.4
var sim_speed: float = 1.0
var is_dead: bool = false
var power_shutoff_done: bool = false
var water_shutoff_done: bool = false

# Habilidades e XP (#54)
var skills: Dictionary = {
	"carpentry": 0, "aiming": 0, "strength": 2, "fitness": 2,
	"medical": 0, "mechanics": 0, "cooking": 0, "farming": 0, "sneaking": 0,
}
var skill_xp: Dictionary = {}
var reading_bonus: float = 1.0

var inventory: Dictionary = {
	"bandage": 3, "ripped_sheet": 2, "alcohol": 1, "needle": 1, "splint": 1,
	"food": 3, "water": 2, "fuel": 1, "ammo": 45, "mag": 1,
	"plank": 4, "nails": 2, "bleach": 1, "painkiller": 1, "vitamins": 1,
	"antibiotics": 1, "cigarettes": 2, "battery": 1, "molotov": 1,
	"vhs_carp": 1, "mag_gen": 1,
}

var _emit_timer: float = 0.0
var _freshness_timer: float = 0.0
var _max_carry_kg: float = 16.0


func _ready() -> void:
	for part in BODY_PARTS:
		body_parts[part] = {"wound": "none", "bandaged": false, "dirty": false, "stitched": false, "glass": false, "splinted": false}
	_apply_profession_and_traits()


func _apply_profession_and_traits() -> void:
	if not has_node("/root/PZConfig"):
		return
	var cfg := get_node("/root/PZConfig")
	var prof_data: Dictionary = cfg.PROFESSIONS.get(cfg.profession, {})
	var sk: Dictionary = prof_data.get("skills", {})
	for k in sk:
		skills[k] = int(skills.get(k, 0)) + int(sk[k])
	if cfg.profession == "Mecânico":
		status_message.emit("Profissão Mecânico: sabe fazer ligação direta (Hotwire)!")
	if cfg.profession == "Médico":
		inventory["sterilized_bandage"] = 2
	if cfg.has_trait("Atlético"):
		skills["fitness"] = int(skills["fitness"]) + 2
	if cfg.has_trait("Mãos Firmes"):
		skills["strength"] = int(skills["strength"]) + 1


func get_carry_weight() -> float:
	var total := 0.0
	for k in inventory:
		var qty := int(inventory[k])
		if qty > 0:
			var w := float(ITEM_META.get(k, {}).get("w", 0.3))
			total += w * float(qty)
	return total


func get_max_carry_weight() -> float:
	return _max_carry_kg + float(skills.get("strength", 0)) * 1.4


func add_xp(skill_name: String, amount: float) -> void:
	var mult := reading_bonus
	if has_node("/root/PZConfig"):
		mult *= float(get_node("/root/PZConfig").sandbox.get("xp_mult", 1.0))
	var cur := float(skill_xp.get(skill_name, 0.0)) + amount * mult
	var lvl := int(skills.get(skill_name, 0))
	var need := 40.0 + float(lvl) * 35.0
	if cur >= need and lvl < 10:
		cur -= need
		skills[skill_name] = lvl + 1
		status_message.emit("SUBIU NÍVEL: %s (%d)!" % [skill_name.capitalize(), lvl + 1])
	skill_xp[skill_name] = cur


func update_stats(
	delta: float,
	is_sprinting: bool,
	is_sitting: bool,
	nearby_zombies: int,
	is_raining: bool = false,
	is_inside: bool = false,
	corpse_nausea: float = 0.0
) -> void:
	if is_dead:
		return
	var dt := delta * sim_speed

	game_minutes += dt * 1.5
	if game_minutes >= 1440.0:
		game_minutes -= 1440.0
		day_count += 1
		if has_node("/root/PZConfig"):
			var cfg := get_node("/root/PZConfig")
			if day_count >= int(cfg.sandbox.get("power_shutoff_day", 3)) and not power_shutoff_done:
				power_shutoff_done = true
				status_message.emit("A ENERGIA ELÉTRICA DA CIDADE CAIU!")
			if day_count >= int(cfg.sandbox.get("water_shutoff_day", 4)) and not water_shutoff_done:
				water_shutoff_done = true
				status_message.emit("A ÁGUA ENANADA PAROU!")

	# Necessidades básicas (#32–#34)
	hunger = clampf(hunger + dt * 0.14, 0.0, 100.0)
	thirst = clampf(thirst + dt * 0.20, 0.0, 100.0)
	fatigue = clampf(fatigue + dt * 0.09, 0.0, 100.0)
	calories = maxf(600.0, calories - dt * (2.6 if is_sprinting else 0.75))
	weight_kg = clampf(weight_kg + ((calories - 1800.0) * 0.00001) * dt, 52.0, 118.0)

	# Umidade & Temperatura corporal (#33, #44)
	if is_raining and not is_inside:
		wetness = minf(100.0, wetness + dt * 6.0)
	else:
		wetness = maxf(0.0, wetness - dt * (4.0 if is_inside else 1.5))
	var env_t := temperature_c + (2.0 if is_inside else 0.0) - wetness * 0.06
	body_temp = lerpf(body_temp, clampf(35.0 + (env_t - 10.0) * 0.12, 34.4, 39.2), dt * 0.04)
	if body_temp < 35.4:
		has_cold = true
		fever = minf(100.0, fever + dt * 0.4)
	else:
		fever = maxf(0.0, fever - dt * 0.35)

	# Estresse, tédio, depressão, dor muscular (#31, #75, #96)
	var is_smoker: bool = has_node("/root/PZConfig") and bool(get_node("/root/PZConfig").has_trait("Fumante"))
	if is_smoker:
		stress = minf(100.0, stress + dt * 0.22)
	elif nearby_zombies == 0:
		stress = maxf(0.0, stress - dt * 0.35)
	if is_inside and nearby_zombies == 0:
		boredom = minf(100.0, boredom + dt * 0.20)
	else:
		boredom = maxf(0.0, boredom - dt * 0.65)
	if boredom > 65.0 or stress > 65.0:
		depression = minf(100.0, depression + dt * 0.18)
	else:
		depression = maxf(0.0, depression - dt * 0.12)
	if soreness > 0.0:
		soreness = maxf(0.0, soreness - dt * 0.30)

	# Náusea por cadáveres apodrecendo (#86)
	if corpse_nausea > 0.01:
		nausea = minf(100.0, nausea + dt * corpse_nausea * 2.5)
	else:
		nausea = maxf(0.0, nausea - dt * 0.9)

	# Stamina / Fadiga
	var stam_mult := 1.25 if (has_node("/root/PZConfig") and get_node("/root/PZConfig").has_trait("Atlético")) else 1.0
	if is_sprinting:
		stamina = maxf(0.0, stamina - delta * (7.2 / stam_mult))
	elif is_sitting:
		stamina = minf(100.0, stamina + delta * 15.5)
	else:
		stamina = minf(100.0, stamina + delta * (5.0 * stam_mult))

	# Pânico (#10, #75)
	var brave_mult := 0.5 if (has_node("/root/PZConfig") and get_node("/root/PZConfig").has_trait("Corajoso")) else 1.0
	if nearby_zombies > 0:
		panic = minf(100.0, panic + delta * (11.0 + float(nearby_zombies) * 7.5) * brave_mult)
	else:
		panic = maxf(0.0, panic - delta * 10.0)

	# Bandagem fica suja com o tempo e gera infecção bacteriana (#29)
	var active_bleed := 0.0
	var active_pain := soreness * 0.45
	var dirty_risk := false
	for p in BODY_PARTS:
		var bp: Dictionary = body_parts[p]
		if bp["wound"] != "none":
			if bp["wound"] == "bite":
				active_pain += 26.0
			elif bp["wound"] == "deep_cut" or bp["wound"] == "fracture":
				active_pain += 22.0
			else:
				active_pain += 12.0
			if not bp["bandaged"]:
				active_bleed += (1.1 if bp["wound"] == "bite" else (0.7 if bp["wound"] == "laceration" or bp["wound"] == "deep_cut" else 0.35))
			elif not bp["dirty"] and randf() < delta * 0.012:
				bp["dirty"] = true
				status_message.emit("Bandagem suja em %s! Troque para evitar infecção." % p)
			if bp["dirty"]:
				dirty_risk = true
	if dirty_risk:
		bacteria_infected = true
	bleeding_rate = active_bleed
	pain = clampf(lerpf(pain, active_pain, delta * 2.0), 0.0, 100.0)

	# Comida apodrece devagar se passar do dia (#51)
	_freshness_timer += dt
	if _freshness_timer >= 95.0:
		_freshness_timer = 0.0
		if int(inventory.get("food", 0)) > 0 and power_shutoff_done and randf() < 0.25:
			inventory["food"] = int(inventory["food"]) - 1
			inventory["food_stale"] = int(inventory.get("food_stale", 0)) + 1

	# Dano por sangramento, febre ou infecção Knox (#28)
	if bleeding_rate > 0.01:
		health = maxf(0.0, health - bleeding_rate * delta)
	if bacteria_infected:
		fever = minf(100.0, fever + delta * 0.45)
	if nausea > 70.0:
		health = maxf(0.0, health - delta * 0.45)
	if infected:
		infection_progress = clampf(infection_progress + delta * 0.24, 0.0, 100.0)
		if infection_progress > 45.0:
			health = maxf(0.0, health - delta * 0.65)

	if health <= 0.0 and not is_dead:
		is_dead = true
		player_died.emit()

	_emit_timer += delta
	if _emit_timer >= 0.25:
		_emit_timer = 0.0
		stats_changed.emit()


func consume_swing_stamina(cost: float = 6.5) -> void:
	stamina = maxf(0.0, stamina - cost)
	weapon_durability = maxf(0.0, weapon_durability - 1.2)
	if weapon_durability <= 0.0:
		weapon_durability = 100.0
		status_message.emit("Sua arma rachou! Você pegou uma reserva improvisada.")
	stats_changed.emit()


func get_combat_damage_mult() -> float:
	var m := 1.0
	if stamina < 30.0:
		m *= 0.62
	if fatigue > 70.0:
		m *= 0.72
	if panic > 65.0:
		m *= 0.85
	if soreness > 50.0:
		m *= 0.82
	if has_node("/root/PZConfig") and get_node("/root/PZConfig").has_trait("Mãos Firmes"):
		m *= 1.20
	m += float(skills.get("strength", 0)) * 0.04
	return m


func drain_flashlight_battery(delta: float, active: bool) -> bool:
	if not active:
		return true
	flashlight_battery = maxf(0.0, flashlight_battery - delta * 0.75)
	if flashlight_battery <= 0.0:
		status_message.emit("Pilha da lanterna acabou! Use uma Pilha na Mochila.")
		return false
	return true


func try_consume_ammo() -> bool:
	if pistol_jammed:
		status_message.emit("Arma TRAVADA! Toque em REC [R] para destravar!")
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("jam_click")
		return false
	if pistol_mag <= 0:
		return false
	if randf() < 0.045:
		pistol_jammed = true
		status_message.emit("ARMA TRAVOU (Jam)! Toque em REC [R] para destravar!")
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("jam_click")
		return false
	pistol_mag -= 1
	add_xp("aiming", 5.0)
	stats_changed.emit()
	return true


func reload_pistol() -> int:
	if pistol_jammed:
		pistol_jammed = false
		status_message.emit("Arma destravada (rack)!")
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("reload")
		return 1
	var reserve := int(inventory.get("ammo", pistol_reserve))
	var need := pistol_max_mag - pistol_mag
	if need <= 0 or reserve <= 0:
		return 0
	var take := mini(need, reserve)
	pistol_mag += take
	reserve -= take
	pistol_reserve = reserve
	inventory["ammo"] = reserve
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("reload")
	stats_changed.emit()
	return take


func register_kill() -> void:
	kills += 1
	panic = maxf(0.0, panic - 6.0)
	boredom = maxf(0.0, boredom - 8.0)
	add_xp("strength", 3.0)
	stats_changed.emit()


func take_damage(amount: float, wound_type: String = "scratch", specific_part: String = "") -> void:
	if is_dead:
		return
	var part: String = specific_part if not specific_part.is_empty() else str(BODY_PARTS[randi() % BODY_PARTS.size()])
	health = maxf(0.0, health - amount)
	panic = minf(100.0, panic + (34.0 if wound_type == "bite" else 20.0))

	var bp: Dictionary = body_parts.get(part, {"wound": "none", "bandaged": false, "dirty": false, "stitched": false, "glass": false, "splinted": false})
	bp["wound"] = wound_type
	bp["bandaged"] = false
	bp["dirty"] = false
	if wound_type == "glass":
		bp["glass"] = true
	body_parts[part] = bp

	var inf_mode := "bite_only"
	if has_node("/root/PZConfig"):
		inf_mode = str(get_node("/root/PZConfig").sandbox.get("infection_mode", "bite_only"))

	match wound_type:
		"bite":
			if inf_mode != "none":
				infected = true
			status_message.emit("MORDIDA em %s! (-%d HP) Sangrando!" % [part, int(amount)])
		"laceration":
			if inf_mode == "all_wounds" and randf() < 0.25:
				infected = true
			status_message.emit("LACERAÇÃO em %s! (-%d HP)" % [part, int(amount)])
		"deep_cut", "glass":
			status_message.emit("CORTE/VIDRO em %s! (-%d HP) Costure ou limpe!" % [part, int(amount)])
		"fracture":
			status_message.emit("FRATURA em %s! Coloque uma Tala!" % part)
		_:
			if inf_mode == "all_wounds" and randf() < 0.07:
				infected = true
			status_message.emit("Arranhão em %s! (-%d HP)" % [part, int(amount)])

	if health <= 0.0 and not is_dead:
		is_dead = true
		player_died.emit()
	stats_changed.emit()


func treat_part(part: String, method: String) -> bool:
	if not body_parts.has(part):
		return false
	var bp: Dictionary = body_parts[part]
	match method:
		"bandage":
			var key := "sterilized_bandage" if int(inventory.get("sterilized_bandage", 0)) > 0 else ("bandage" if int(inventory.get("bandage", 0)) > 0 else ("ripped_sheet" if int(inventory.get("ripped_sheet", 0)) > 0 else ""))
			if key.is_empty():
				status_message.emit("Sem bandagem ou tecido rasgado!")
				return false
			inventory[key] = int(inventory[key]) - 1
			if bp["bandaged"]:
				inventory["dirty_bandage"] = int(inventory.get("dirty_bandage", 0)) + 1
			bp["bandaged"] = true
			bp["dirty"] = false
			if key == "sterilized_bandage":
				bacteria_infected = false
			health = minf(100.0, health + 18.0)
			add_xp("medical", 8.0)
			status_message.emit("Curativo aplicado em %s!" % part)
		"disinfect":
			if int(inventory.get("alcohol", 0)) <= 0:
				status_message.emit("Sem álcool desinfetante!")
				return false
			inventory["alcohol"] = int(inventory["alcohol"]) - 1
			bacteria_infected = false
			fever = maxf(0.0, fever - 20.0)
			add_xp("medical", 6.0)
			status_message.emit("%s desinfetado!" % part)
		"stitch":
			if int(inventory.get("needle", 0)) <= 0:
				status_message.emit("Precisa de Agulha e Linha!")
				return false
			bp["stitched"] = true
			bp["glass"] = false
			bp["wound"] = "none"
			bp["bandaged"] = true
			health = minf(100.0, health + 22.0)
			add_xp("medical", 12.0)
			status_message.emit("Corte costurado em %s!" % part)
		"splint":
			if int(inventory.get("splint", 0)) <= 0:
				status_message.emit("Sem tala! Crie uma em CRIAR.")
				return false
			inventory["splint"] = int(inventory["splint"]) - 1
			bp["splinted"] = true
			bp["wound"] = "none"
			add_xp("medical", 10.0)
			status_message.emit("Tala colocada em %s!" % part)
	stats_changed.emit()
	return true


func do_exercise(kind: String) -> void:
	if stamina < 25.0:
		status_message.emit("Cansado demais para exercitar agora!")
		return
	stamina = maxf(0.0, stamina - 22.0)
	soreness = minf(100.0, soreness + 28.0)
	boredom = maxf(0.0, boredom - 18.0)
	if kind == "pushups":
		add_xp("strength", 22.0)
		status_message.emit("Flexões feitas! (+Força, dor muscular amanhã)")
	else:
		add_xp("fitness", 22.0)
		status_message.emit("%s feitos! (+Fitness)" % ("Agachamentos" if kind == "squats" else "Abdominais"))
	stats_changed.emit()


func sleep_rest() -> void:
	var bad_dream := stress > 55.0 or panic > 40.0
	game_minutes += 240.0
	if game_minutes >= 1440.0:
		game_minutes -= 1440.0
		day_count += 1
	fatigue = maxf(0.0, fatigue - 65.0)
	stamina = 100.0
	health = minf(100.0, health + 12.0)
	if bad_dream:
		panic = minf(100.0, panic + 45.0)
		stress = minf(100.0, stress + 18.0)
		status_message.emit("Pesadelo! Acordou em pânico depois de 4h de sono!")
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("jumpscare", -10.0)
	else:
		status_message.emit("Dormiu 4 horas. Fadiga recuperada!")
	stats_changed.emit()


func use_item(item_id: String, active_vehicle: ZomboidVehicle = null) -> bool:
	if is_dead:
		return false
	var count: int = int(inventory.get(item_id, 0))
	if count <= 0:
		status_message.emit("Sem %s na mochila!" % item_id)
		return false

	match item_id:
		"bandage", "sterilized_bandage", "ripped_sheet":
			for p in BODY_PARTS:
				if body_parts[p]["wound"] != "none" and not body_parts[p]["bandaged"]:
					return treat_part(p, "bandage")
			if health >= 99.0 and bleeding_rate <= 0.01:
				status_message.emit("Sem ferimentos abertos para enfaixar.")
				return false
			inventory[item_id] = count - 1
			health = minf(100.0, health + 32.0)
			if item_id == "sterilized_bandage":
				bacteria_infected = false
			status_message.emit("Bandagem aplicada (+32 HP)")
		"food":
			inventory["food"] = count - 1
			hunger = maxf(0.0, hunger - 45.0)
			calories = minf(3400.0, calories + 520.0)
			add_xp("cooking", 3.0)
			status_message.emit("Comeu Enlatado (-45 Fome)")
		"food_stale":
			inventory["food_stale"] = count - 1
			hunger = maxf(0.0, hunger - 28.0)
			depression = minf(100.0, depression + 10.0)
			status_message.emit("Comeu comida velha (-28 Fome)")
		"food_rotten":
			inventory["food_rotten"] = count - 1
			hunger = maxf(0.0, hunger - 18.0)
			nausea = minf(100.0, nausea + 48.0)
			status_message.emit("Comida podre! Enjoo forte!")
		"berries":
			inventory["berries"] = count - 1
			hunger = maxf(0.0, hunger - 15.0)
			thirst = maxf(0.0, thirst - 10.0)
			status_message.emit("Comeu frutas silvestres!")
		"water":
			inventory["water"] = count - 1
			thirst = maxf(0.0, thirst - 55.0)
			status_message.emit("Bebeu água limpa (-55 Sede)")
		"tainted_water":
			inventory["tainted_water"] = count - 1
			thirst = maxf(0.0, thirst - 42.0)
			nausea = minf(100.0, nausea + 52.0)
			status_message.emit("Água contaminada! Ferva no fogão antes!")
		"painkiller":
			inventory["painkiller"] = count - 1
			pain = maxf(0.0, pain - 45.0)
			status_message.emit("Analgésico tomado (-Dor)")
		"vitamins":
			inventory["vitamins"] = count - 1
			fatigue = maxf(0.0, fatigue - 25.0)
			stamina = minf(100.0, stamina + 30.0)
			status_message.emit("Vitaminas tomadas (+Energia)")
		"antibiotics":
			inventory["antibiotics"] = count - 1
			bacteria_infected = false
			fever = maxf(0.0, fever - 45.0)
			has_cold = false
			status_message.emit("Antibióticos tomados (infecção bacteriana curada)")
		"cigarettes":
			inventory["cigarettes"] = count - 1
			stress = maxf(0.0, stress - 45.0)
			depression = maxf(0.0, depression - 12.0)
			status_message.emit("Fumou um cigarro (-Estresse)")
		"battery":
			inventory["battery"] = count - 1
			flashlight_battery = 100.0
			status_message.emit("Pilha nova na lanterna (100%)!")
		"vhs_carp":
			inventory["vhs_carp"] = count - 1
			reading_bonus = 2.0
			add_xp("carpentry", 45.0)
			boredom = maxf(0.0, boredom - 25.0)
			status_message.emit("Assistiu VHS Carpintaria! (+XP e bônus 2x)")
		"mag_gen":
			inventory["mag_gen"] = count - 1
			know_generator = true
			status_message.emit("Aprendeu: Como Usar Geradores!")
		"fuel":
			if active_vehicle == null:
				status_message.emit("Entre ou chegue perto de um carro para abastecer!")
				return false
			inventory["fuel"] = count - 1
			active_vehicle.refuel(45.0)
			status_message.emit("Veículo abastecido (+45% Gasolina)")
		_:
			status_message.emit("Use '%s' na aba CRIAR/BASE ou perto de um objeto!" % ITEM_META.get(item_id, {}).get("name", item_id))
			return false

	stats_changed.emit()
	return true


func add_loot(item_id: String, qty: int, label: String) -> void:
	inventory[item_id] = int(inventory.get(item_id, 0)) + qty
	if item_id == "ammo":
		pistol_reserve = int(inventory["ammo"])
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("loot")
	status_message.emit("Saqueou: +%d %s" % [qty, label])
	stats_changed.emit()


func get_clock_text() -> String:
	var total := int(game_minutes)
	return "%02d:%02d" % [(total / 60) % 24, total % 60]


func get_active_moodles() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if bleeding_rate > 0.01:
		list.append({"icon": "SNG", "label": "Sangrando", "color": Color(0.84, 0.10, 0.10)})
	if infected:
		list.append({"icon": "INF", "label": "Infectado", "color": Color(0.56, 0.18, 0.56)})
	if health < 80.0:
		list.append({"icon": "HP", "label": "Ferido", "color": Color(0.76, 0.16, 0.16)})
	if panic > 25.0:
		list.append({"icon": "!", "label": "Pânico", "color": Color(0.82, 0.22, 0.20)})
	if pain > 30.0:
		list.append({"icon": "DOR", "label": "Dor", "color": Color(0.78, 0.28, 0.14)})
	if nausea > 35.0:
		list.append({"icon": "ENJ", "label": "Náusea", "color": Color(0.42, 0.62, 0.20)})
	if fatigue > 55.0:
		list.append({"icon": "SON", "label": "Sono", "color": Color(0.32, 0.36, 0.62)})
	if stress > 50.0:
		list.append({"icon": "STR", "label": "Estresse", "color": Color(0.72, 0.36, 0.18)})
	if wetness > 50.0:
		list.append({"icon": "MOL", "label": "Molhado", "color": Color(0.24, 0.54, 0.78)})
	if stamina < 65.0:
		list.append({"icon": "CAN", "label": "Cansado", "color": Color(0.78, 0.56, 0.14)})
	if hunger > 35.0:
		list.append({"icon": "FOM", "label": "Fome", "color": Color(0.72, 0.44, 0.16)})
	if thirst > 35.0:
		list.append({"icon": "SED", "label": "Sede", "color": Color(0.20, 0.52, 0.78)})
	if list.is_empty():
		list.append({"icon": "OK", "label": "Bem", "color": Color(0.24, 0.54, 0.28)})
	return list
