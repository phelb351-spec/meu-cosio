class_name SurvivalStats
extends Node

signal stats_changed
signal status_message(msg: String)
signal player_died

var health: float = 100.0
var stamina: float = 100.0
var hunger: float = 18.0
var thirst: float = 22.0
var panic: float = 0.0

# Ferimentos estilo Project Zomboid
var bleeding_rate: float = 0.0   # HP/s perdendo por sangramento
var infected: bool = false
var infection_progress: float = 0.0
var kills: int = 0

# Munição da pistola silenciada
var pistol_mag: int = 15
var pistol_max_mag: int = 15
var pistol_reserve: int = 45

var game_minutes: float = 9.0 * 60.0 + 30.0
var day_count: int = 1
var temperature_c: float = 21.4
var is_dead: bool = false

var inventory: Dictionary = {
	"bandage": 3,
	"food": 2,
	"water": 2,
	"fuel": 1,
	"ammo": 45,
}

var _emit_timer: float = 0.0


func update_stats(delta: float, is_sprinting: bool, is_sitting: bool, nearby_zombies: int) -> void:
	if is_dead:
		return

	game_minutes += delta * 1.5
	if game_minutes >= 1440.0:
		game_minutes -= 1440.0
		day_count += 1

	hunger = clampf(hunger + delta * 0.18, 0.0, 100.0)
	thirst = clampf(thirst + delta * 0.25, 0.0, 100.0)

	if is_sprinting:
		stamina = maxf(0.0, stamina - delta * 8.0)
	elif is_sitting:
		stamina = minf(100.0, stamina + delta * 15.0)
	else:
		stamina = minf(100.0, stamina + delta * 4.8)

	if nearby_zombies > 0:
		panic = minf(100.0, panic + delta * (12.0 + float(nearby_zombies) * 8.0))
	else:
		panic = maxf(0.0, panic - delta * 9.0)

	# Sangramento contínuo (Bandagem estanca!)
	if bleeding_rate > 0.01:
		health = maxf(0.0, health - bleeding_rate * delta)

	# Infecção zumbi (lenta e mortal como no PZ!)
	if infected:
		infection_progress = clampf(infection_progress + delta * 0.28, 0.0, 100.0)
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
	stats_changed.emit()


func try_consume_ammo() -> bool:
	if pistol_mag <= 0:
		return false
	pistol_mag -= 1
	stats_changed.emit()
	return true


func reload_pistol() -> int:
	var reserve := int(inventory.get("ammo", pistol_reserve))
	var need := pistol_max_mag - pistol_mag
	if need <= 0 or reserve <= 0:
		return 0
	var take := mini(need, reserve)
	pistol_mag += take
	reserve -= take
	pistol_reserve = reserve
	inventory["ammo"] = reserve
	stats_changed.emit()
	return take


func register_kill() -> void:
	kills += 1
	panic = maxf(0.0, panic - 6.0)
	stats_changed.emit()


func take_damage(amount: float, wound_type: String = "scratch") -> void:
	if is_dead:
		return
	health = maxf(0.0, health - amount)
	panic = minf(100.0, panic + (34.0 if wound_type == "bite" else 22.0))

	match wound_type:
		"bite":
			bleeding_rate = maxf(bleeding_rate, 1.35)
			infected = true
			status_message.emit("MORDIDA! (-%d HP) Sangrando! Use Bandagem!" % int(amount))
		"laceration":
			bleeding_rate = maxf(bleeding_rate, 0.75)
			if randf() < 0.25:
				infected = true
			status_message.emit("LACERAÇÃO! (-%d HP) Sangrando! Use Bandagem!" % int(amount))
		_:
			if randf() < 0.45:
				bleeding_rate = maxf(bleeding_rate, 0.35)
			status_message.emit("Arranhão! (-%d HP) Use Bandagem!" % int(amount))

	if health <= 0.0 and not is_dead:
		is_dead = true
		player_died.emit()
	stats_changed.emit()


func use_item(item_id: String, active_vehicle: ZomboidVehicle = null) -> bool:
	if is_dead:
		return false
	var count: int = int(inventory.get(item_id, 0))
	if count <= 0:
		status_message.emit("Sem %s na mochila!" % item_id)
		return false

	match item_id:
		"bandage":
			if health >= 99.0 and bleeding_rate <= 0.01:
				status_message.emit("Saúde cheia e sem sangramento.")
				return false
			inventory["bandage"] = count - 1
			bleeding_rate = 0.0
			health = minf(100.0, health + 38.0)
			status_message.emit("Bandagem aplicada (+38 HP, sangramento estancado)")
		"food":
			inventory["food"] = count - 1
			hunger = maxf(0.0, hunger - 45.0)
			status_message.emit("Comeu Enlatado (-45 Fome)")
		"water":
			inventory["water"] = count - 1
			thirst = maxf(0.0, thirst - 55.0)
			status_message.emit("Bebeu Água (-55 Sede)")
		"fuel":
			if active_vehicle == null:
				status_message.emit("Aproxime-se ou entre em um carro para abastecer!")
				return false
			inventory["fuel"] = count - 1
			active_vehicle.refuel(45.0)
			status_message.emit("Veículo abastecido (+45% Gasolina)")
		_:
			return false

	stats_changed.emit()
	return true


func add_loot(item_id: String, qty: int, label: String) -> void:
	inventory[item_id] = int(inventory.get(item_id, 0)) + qty
	if item_id == "ammo":
		pistol_reserve = int(inventory["ammo"])
	status_message.emit("Saqueou: +%d %s" % [qty, label])
	stats_changed.emit()


func get_clock_text() -> String:
	var total := int(game_minutes)
	var hh := (total / 60) % 24
	var mm := total % 60
	return "%02d:%02d" % [hh, mm]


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
	if stamina < 65.0:
		list.append({"icon": "CAN", "label": "Cansado", "color": Color(0.78, 0.56, 0.14)})
	if hunger > 35.0:
		list.append({"icon": "FOM", "label": "Fome", "color": Color(0.72, 0.44, 0.16)})
	if thirst > 35.0:
		list.append({"icon": "SED", "label": "Sede", "color": Color(0.20, 0.52, 0.78)})
	if list.is_empty():
		list.append({"icon": "OK", "label": "Bem", "color": Color(0.24, 0.54, 0.28)})
	return list
