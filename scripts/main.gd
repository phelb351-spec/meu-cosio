extends Node3D

@onready var world_builder: TestWorldBuilder = $TestWorld
@onready var player: ZomboidPlayer = $Player
@onready var camera_rig: ZomboidCamera = $ZomboidCamera
@onready var touch_controls: CanvasLayer = $TouchControls
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var survival_stats: SurvivalStats = $SurvivalStats
@onready var vision_rect: ColorRect = $VisionLayer/VisionRect

enum WeatherMode {
	MORNING_OVERCAST,
	GOLDEN_DUSK,
	RAINY_NIGHT_FOG,
	BLACKOUT_NIGHT,
}

var _weather_mode: int = WeatherMode.MORNING_OVERCAST
var _active_vehicle: ZomboidVehicle = null
var _nearby_vehicle: ZomboidVehicle = null
var _nearby_loot: Dictionary = {}
var _nearby_door: Dictionary = {}
var _near_light_switch: bool = false
var _near_generator: bool = false

var _mobile_joy: Vector2 = Vector2.ZERO
var _mobile_gas: bool = false
var _mobile_brake: bool = false
var _sprint_noise_timer: float = 0.0
var _gen_noise_timer: float = 0.0
var _pause_layer: CanvasLayer = null
var _pause_open: bool = false


func _ready() -> void:
	get_tree().paused = false
	if bool(get_tree().get_meta("spawn_outside", false)):
		player.global_position = Vector3(-4.6, 0.14, -3.8)
	camera_rig.follow_target = player
	camera_rig.global_position = player.global_position + Vector3(0.0, 0.9, 0.0)
	player.set_camera_rig(camera_rig)

	# Conectar sinais do jogador e sobrevivência
	player.state_updated.connect(touch_controls.set_state_text)
	player.attack_performed.connect(_on_player_attack_performed)
	survival_stats.stats_changed.connect(_on_stats_changed)
	survival_stats.status_message.connect(touch_controls.show_toast)

	# Conectar veículos e zumbis do mundo
	for car in world_builder.vehicles:
		car.noise_emitted.connect(_broadcast_noise)
		car.vehicle_impact.connect(func(f: float) -> void: camera_rig.add_shake(0.18 * f))

	for z in world_builder.zombies:
		z.target_player = player
		z.attacked_player.connect(_on_zombie_attacked_player)

	# Conectar UI / HUD mobile estilo Project Zomboid
	touch_controls.move_vector_changed.connect(_on_virtual_move)
	touch_controls.attack_pressed.connect(player.request_attack)
	touch_controls.shove_pressed.connect(player.request_shove)
	touch_controls.aim_toggled.connect(player.set_virtual_aim)
	touch_controls.sprint_toggled.connect(player.set_virtual_sprint)
	touch_controls.crouch_toggled.connect(_on_crouch_toggled)
	touch_controls.sit_pressed.connect(player.toggle_sit)
	touch_controls.interact_pressed.connect(_handle_interact)
	touch_controls.hotbar_item_pressed.connect(_on_hotbar_item)

	touch_controls.drive_gas_changed.connect(func(p: bool) -> void: _mobile_gas = p)
	touch_controls.drive_brake_changed.connect(func(p: bool) -> void: _mobile_brake = p)
	touch_controls.drive_headlights_pressed.connect(_toggle_vehicle_headlights)
	touch_controls.drive_horn_pressed.connect(_honk_vehicle_horn)
	touch_controls.drive_exit_pressed.connect(_exit_vehicle)

	touch_controls.zoom_delta_requested.connect(camera_rig.zoom_by)
	touch_controls.closeup_toggled.connect(_on_closeup_toggled)
	touch_controls.outfit_cycle_requested.connect(_on_outfit_cycle)
	touch_controls.weapon_cycle_requested.connect(_on_weapon_cycle)
	touch_controls.weather_toggle_requested.connect(_on_weather_toggle)
	touch_controls.flashlight_toggled.connect(_on_flashlight_toggled)
	touch_controls.menu_pressed.connect(_toggle_pause_menu)

	_build_pause_menu()

	var initial_weather := int(get_tree().get_meta("start_weather", WeatherMode.MORNING_OVERCAST)) % 4
	set_weather_mode(initial_weather)
	_on_stats_changed()
	if bool(get_tree().get_meta("spawn_outside", false)):
		touch_controls.show_toast("Dia 1 — Rua Suburbana. Explore, entre nos carros com [E] ou entre na casa!")
	else:
		touch_controls.show_toast("Dia 1 — Casa Inicial. Saia pela porta aberta à direita (capacho) ou use [E]!")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_toggle_pause_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if _pause_open:
		return
	if event.is_action_pressed("interact"):
		_handle_interact()
	elif event.is_action_pressed("flashlight") and _active_vehicle == null:
		_on_flashlight_toggled()
	elif event.is_action_pressed("headlights") and _active_vehicle != null:
		_toggle_vehicle_headlights()
	elif event.is_action_pressed("horn") and _active_vehicle != null:
		_honk_vehicle_horn()


func _build_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseMenuLayer"
	_pause_layer.layer = 20
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_layer.visible = false
	add_child(_pause_layer)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.025, 0.02, 0.72)
	_pause_layer.add_child(dimmer)

	var center_box := CenterContainer.new()
	center_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center_box)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.09, 0.08, 0.96)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.68, 0.20, 0.16, 0.92)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", sb)
	center_box.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSADO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	vbox.add_child(title)

	var btn_resume := _make_pause_btn("CONTINUAR", true)
	btn_resume.pressed.connect(_toggle_pause_menu)
	vbox.add_child(btn_resume)

	var btn_outside := _make_pause_btn("IR PARA A RUA (SAIR DA CASA)", false)
	btn_outside.pressed.connect(func() -> void:
		if _active_vehicle != null:
			_exit_vehicle()
		player.global_position = Vector3(-4.6, 0.14, -3.8)
		player.velocity = Vector3.ZERO
		camera_rig.global_position = player.global_position + Vector3(0.0, 0.9, 0.0)
		_toggle_pause_menu()
		touch_controls.show_toast("Você saiu para a varanda / rua!")
	)
	vbox.add_child(btn_outside)

	var btn_restart := _make_pause_btn("REINICIAR PARTIDA", false)
	btn_restart.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	vbox.add_child(btn_restart)

	var btn_main := _make_pause_btn("VOLTAR AO MENU PRINCIPAL", false)
	btn_main.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
	vbox.add_child(btn_main)

	var btn_quit := _make_pause_btn("SAIR DO JOGO", false)
	btn_quit.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().quit()
	)
	vbox.add_child(btn_quit)


func _make_pause_btn(text_lbl: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = text_lbl
	btn.custom_minimum_size = Vector2(0, 46)
	btn.add_theme_font_size_override("font_size", 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.56, 0.14, 0.12, 0.96) if primary else Color(0.14, 0.16, 0.14, 0.94)
	sb.border_width_left = 3
	sb.border_color = Color(0.95, 0.42, 0.32) if primary else Color(0.45, 0.50, 0.42)
	sb.corner_radius_top_left = 5
	sb.corner_radius_top_right = 5
	sb.corner_radius_bottom_right = 5
	sb.corner_radius_bottom_left = 5
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.70, 0.18, 0.15, 1.0) if primary else Color(0.22, 0.25, 0.22, 0.98)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
	return btn


func _toggle_pause_menu() -> void:
	_pause_open = not _pause_open
	if is_instance_valid(_pause_layer):
		_pause_layer.visible = _pause_open
	get_tree().paused = _pause_open


func _physics_process(delta: float) -> void:
	if _active_vehicle != null:
		_step_driving(delta)
	else:
		_update_proximity_interactions()
		if player.is_sprinting:
			_sprint_noise_timer += delta
			if _sprint_noise_timer >= 0.7:
				_sprint_noise_timer = 0.0
				_broadcast_noise(player.global_position, 12.0)

	var focus_pos := _active_vehicle.global_position if _active_vehicle != null else player.global_position
	world_builder.update_dynamic_effects(focus_pos, delta)

	# Gerador portátil ligado faz barulho e atrai zumbis (igual ao Project Zomboid!)
	if world_builder.generator_running:
		_gen_noise_timer += delta
		if _gen_noise_timer >= 2.2:
			_gen_noise_timer = 0.0
			_broadcast_noise(world_builder.generator_pos, 18.0)

	var nearby_z := 0
	var z_positions: Array[Vector3] = []
	for z in world_builder.zombies:
		if is_instance_valid(z) and z.ai_state != ZomboidZombie.AIState.DEAD:
			z_positions.append(z.global_position)
			if z.global_position.distance_to(focus_pos) < 8.5:
				nearby_z += 1

	var v_positions: Array[Vector3] = []
	for c in world_builder.vehicles:
		if is_instance_valid(c):
			v_positions.append(c.global_position)

	var look_dir := _active_vehicle.get_forward_dir() if _active_vehicle != null else player._facing_dir
	touch_controls.update_minimap(focus_pos, look_dir, v_positions, z_positions)

	survival_stats.update_stats(
		delta,
		player.is_sprinting and _active_vehicle == null,
		player.is_sitting and _active_vehicle == null,
		nearby_z
	)

	_update_vision_cone(focus_pos)


func _step_driving(delta: float) -> void:
	var kb := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var steer := kb.x
	if absf(_mobile_joy.x) > absf(steer):
		steer = _mobile_joy.x

	var throttle := -kb.y
	if _mobile_gas:
		throttle = 1.0
	elif _mobile_brake:
		throttle = -1.0
	elif absf(_mobile_joy.y) > 0.25 and absf(throttle) < 0.1:
		throttle = -_mobile_joy.y

	var handbrake := Input.is_action_pressed("shove")
	_active_vehicle.drive_step(delta, throttle, steer, handbrake)
	player.global_position = _active_vehicle.global_position

	var fwd := _active_vehicle.get_forward_dir()
	var pan_strength := clampf(absf(_active_vehicle.current_speed) / 6.0, 0.35, 1.5)
	camera_rig.set_aim_look_ahead(fwd * pan_strength, true)

	if absf(_active_vehicle.current_speed) > 2.2:
		for z in world_builder.zombies:
			if not is_instance_valid(z) or z.ai_state == ZomboidZombie.AIState.DEAD:
				continue
			if z.global_position.distance_to(_active_vehicle.global_position) < 2.25:
				var knock := (z.global_position - _active_vehicle.global_position).normalized()
				z.apply_damage(absf(_active_vehicle.current_speed) * 14.0, knock, true)
				camera_rig.add_shake(0.14)

	touch_controls.update_car_dashboard(
		_active_vehicle.get_display_name(),
		_active_vehicle.get_speed_kmh(),
		_active_vehicle.fuel,
		_active_vehicle.headlights_on
	)


func _update_proximity_interactions() -> void:
	_nearby_vehicle = null
	_nearby_loot = {}
	_nearby_door = {}
	_near_light_switch = false
	_near_generator = false

	var best_car_d := 3.1
	for car in world_builder.vehicles:
		if not is_instance_valid(car):
			continue
		var d := player.global_position.distance_to(car.global_position)
		if d < best_car_d:
			best_car_d = d
			_nearby_vehicle = car

	if _nearby_vehicle != null:
		touch_controls.set_context_prompt("[E] ENTRAR: %s" % _nearby_vehicle.get_display_name())
		return

	if player.global_position.distance_to(world_builder.generator_pos) < 2.2:
		_near_generator = true
		var gverb := "DESLIGAR" if world_builder.generator_running else "LIGAR"
		touch_controls.set_context_prompt("[E] %s: Gerador Portátil" % gverb)
		return

	var best_loot_d := 2.4
	for crate in world_builder.loot_crates:
		if crate["looted"]:
			continue
		var d := player.global_position.distance_to(crate["pos"])
		if d < best_loot_d:
			best_loot_d = d
			_nearby_loot = crate

	if not _nearby_loot.is_empty():
		touch_controls.set_context_prompt("[E] SAQUEAR: %s" % _nearby_loot["label"])
		return

	if player.global_position.distance_to(world_builder.light_switch_pos) < 1.9:
		_near_light_switch = true
		var lverb := "APAGAR" if world_builder.house_switch_on else "ACENDER"
		touch_controls.set_context_prompt("[E] %s LUZ DA CASA" % lverb)
		return

	for door in world_builder.interactive_doors:
		if player.global_position.distance_to(door["pos"]) < 2.1:
			_nearby_door = door
			var verb := "FECHAR" if door["is_open"] else "ABRIR"
			touch_controls.set_context_prompt("[E] %s: %s" % [verb, door["label"]])
			return

	touch_controls.set_context_prompt("")


func _handle_interact() -> void:
	if _active_vehicle != null:
		_exit_vehicle()
		return
	if _nearby_vehicle != null:
		_enter_vehicle(_nearby_vehicle)
		return
	if _near_generator:
		var running := world_builder.toggle_generator()
		touch_controls.show_toast("Gerador LIGADO! Energia da casa restaurada (faz barulho!)" if running else "Gerador desligado")
		return
	if not _nearby_loot.is_empty() and not _nearby_loot["looted"]:
		_nearby_loot["looted"] = true
		survival_stats.add_loot(_nearby_loot["item"], _nearby_loot["qty"], _nearby_loot["item_name"])
		touch_controls.set_context_prompt("")
		return
	if _near_light_switch:
		var sw := world_builder.toggle_house_light_switch()
		if not world_builder.grid_power_on and not world_builder.generator_running:
			touch_controls.show_toast("Clique seco... Sem energia elétrica! (Ligue o Gerador lá fora)")
		else:
			touch_controls.show_toast("Luzes da casa acesas" if sw else "Luzes da casa apagadas")
		return
	if not _nearby_door.is_empty():
		var opened := world_builder.toggle_door(_nearby_door)
		touch_controls.show_toast("Porta aberta" if opened else "Porta fechada")


func _enter_vehicle(car: ZomboidVehicle) -> void:
	_active_vehicle = car
	car.set_occupied(true)
	player.visible = false
	player.set_physics_process(false)
	player.collision_layer = 0
	player.collision_mask = 0
	camera_rig.follow_target = car
	camera_rig.is_closeup = false
	camera_rig.target_zoom = 14.8
	touch_controls.set_driving_mode(true)
	touch_controls.set_state_text("DIRIGINDO")
	touch_controls.show_toast("Entrou em: %s (L = Farol, H = Buzina)" % car.get_display_name())


func _exit_vehicle() -> void:
	if _active_vehicle == null:
		return
	var exit_pos := _active_vehicle.get_exit_position()
	_active_vehicle.set_occupied(false)
	_active_vehicle = null
	_mobile_gas = false
	_mobile_brake = false

	player.global_position = exit_pos
	player.visible = true
	player.set_physics_process(true)
	player.collision_layer = 2
	player.collision_mask = 1 | 4
	camera_rig.follow_target = player
	camera_rig.set_aim_look_ahead(Vector3.ZERO, false)
	camera_rig.target_zoom = camera_rig.default_zoom
	touch_controls.set_driving_mode(false)
	touch_controls.show_toast("Saiu do veículo")


func _toggle_vehicle_headlights() -> void:
	if _active_vehicle == null:
		return
	var on := _active_vehicle.toggle_headlights()
	touch_controls.show_toast("Faróis ligados" if on else "Faróis desligados")


func _honk_vehicle_horn() -> void:
	if _active_vehicle == null:
		return
	_active_vehicle.honk_horn()
	camera_rig.add_shake(0.06)
	touch_controls.show_toast("Buzinou! (Atraindo zumbis próximos)")


func _on_virtual_move(vec: Vector2) -> void:
	_mobile_joy = vec
	if _active_vehicle == null:
		player.set_virtual_move(vec)


func _on_hotbar_item(item_id: String) -> void:
	var target_car := _active_vehicle if _active_vehicle != null else _nearby_vehicle
	survival_stats.use_item(item_id, target_car)


func _on_stats_changed() -> void:
	touch_controls.update_survival_ui(survival_stats)


func _on_zombie_attacked_player(dmg: float) -> void:
	if _active_vehicle != null:
		return
	survival_stats.take_damage(dmg)
	camera_rig.add_shake(0.16)


func _broadcast_noise(origin: Vector3, radius: float) -> void:
	for z in world_builder.zombies:
		if is_instance_valid(z):
			z.hear_noise(origin, radius)


func _update_vision_cone(world_pos: Vector3) -> void:
	if not is_instance_valid(vision_rect) or not is_instance_valid(camera_rig):
		return
	var mat := vision_rect.material as ShaderMaterial
	if mat == null:
		return

	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return

	var cam := camera_rig.camera
	var p_screen := cam.unproject_position(world_pos + Vector3(0.0, 0.9, 0.0))
	var fwd_world := _active_vehicle.get_forward_dir() if _active_vehicle != null else player._facing_dir
	var ahead_screen := cam.unproject_position(world_pos + Vector3(0.0, 0.9, 0.0) + fwd_world * 3.0)

	var p_uv := p_screen / vp_size
	var f_dir := (ahead_screen - p_screen).normalized()
	if f_dir.length_squared() < 0.01:
		f_dir = Vector2(0.7, 0.7).normalized()

	var has_beam := (_active_vehicle != null and _active_vehicle.headlights_on) or (_active_vehicle == null and player.flashlight_on)
	var inside_lit := (
		_active_vehicle == null
		and world_builder.is_player_inside_house(world_pos)
		and (world_builder.grid_power_on or world_builder.generator_running)
		and world_builder.house_switch_on
	)

	var v_str := 0.20
	var v_dist := 0.80
	var hear_r := 0.16
	var mist_d := 0.0
	var flash_b := 0.0

	match _weather_mode:
		WeatherMode.MORNING_OVERCAST:
			v_str = 0.20
			v_dist = 0.82
			mist_d = 0.0
		WeatherMode.GOLDEN_DUSK:
			v_str = 0.24 if not inside_lit else 0.44
			v_dist = 0.88
			hear_r = 0.22 if inside_lit else 0.18
			mist_d = 0.02
		WeatherMode.RAINY_NIGHT_FOG:
			v_str = 0.90 if inside_lit else (0.58 if has_beam else 0.68)
			v_dist = 0.96 if has_beam else (0.53 if inside_lit else 0.68)
			hear_r = 0.34 if inside_lit else 0.14
			mist_d = 0.20 if not inside_lit else 0.01
			flash_b = 0.95 if has_beam else 0.0
		WeatherMode.BLACKOUT_NIGHT:
			# APAGÃO TOTAL ("SEM LUZ"): breu quase absoluto fora do alcance imediato ou do facho da lanterna!
			v_str = 0.78 if inside_lit else 0.88
			v_dist = 0.56 if inside_lit else (0.62 if has_beam else 0.30)
			hear_r = 0.26 if inside_lit else 0.16
			mist_d = 0.05
			flash_b = 1.0 if has_beam else 0.0

	mat.set_shader_parameter("player_uv", p_uv)
	mat.set_shader_parameter("facing_dir", f_dir)
	mat.set_shader_parameter("aspect", vp_size.x / vp_size.y)
	mat.set_shader_parameter("vision_strength", v_str)
	mat.set_shader_parameter("view_distance", v_dist)
	mat.set_shader_parameter("hearing_radius", hear_r)
	mat.set_shader_parameter("mist_density", mist_d)
	mat.set_shader_parameter("flashlight_boost", flash_b)


func _on_flashlight_toggled() -> void:
	var on := player.toggle_flashlight()
	touch_controls.set_flashlight_label(on)
	touch_controls.show_toast("Lanterna ligada" if on else "Lanterna desligada")


func _on_crouch_toggled(active: bool) -> void:
	player.is_crouching = active
	if active:
		player.is_sitting = false


func _on_closeup_toggled() -> void:
	var is_close := camera_rig.toggle_closeup()
	touch_controls.set_closeup_label(is_close)


func _on_outfit_cycle() -> void:
	var name_text := player.character_model.cycle_outfit()
	touch_controls.set_outfit_label(name_text)


func _on_weapon_cycle() -> void:
	var name_text := player.character_model.cycle_weapon()
	touch_controls.set_weapon_label(name_text)


func _on_weather_toggle() -> void:
	var next_mode := (_weather_mode + 1) % 4
	set_weather_mode(next_mode)


func set_weather_mode(mode: int) -> void:
	_weather_mode = mode
	var env := world_env.environment
	match mode:
		WeatherMode.MORNING_OVERCAST:
			# 09:30 / 14:40 Dia Nublado Limpo (EXATO 89zxyi.png!)
			survival_stats.game_minutes = 14.0 * 60.0 + 40.0
			survival_stats.temperature_c = 25.8
			sun_light.light_color = Color(0.96, 0.95, 0.92)
			sun_light.light_energy = 0.50
			sun_light.shadow_opacity = 0.24
			if env:
				env.background_color = Color(0.18, 0.20, 0.17)
				env.ambient_light_color = Color(0.74, 0.74, 0.71)
				env.ambient_light_energy = 0.56
				env.adjustment_saturation = 0.92
				env.adjustment_contrast = 1.06
			world_builder.apply_atmosphere_lighting(false, false, true)
			touch_controls.set_weather_text("Dia")
			touch_controls.show_toast("Clima: Dia Nublado (14:40)")

		WeatherMode.GOLDEN_DUSK:
			# 18:00 Fim de Tarde Natural Dessaturado de Kentucky (EXATO ndfhdb.jpg — ZERO filtro laranja artificial!)
			survival_stats.game_minutes = 18.0 * 60.0
			survival_stats.temperature_c = 26.1
			sun_light.light_color = Color(0.90, 0.87, 0.80)
			sun_light.light_energy = 0.56
			sun_light.shadow_opacity = 0.26
			if env:
				env.background_color = Color(0.14, 0.16, 0.12)
				env.ambient_light_color = Color(0.66, 0.65, 0.58)
				env.ambient_light_energy = 0.64
				env.adjustment_saturation = 0.90
				env.adjustment_contrast = 1.04
			world_builder.apply_atmosphere_lighting(false, true, true)
			touch_controls.set_weather_text("18:00")
			touch_controls.show_toast("Clima: Fim de Tarde (18:00)")

		WeatherMode.RAINY_NIGHT_FOG:
			# 22:15 Noite Chuvosa Escura (fora no breu, dentro luz quente — EXATO jqahrr.jpg!)
			survival_stats.game_minutes = 22.0 * 60.0 + 15.0
			survival_stats.temperature_c = 14.8
			sun_light.light_color = Color(0.24, 0.30, 0.48)
			sun_light.light_energy = 0.08
			sun_light.shadow_opacity = 0.10
			if env:
				env.background_color = Color(0.012, 0.015, 0.025)
				env.ambient_light_color = Color(0.08, 0.11, 0.18)
				env.ambient_light_energy = 0.18
				env.adjustment_saturation = 0.88
				env.adjustment_contrast = 1.08
			world_builder.apply_atmosphere_lighting(true, true, true)
			touch_controls.set_weather_text("Chuva")
			touch_controls.show_toast("Clima: Noite Chuvosa (22:15)")

		WeatherMode.BLACKOUT_NIGHT:
			# 23:45 APAGÃO / SEM LUZ (Rede elétrica morta! Só Lanterna, Faróis, Fogueira ou Gerador!)
			survival_stats.game_minutes = 23.0 * 60.0 + 45.0
			survival_stats.temperature_c = 11.2
			sun_light.light_color = Color(0.14, 0.18, 0.28)
			sun_light.light_energy = 0.05
			sun_light.shadow_opacity = 0.08
			if env:
				env.background_color = Color(0.008, 0.010, 0.016)
				env.ambient_light_color = Color(0.07, 0.09, 0.14)
				env.ambient_light_energy = 0.15
				env.adjustment_saturation = 0.80
				env.adjustment_contrast = 1.10
			world_builder.apply_atmosphere_lighting(true, true, false)
			touch_controls.set_weather_text("Apagão")
			touch_controls.show_toast("APAGÃO! A energia da cidade caiu — use a Lanterna (T) ou ligue o Gerador!")

	if is_instance_valid(player):
		player.set_dark_aura(mode == WeatherMode.RAINY_NIGHT_FOG or mode == WeatherMode.BLACKOUT_NIGHT)
	_on_stats_changed()


func _on_player_attack_performed(
	origin: Vector3,
	forward_dir: Vector3,
	attack_range: float,
	force: float,
	is_shove: bool
) -> void:
	survival_stats.consume_swing_stamina()
	_broadcast_noise(origin, 7.0)

	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	var hit_any := false

	for dummy in world_builder.dummies:
		if not is_instance_valid(dummy):
			continue
		var to_d := dummy.global_position - origin
		to_d.y = 0.0
		var dist := to_d.length()
		if dist <= attack_range and dist > 0.01 and fwd.dot(to_d / dist) >= 0.42:
			dummy.apply_hit(to_d / dist, force * (1.2 if is_shove else 1.0))
			hit_any = true

	for z in world_builder.zombies:
		if not is_instance_valid(z) or z.ai_state == ZomboidZombie.AIState.DEAD:
			continue
		var to_z := z.global_position - origin
		to_z.y = 0.0
		var dist := to_z.length()
		if dist <= attack_range + 0.25 and dist > 0.01 and fwd.dot(to_z / dist) >= 0.35:
			var dmg := 14.0 if is_shove else (42.0 * force)
			z.apply_damage(dmg, to_z / dist, is_shove or force > 1.3)
			hit_any = true

	if hit_any:
		camera_rig.add_shake(0.12 if not is_shove else 0.09)
