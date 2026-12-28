class_name SurvivalStats
extends Node

signal stats_changed
signal status_message(msg: String)

var health: float = 100.0
var stamina: float = 100.0
var hunger: float = 18.0   # 0 = satisfeito, 100 = faminto
var thirst: float = 22.0   # 0 = hidratado, 100 = desidratado
var panic: float = 0.0     # 0 = calmo, 100 = pânico extremo

var game_minutes: float = 9.0 * 60.0 + 30.0 # Começa às 09:30 (estilo Foto 4!)
var day_count: int = 1
var temperature_c: float = 21.4

# Inventário simplificado pronto para toque mobile (Hotbar + Saque)
var inventory: Dictionary = {
	"bandage": 2,
	"food": 2,
	"water": 2,
	"fuel": 1,
}

var _emit_timer: float = 0.0


func update_stats(delta: float, is_sprinting: bool, is_sitting: bool, nearby_zombies: int) -> void:
	# Relógio in-game (1 segundo real = 1.5 minutos no jogo)
	game_minutes += delta * 1.5
	if game_minutes >= 1440.0:
		game_minutes -= 1440.0
		day_count += 1

	# Fome e sede aumentam gradualmente
	hunger = clampf(hunger + delta * 0.22, 0.0, 100.0)
	thirst = clampf(thirst + delta * 0.30, 0.0, 100.0)

	# Stamina / Fadiga (sentar recupera bem mais rápido — mecânica real do Zomboid!)
	if is_sprinting:
		stamina = maxf(0.0, stamina - delta * 8.5)
	elif is_sitting:
		stamina = minf(100.0, stamina + delta * 14.0)
	else:
		stamina = minf(100.0, stamina + delta * 4.5)

	# Pânico sobe quando zumbis chegam perto!
	if nearby_zombies > 0:
		panic = minf(100.0, panic + delta * (12.0 + float(nearby_zombies) * 8.0))
	else:
		panic = maxf(0.0, panic - delta * 9.0)

	_emit_timer += delta
	if _emit_timer >= 0.25:
		_emit_timer = 0.0
		stats_changed.emit()


func consume_swing_stamina() -> void:
	stamina = maxf(0.0, stamina - 6.5)
	stats_changed.emit()


func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)
	panic = minf(100.0, panic + 24.0)
	status_message.emit("Ferido! (-%d HP) Use Bandagem!" % int(amount))
	stats_changed.emit()


func use_item(item_id: String, active_vehicle: ZomboidVehicle = null) -> bool:
	var count: int = int(inventory.get(item_id, 0))
	if count <= 0:
		status_message.emit("Sem %s na mochila!" % item_id)
		return false

	match item_id:
		"bandage":
			if health >= 99.0:
				status_message.emit("Saúde já está cheia.")
				return false
			inventory["bandage"] = count - 1
			health = minf(100.0, health + 35.0)
			status_message.emit("Curativo aplicado (+35 HP)")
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
	status_message.emit("Saqueou: +%d %s" % [qty, label])
	stats_changed.emit()


func get_clock_text() -> String:
	var total := int(game_minutes)
	var hh := (total / 60) % 24
	var mm := total % 60
	return "%02d:%02d" % [hh, mm]


func get_active_moodles() -> Array[Dictionary]:
	# Retorna moodles estilo Project Zomboid (Foto 4: coluna vertical à direita!)
	var list: Array[Dictionary] = []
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
