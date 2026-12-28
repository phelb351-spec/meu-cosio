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
var _pause_net_label: Label = null
var _death_layer: CanvasLayer = null
var _targeted_zombie: ZomboidZombie = null
var _remote_players: Dictionary = {}   # peer_id -> {"root", "model", "anim", "label", "target_pos", "target_yaw", "last_state"}
var _net_send_timer: float = 0.0
var _zombie_sync_timer: float = 0.0
var _hitstop_timer: float = 0.0
var pz_systems: PZSystems = null
var pz_panels: PZPanels = null
var _speed_modes: Array[float] = [1.0, 2.0, 3.0]
var _speed_idx: int = 0
var _nearby_corpse: ZomboidZombie = null
var _door_bash_timer: float = 0.0
var _vehicle_sync_timer: float = 0.0
var _blood_splatters: Array[MeshInstance3D] = []


func _ready() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if bool(get_tree().get_meta("spawn_outside", false)):
		player.global_position = Vector3(-4.6, 0.14, -3.8)
	camera_rig.follow_target = player
	camera_rig.global_position = player.global_position + Vector3(0.0, 0.9, 0.0)
	player.set_camera_rig(camera_rig)

	# Conectar sinais do jogador e sobrevivência
	player.state_updated.connect(touch_controls.set_state_text)
	player.attack_performed.connect(_on_player_attack_performed)
	player.firearm_fired.connect(_on_firearm_fired)
	player.reload_requested.connect(_on_reload_requested)
	player.shout_requested.connect(_on_shout_requested)
	player.animator.footstep_triggered.connect(_on_player_footstep)
	survival_stats.stats_changed.connect(_on_stats_changed)
	survival_stats.status_message.connect(touch_controls.show_toast)
	survival_stats.player_died.connect(_on_player_died)

	# Sistemas PZ de mundo, base 3D artística, clima, eventos meta, fogo e horta
	pz_systems = PZSystems.new()
	pz_systems.name = "PZSystems"
	add_child(pz_systems)
	pz_systems.setup(player, survival_stats, world_builder)
	pz_systems.world_toast.connect(touch_controls.show_toast)
	pz_systems.broadcast_noise.connect(_broadcast_noise)
	pz_systems.prop_built_net.connect(func(kind: String, pos: Vector3, extra: int) -> void:
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").send_prop_built(kind, pos, extra)
	)

	# Conectar veículos e zumbis do mundo
	for ci in range(world_builder.vehicles.size()):
		var car: ZomboidVehicle = world_builder.vehicles[ci]
		car.net_id = ci
		car.noise_emitted.connect(_broadcast_noise)
		car.vehicle_impact.connect(func(f: float) -> void:
			camera_rig.add_shake(0.18 * f)
			if f > 0.65:
				survival_stats.take_damage(10.0 * f, "fracture", "Tórax")
		)

	# Spawn do próprio cadáver anterior (#79)!
	if has_node("/root/PZConfig"):
		var cfg := get_node("/root/PZConfig")
		if not cfg.previous_corpse.is_empty() and not bool(cfg.previous_corpse.get("spawned", false)):
			cfg.previous_corpse["spawned"] = true
			var rev := ZomboidZombie.new()
			rev.name = "PreviousSurvivorZombie"
			rev.position = cfg.previous_corpse["pos"]
			rev.is_previous_player_corpse = true
			world_builder.add_child(rev)
			world_builder.zombies.append(rev)
			touch_controls.show_toast("Seu sobrevivente anterior (%s) vagueia por aí..." % str(cfg.previous_corpse.get("name", "Você")))

	for zi in range(world_builder.zombies.size()):
		var z: ZomboidZombie = world_builder.zombies[zi]
		z.net_id = zi
		z.target_player = player
		z.all_zombies_ref = world_builder.zombies
		z.attacked_player_wound.connect(_on_zombie_attacked_wound)
		z.alerted_nearby.connect(_broadcast_noise)
		z.jumpscare_triggered.connect(func() -> void:
			if has_node("/root/PZAudio"):
				get_node("/root/PZAudio").play_sfx("jumpscare", -6.0, 0.04)
		)
		z.died.connect(_on_zombie_died)
		if has_node("/root/NetManager"):
			var nm_z := get_node("/root/NetManager")
			z.network_puppet = nm_z.is_online and not nm_z.is_host

	# Caixa de munição perto da garagem
	world_builder.loot_crates.append({
		"pos": Vector3(-6.2, 0.0, -7.8),
		"label": "Caixa de Munição 9mm",
		"item": "ammo",
		"qty": 30,
		"item_name": "Balas 9mm",
		"looted": false,
	})

	# Painel unificado PZ v12 (Diagramas Corpo/Carro + Mochila + Criar/Base + Mapa + Rede/Rádio)
	pz_panels = PZPanels.new()
	pz_panels.name = "PZPanels"
	add_child(pz_panels)
	pz_panels.setup(
		survival_stats,
		pz_systems,
		player,
		func() -> ZomboidVehicle:
			return _active_vehicle if _active_vehicle != null else _nearby_vehicle,
		func() -> Dictionary:
			return _collect_radar_data()
	)
	pz_panels.chat_sent.connect(func(mode: String, msg: String) -> void:
		if mode != "Rádio":
			var r := 6.0 if mode == "Sussurrar" else (26.0 if mode == "Gritar" else 13.0)
			_broadcast_noise(player.global_position, r)
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").send_chat(mode, msg, player.global_position)
		_spawn_floating_speech(player.global_position + Vector3(0.0, 2.2, 0.0), msg, Color(0.78, 0.94, 0.98) if mode == "Rádio" else Color(0.98, 0.94, 0.72))
		touch_controls.show_toast("[%s] %s" % [mode, msg])
	)

	# Conectar UI / HUD mobile estilo Project Zomboid
	touch_controls.move_vector_changed.connect(_on_virtual_move)
	touch_controls.attack_pressed.connect(player.request_attack)
	touch_controls.shove_pressed.connect(player.request_shove)
	touch_controls.aim_toggled.connect(player.set_virtual_aim)
	touch_controls.sprint_toggled.connect(player.set_virtual_sprint)
	touch_controls.crouch_toggled.connect(_on_crouch_toggled)
	touch_controls.sit_pressed.connect(player.toggle_sit)
	touch_controls.vault_pressed.connect(func() -> void:
		if is_instance_valid(pz_systems) and _active_vehicle == null:
			pz_systems.craft_or_action("window_jump")
	)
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
	touch_controls.reload_pressed.connect(player.request_reload)
	touch_controls.shout_pressed.connect(player.request_shout)
	touch_controls.panel_requested.connect(func() -> void: pz_panels.toggle_open())
	touch_controls.speed_cycle_requested.connect(_on_speed_cycle)
	touch_controls.mute_toggled.connect(_on_mute_toggled)

	_connect_network_signals()
	_build_pause_menu()
	_build_death_screen()

	var initial_weather := int(get_tree().get_meta("start_weather", WeatherMode.MORNING_OVERCAST)) % 4
	set_weather_mode(initial_weather)
	_on_stats_changed()
	if has_node("/root/NetManager") and get_node("/root/NetManager").is_online:
		var nm_now := get_node("/root/NetManager")
		touch_controls.update_coop_badge(true, nm_now.get_connection_summary())
		touch_controls.show_toast("Co-op ativo: %s" % nm_now.get_connection_summary())
	else:
		touch_controls.show_toast("v12 ativo! Fogueira viva, props 3D, diagramas Corpo/Carro e Co-op LAN!")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_toggle_pause_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if is_instance_valid(pz_panels) and pz_panels.visible:
			pz_panels.visible = false
		else:
			_toggle_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		if is_instance_valid(pz_panels):
			pz_panels.toggle_open()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		if is_instance_valid(pz_systems) and _active_vehicle == null:
			pz_systems.craft_or_action("window_jump")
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

	_pause_net_label = Label.new()
	_pause_net_label.text = "OFFLINE (Single-Player)"
	_pause_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_net_label.add_theme_font_size_override("font_size", 13)
	_pause_net_label.add_theme_color_override("font_color", Color(0.70, 0.86, 0.64))
	vbox.add_child(_pause_net_label)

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
	if _pause_open and is_instance_valid(_pause_net_label) and has_node("/root/NetManager"):
		_pause_net_label.text = get_node("/root/NetManager").get_connection_summary()
	get_tree().paused = _pause_open


func _physics_process(delta: float) -> void:
	if _hitstop_timer > 0.0:
		_hitstop_timer -= delta / maxf(Engine.time_scale, 0.05)
		if _hitstop_timer <= 0.0:
			Engine.time_scale = 1.0

	if _active_vehicle != null:
		_step_driving(delta)
	else:
		_update_proximity_interactions()
		_update_combat_target_highlight()
		if player.is_sprinting:
			_sprint_noise_timer += delta
			if _sprint_noise_timer >= 0.7:
				_sprint_noise_timer = 0.0
				_broadcast_noise(player.global_position, 13.0)

	var focus_pos := _active_vehicle.global_position if _active_vehicle != null else player.global_position
	world_builder.update_dynamic_effects(focus_pos, delta)

	# Gerador portátil ligado faz barulho e atrai zumbis (igual ao Project Zomboid!)
	if world_builder.generator_running:
		_gen_noise_timer += delta
		if _gen_noise_timer >= 2.2:
			_gen_noise_timer = 0.0
			_broadcast_noise(world_builder.generator_pos, 18.0)

	# Atualizar candidatos de alvo dos zumbis (multiplayer!)
	var all_players: Array[Node3D] = []
	if not survival_stats.is_dead and _active_vehicle == null:
		all_players.append(player)
	for rp_id in _remote_players:
		var rp: Dictionary = _remote_players[rp_id]
		if is_instance_valid(rp["root"]):
			all_players.append(rp["root"])

	var nearby_z := 0
	var z_positions: Array[Vector3] = []
	for z in world_builder.zombies:
		if is_instance_valid(z) and z.ai_state != ZomboidZombie.AIState.DEAD:
			z.target_candidates = all_players
			z_positions.append(z.global_position)
			if z.global_position.distance_to(focus_pos) < 8.5:
				nearby_z += 1

	var v_positions: Array[Vector3] = []
	for c in world_builder.vehicles:
		if is_instance_valid(c):
			v_positions.append(c.global_position)

	var tm_list: Array[Dictionary] = []
	for pid in _remote_players:
		var rp_m: Dictionary = _remote_players[pid]
		if is_instance_valid(rp_m["root"]):
			tm_list.append({
				"pos": (rp_m["root"] as Node3D).global_position,
				"name": str((rp_m["last_state"] as Dictionary).get("name", "Amigo")),
			})

	var look_dir := _active_vehicle.get_forward_dir() if _active_vehicle != null else player._facing_dir
	touch_controls.update_minimap(focus_pos, look_dir, v_positions, z_positions, tm_list)

	var is_raining := _weather_mode == WeatherMode.RAINY_NIGHT_FOG or _weather_mode == WeatherMode.BLACKOUT_NIGHT
	var is_inside := _active_vehicle == null and world_builder.is_player_inside_house(focus_pos)
	if has_node("/root/PZAudio"):
		var pza := get_node("/root/PZAudio")
		pza.set_rain_active(is_raining, is_inside)
		pza.set_tension_level(clampf(float(nearby_z) / 3.0, 0.0, 1.0))

	if player.flashlight_on and _active_vehicle == null:
		if not survival_stats.drain_flashlight_battery(delta, true):
			player.toggle_flashlight()
			touch_controls.set_flashlight_label(false)

	var corpse_n := 0.0
	if is_instance_valid(pz_systems):
		pz_systems.step(delta, is_raining, _weather_mode == WeatherMode.RAINY_NIGHT_FOG)
		corpse_n = pz_systems.get_corpse_nausea_at(focus_pos)
		_door_bash_timer += delta
		if _door_bash_timer >= 2.2:
			_door_bash_timer = 0.0
			for di in range(world_builder.interactive_doors.size()):
				var dr: Dictionary = world_builder.interactive_doors[di]
				if bool(dr["is_open"]):
					continue
				for z in world_builder.zombies:
					if is_instance_valid(z) and z.ai_state == ZomboidZombie.AIState.CHASE and z.global_position.distance_to(dr["pos"]) < 1.95:
						if has_node("/root/PZAudio"):
							get_node("/root/PZAudio").play_sfx("door_bash", -5.0, 0.12)
						camera_rig.add_shake(0.05)
						if not pz_systems.damage_barricade(di):
							world_builder.toggle_door(dr)
							if has_node("/root/PZAudio"):
								get_node("/root/PZAudio").play_sfx("door_break", -4.0)
							touch_controls.show_toast("A PORTA FOI ARROMBADA!")
						break

	survival_stats.update_stats(
		delta,
		player.is_sprinting and _active_vehicle == null,
		player.is_sitting and _active_vehicle == null,
		nearby_z,
		is_raining,
		is_inside,
		corpse_n
	)

	_update_vision_cone(focus_pos)
	_step_network(delta)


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
	_nearby_corpse = null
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
		var k_tag := "" if (_nearby_vehicle.has_key or _nearby_vehicle.hotwired) else " [SEM CHAVE]"
		touch_controls.set_context_prompt("[E] ENTRAR: %s%s" % [_nearby_vehicle.get_display_name(), k_tag])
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

	# Saquear cadáveres de zumbis (#23)!
	var best_corpse_d := 1.9
	for z in world_builder.zombies:
		if is_instance_valid(z) and z.visible and z.ai_state == ZomboidZombie.AIState.DEAD and not z.corpse_looted:
			var dc := player.global_position.distance_to(z.global_position)
			if dc < best_corpse_d:
				best_corpse_d = dc
				_nearby_corpse = z
	if _nearby_corpse != null:
		touch_controls.set_context_prompt("[E] SAQUEAR CADÁVER (Zumbi)")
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
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").send_world_action("generator", 0)
		touch_controls.show_toast("Gerador LIGADO! Energia restaurada (faz barulho!)" if running else "Gerador desligado")
		return
	if not _nearby_loot.is_empty() and not _nearby_loot["looted"]:
		_nearby_loot["looted"] = true
		survival_stats.add_loot(_nearby_loot["item"], _nearby_loot["qty"], _nearby_loot["item_name"])
		touch_controls.set_context_prompt("")
		return
	if _nearby_corpse != null and not _nearby_corpse.corpse_looted:
		var loot := _nearby_corpse.roll_corpse_loot()
		survival_stats.add_loot(str(loot["item"]), int(loot["qty"]), str(loot["name"]))
		touch_controls.set_context_prompt("")
		return
	if _near_light_switch:
		var sw := world_builder.toggle_house_light_switch()
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").send_world_action("light_switch", 0)
		if not world_builder.grid_power_on and not world_builder.generator_running:
			touch_controls.show_toast("Clique seco... Sem energia elétrica! (Ligue o Gerador lá fora)")
		else:
			touch_controls.show_toast("Luzes da casa acesas" if sw else "Luzes da casa apagadas")
		return
	if not _nearby_door.is_empty():
		var d_idx := world_builder.interactive_doors.find(_nearby_door)
		var opened := world_builder.toggle_door(_nearby_door)
		if d_idx >= 0 and has_node("/root/NetManager"):
			get_node("/root/NetManager").send_world_action("door", d_idx)
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("door", -6.0, 0.08)
		_broadcast_noise(player.global_position, 5.5)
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
	if not car.has_key and not car.hotwired:
		touch_controls.show_toast("SEM CHAVE! Abra SOBREV. > CARRO para Ligação Direta (Hotwire)!")
	else:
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
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("horn", -5.0, 0.04)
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
	_refresh_weapon_ammo_hud()


func _on_weather_toggle() -> void:
	var next_mode := (_weather_mode + 1) % 4
	set_weather_mode(next_mode)
	if has_node("/root/NetManager"):
		get_node("/root/NetManager").send_weather_change(next_mode)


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


func _update_combat_target_highlight() -> void:
	var best: ZomboidZombie = null
	var best_d := 9999.0
	var st := player.get_weapon_stats()
	var max_r := float(st["reach"]) + (0.6 if not bool(st["firearm"]) else 0.0)
	var fwd := Vector3(player._facing_dir.x, 0.0, player._facing_dir.z).normalized()

	for z in world_builder.zombies:
		if not is_instance_valid(z) or z.ai_state == ZomboidZombie.AIState.DEAD:
			continue
		var to_z := z.global_position - player.global_position
		to_z.y = 0.0
		var dist := to_z.length()
		if dist > max_r or dist < 0.05:
			continue
		var dir_ok := true
		if not z.is_downed() or dist > 1.55:
			dir_ok = fwd.dot(to_z / dist) >= (0.65 if bool(st["firearm"]) else 0.05)
		if (dir_ok or dist < 1.9) and dist < best_d:
			best_d = dist
			best = z

	if _targeted_zombie != best:
		if is_instance_valid(_targeted_zombie):
			_targeted_zombie.set_targeted(false, false)
		_targeted_zombie = best
	player.auto_aim_target = _targeted_zombie
	if is_instance_valid(_targeted_zombie):
		_targeted_zombie.set_targeted(true, _targeted_zombie.is_downed() and best_d <= 1.65)


func _on_player_attack_performed(
	origin: Vector3,
	forward_dir: Vector3,
	attack_range: float,
	force: float,
	is_shove: bool
) -> void:
	var st := player.get_weapon_stats()
	survival_stats.consume_swing_stamina(4.5 if is_shove else float(st["stamina"]))
	_broadcast_noise(origin, 5.0 if is_shove else float(st["noise"]))

	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	var hit_any := false
	var got_crit_or_kill := false
	var hits := 0
	var max_hits := 1 if is_shove else int(st["max_hits"])
	if has_node("/root/PZConfig") and not bool(get_node("/root/PZConfig").sandbox.get("multi_hit", true)):
		max_hits = 1
	var dmg_mult := survival_stats.get_combat_damage_mult()

	for dummy in world_builder.dummies:
		if not is_instance_valid(dummy):
			continue
		var to_d := dummy.global_position - origin
		to_d.y = 0.0
		var dist := to_d.length()
		if dist <= attack_range and dist > 0.01 and fwd.dot(to_d / dist) >= 0.35:
			dummy.apply_hit(to_d / dist, force * (1.2 if is_shove else 1.0))
			hit_any = true

	# Ordena por proximidade para multi-hit natural do Project Zomboid
	var candidates: Array[ZomboidZombie] = []
	for z in world_builder.zombies:
		if not is_instance_valid(z) or z.ai_state == ZomboidZombie.AIState.DEAD:
			continue
		var to_z := z.global_position - origin
		to_z.y = 0.0
		var dist := to_z.length()
		var arc_ok := (dist < 1.55 and z.is_downed()) or (dist > 0.01 and fwd.dot(to_z / dist) >= (0.28 if is_shove else float(st["arc"])))
		if dist <= attack_range + 0.30 and arc_ok:
			candidates.append(z)
	candidates.sort_custom(func(a: ZomboidZombie, b: ZomboidZombie) -> bool:
		return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin)
	)

	for z in candidates:
		if hits >= max_hits:
			break
		hits += 1
		var to_z := (z.global_position - origin)
		to_z.y = 0.0
		var knock_dir := to_z.normalized() if to_z.length_squared() > 0.001 else fwd
		var downed := z.is_downed()
		var backstab := not downed and fwd.dot(z.get_facing_dir()) > 0.35
		var is_crit := downed or backstab or (not is_shove and randf() < 0.22)

		var dmg := 12.0 if is_shove else float(st["dmg"])
		var label_txt := ""
		var label_col := Color(1.0, 0.92, 0.72)

		if downed:
			# PISÃO / EXECUÇÃO NO CHÃO estilo Project Zomboid!
			dmg = (48.0 if is_shove else float(st["dmg"]) * 2.15)
			label_txt = "PISÃO! -%d" % int(dmg)
			label_col = Color(1.0, 0.28, 0.20)
		elif backstab and not is_shove:
			dmg *= 1.85
			label_txt = "FURTIVO! -%d" % int(dmg)
			label_col = Color(1.0, 0.56, 0.16)
		elif is_crit:
			dmg *= 1.55
			label_txt = "CRIT! -%d" % int(dmg)
			label_col = Color(1.0, 0.38, 0.24)
		else:
			label_txt = "-%d" % int(dmg) if not is_shove else "EMPURRO!"

		dmg *= dmg_mult
		var do_knock := is_shove or (not downed and randf() < float(st["knock_chance"]))
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("stomp" if downed else ("shove" if is_shove else "melee_hit"), -3.0, 0.10)
		if has_node("/root/NetManager") and get_node("/root/NetManager").is_online and not get_node("/root/NetManager").is_host:
			get_node("/root/NetManager").send_zombie_hit(z.net_id, dmg, knock_dir, do_knock, is_crit)
			z.show_floating_text(label_txt, label_col)
		else:
			var killed := z.apply_damage(dmg, knock_dir, do_knock, is_crit)
			z.show_floating_text("MORTO!" if killed else label_txt, label_col)
			if killed:
				got_crit_or_kill = true

		_spawn_blood_burst(z.global_position + Vector3(0.0, 0.45 if downed else 1.25, 0.0), knock_dir)
		hit_any = true
		if is_crit:
			got_crit_or_kill = true

	if hit_any:
		camera_rig.add_shake(0.18 if got_crit_or_kill else (0.11 if not is_shove else 0.08))
		if got_crit_or_kill:
			_trigger_hitstop(0.032)


func _on_firearm_fired(origin: Vector3, forward_dir: Vector3) -> void:
	if not survival_stats.try_consume_ammo():
		touch_controls.show_toast("Sem munição no pente! Toque em REC [R] para recarregar.")
		return
	var st := player.get_weapon_stats()
	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	player.trigger_muzzle_flash()
	player.animator.trigger_swing()
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("gunshot_sup", -3.0, 0.06)
	camera_rig.add_shake(0.09)
	_broadcast_noise(origin, float(st["noise"]))

	var start_pos := origin + Vector3(0.0, 1.22, 0.0) + fwd * 0.55
	var end_pos := start_pos + fwd * float(st["reach"])
	var best_z: ZomboidZombie = null
	var best_t := float(st["reach"])

	# Mira balística por projeção no cone frontal + parede
	for z in world_builder.zombies:
		if not is_instance_valid(z) or z.ai_state == ZomboidZombie.AIState.DEAD:
			continue
		var rel := z.global_position - origin
		rel.y = 0.0
		var along := rel.dot(fwd)
		if along < 0.2 or along > best_t:
			continue
		var perp := (rel - fwd * along).length()
		if perp <= 0.78:
			best_t = along
			best_z = z
			end_pos = Vector3(z.global_position.x, 1.22, z.global_position.z)

	_spawn_tracer(start_pos, end_pos)
	if has_node("/root/NetManager"):
		get_node("/root/NetManager").send_tracer(start_pos, end_pos)

	if best_z != null:
		var is_crit := player.is_aiming or randf() < 0.35
		var dmg := float(st["dmg"]) * (1.75 if is_crit else 1.0)
		var do_knock := is_crit or randf() < 0.30
		if has_node("/root/NetManager") and get_node("/root/NetManager").is_online and not get_node("/root/NetManager").is_host:
			get_node("/root/NetManager").send_zombie_hit(best_z.net_id, dmg, fwd, do_knock, is_crit)
			best_z.show_floating_text("TIRO! -%d" % int(dmg), Color(1.0, 0.85, 0.28))
		else:
			var killed := best_z.apply_damage(dmg, fwd, do_knock, is_crit)
			best_z.show_floating_text("HEADSHOT!" if killed else ("CRIT! -%d" % int(dmg)), Color(1.0, 0.36, 0.22) if is_crit else Color(1.0, 0.88, 0.35))
			if killed:
				_trigger_hitstop(0.028)
		_spawn_blood_burst(end_pos, fwd)
	_refresh_weapon_ammo_hud()


func _on_reload_requested() -> void:
	var loaded := survival_stats.reload_pistol()
	if loaded > 0:
		touch_controls.show_toast("Recarregou +%d balas (%d/%d)" % [loaded, survival_stats.pistol_mag, survival_stats.pistol_reserve])
	else:
		touch_controls.show_toast("Pente cheio ou sem balas reserva!")
	_refresh_weapon_ammo_hud()


func _on_shout_requested() -> void:
	var sneaking := player.is_crouching
	var shout_txt := "psst!" if sneaking else "EI! AQUI!"
	var radius := 6.5 if sneaking else 26.0
	_broadcast_noise(player.global_position, radius)
	if has_node("/root/PZAudio"):
		get_node("/root/PZAudio").play_sfx("whisper" if sneaking else "shout", -6.0 if sneaking else -3.0, 0.08)
	if has_node("/root/NetManager"):
		get_node("/root/NetManager").send_shout(player.global_position)
	touch_controls.show_toast("Você sussurrou: \"psst!\" (furtivo)" if sneaking else "Você gritou: \"EI! AQUI!\" (Atraindo zumbis!)")
	var lbl := Label3D.new()
	lbl.text = shout_txt
	lbl.font_size = 34 if sneaking else 42
	lbl.modulate = Color(0.75, 0.90, 0.72) if sneaking else Color(1.0, 0.88, 0.30)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = player.global_position + Vector3(0.0, 2.15, 0.0)
	add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.85, 0.9)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.9)
	tw.chain().tween_callback(lbl.queue_free)


func _on_player_footstep() -> void:
	if not has_node("/root/PZAudio") or _active_vehicle != null:
		return
	var pza := get_node("/root/PZAudio")
	if world_builder.is_player_inside_house(player.global_position):
		pza.play_sfx("step_wood", -16.0 if player.is_crouching else -11.0, 0.12)
	elif player.global_position.z < -14.0 and player.global_position.z > -22.0:
		pza.play_sfx("step_asphalt", -16.0 if player.is_crouching else -11.0, 0.10)
	else:
		pza.play_sfx("step_grass", -18.0 if player.is_crouching else -13.0, 0.14)


func _on_speed_cycle() -> void:
	_speed_idx = (_speed_idx + 1) % _speed_modes.size()
	survival_stats.sim_speed = _speed_modes[_speed_idx]
	var sb := touch_controls.find_child("BtnSpeed", true, false) as Button
	if sb:
		sb.text = "%dx" % int(_speed_modes[_speed_idx])
	touch_controls.show_toast("Velocidade do tempo: %dx" % int(_speed_modes[_speed_idx]))


func _on_mute_toggled() -> void:
	if not has_node("/root/PZAudio"):
		return
	var pza := get_node("/root/PZAudio")
	pza.set_muted(not pza.muted)
	var mb := touch_controls.find_child("BtnMute", true, false) as Button
	if mb:
		mb.text = "MUDO" if pza.muted else "SOM"
	touch_controls.show_toast("Áudio mutado" if pza.muted else "Áudio ativado")


func _refresh_weapon_ammo_hud() -> void:
	if player.character_model.weapon_type == ZomboidCharacterModel.WeaponType.PISTOL_SUPPRESSED:
		touch_controls.set_weapon_label("Pistola %d/%d" % [survival_stats.pistol_mag, survival_stats.pistol_reserve])


func _trigger_hitstop(duration: float) -> void:
	Engine.time_scale = 0.22
	_hitstop_timer = duration


func _spawn_blood_burst(pos: Vector3, dir: Vector3) -> void:
	# Mancha de sangue orgânica no chão (esculpida via PZArtModels, limitada a 28 para FPS mobile!)
	var splat := PZArtModels.create_blood_splatter(pos + dir * 0.35)
	world_builder.add_child(splat)
	_blood_splatters.append(splat)
	if _blood_splatters.size() > 28:
		var old_s: MeshInstance3D = _blood_splatters.pop_front()
		if is_instance_valid(old_s):
			old_s.queue_free()

	for _i in range(6):
		var drop := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.032, 0.056)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 6
		sm.rings = 4
		drop.mesh = sm
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dm := StandardMaterial3D.new()
		dm.albedo_color = Color(0.52, 0.03, 0.03)
		dm.roughness = 0.28
		drop.material_override = dm
		drop.global_position = pos
		add_child(drop)
		var spread := Vector3(randf_range(-0.9, 0.9), randf_range(0.4, 1.3), randf_range(-0.9, 0.9))
		var target := pos + (dir * randf_range(0.5, 1.4) + spread) * 0.65
		target.y = 0.03
		var tw := create_tween()
		tw.tween_property(drop, "global_position", target, 0.24)
		tw.tween_property(drop, "scale", Vector3(1.5, 0.12, 1.5), 0.30)
		tw.tween_callback(drop.queue_free)


func _spawn_floating_speech(pos: Vector3, txt: String, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.font_size = 30
	lbl.modulate = col
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = pos
	add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", pos.y + 0.75, 2.0)
	tw.tween_property(lbl, "modulate:a", 0.0, 2.0)
	tw.chain().tween_callback(lbl.queue_free)


func _collect_radar_data() -> Dictionary:
	var v_positions: Array[Vector3] = []
	for c in world_builder.vehicles:
		if is_instance_valid(c):
			v_positions.append(c.global_position)
	var z_positions: Array[Vector3] = []
	for z in world_builder.zombies:
		if is_instance_valid(z) and z.ai_state != ZomboidZombie.AIState.DEAD:
			z_positions.append(z.global_position)
	var tm_list: Array[Dictionary] = []
	for pid in _remote_players:
		var rp_m: Dictionary = _remote_players[pid]
		if is_instance_valid(rp_m["root"]):
			tm_list.append({
				"pos": (rp_m["root"] as Node3D).global_position,
				"name": str((rp_m["last_state"] as Dictionary).get("name", "Amigo")),
			})
	return {"vehicles": v_positions, "zombies": z_positions, "teammates": tm_list}


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	var dist := start_pos.distance_to(end_pos)
	if dist < 0.05:
		return
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.035, dist)
	beam.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.90, 0.48, 0.92)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = mat
	beam.global_position = (start_pos + end_pos) * 0.5
	beam.look_at(end_pos, Vector3.UP)
	add_child(beam)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.10)
	tw.tween_callback(beam.queue_free)


func _on_zombie_attacked_wound(target: Node3D, dmg: float, wound_type: String) -> void:
	if target != player or _active_vehicle != null:
		return
	survival_stats.take_damage(dmg, wound_type)
	camera_rig.add_shake(0.20 if wound_type == "bite" else 0.14)


func _on_zombie_died(_z: ZomboidZombie) -> void:
	survival_stats.register_kill()


func _build_death_screen() -> void:
	_death_layer = CanvasLayer.new()
	_death_layer.layer = 30
	_death_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_death_layer.visible = false
	add_child(_death_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.015, 0.015, 0.88)
	_death_layer.add_child(bg)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_layer.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.045, 0.045, 0.96)
	sb.border_width_left = 2
	sb.border_width_top = 4
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.84, 0.18, 0.16, 0.96)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	card.add_theme_stylebox_override("panel", sb)
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var t := Label.new()
	t.text = "ESTA FOI A HISTÓRIA DE COMO VOCÊ MORREU."
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(0.95, 0.24, 0.18))
	vb.add_child(t)

	var info := Label.new()
	info.name = "DeathSummary"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 16)
	info.add_theme_color_override("font_color", Color(0.90, 0.88, 0.80))
	vb.add_child(info)

	var btn_retry := _make_pause_btn("RECOMEÇAR SOBREVIVÊNCIA", true)
	btn_retry.pressed.connect(func() -> void:
		get_tree().paused = false
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
	)
	vb.add_child(btn_retry)

	var btn_menu := _make_pause_btn("VOLTAR AO MENU PRINCIPAL", false)
	btn_menu.pressed.connect(func() -> void:
		get_tree().paused = false
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
	vb.add_child(btn_menu)


func _on_player_died() -> void:
	if has_node("/root/PZConfig"):
		var pname: String = str(get_node("/root/NetManager").local_name) if has_node("/root/NetManager") else "Você"
		get_node("/root/PZConfig").save_dead_survivor(player.global_position, pname, int(player.character_model.outfit), survival_stats.inventory)
	if is_instance_valid(_death_layer):
		var lbl := _death_layer.find_child("DeathSummary", true, false) as Label
		if lbl:
			lbl.text = "Sobreviveu %d dia(s)  •  Eliminou %d zumbi(s)\n(Seu cadáver anterior vagueará com seu loot no próximo jogo!)" % [survival_stats.day_count, survival_stats.kills]
		_death_layer.visible = true
	get_tree().paused = true


# === MULTIPLAYER CO-OP v12 (ENet / LAN / Veículos / Props / Snapshot / Chat Rádio / Lanterna) ===
func _connect_network_signals() -> void:
	if not has_node("/root/NetManager"):
		return
	var nm := get_node("/root/NetManager")
	nm.status_changed.connect(func(msg: String, _is_err: bool) -> void:
		touch_controls.show_toast(msg)
		touch_controls.update_coop_badge(nm.is_online, nm.get_connection_summary())
	)
	nm.peer_joined.connect(_on_net_peer_joined)
	nm.peer_left.connect(_on_net_peer_left)
	nm.player_state_received.connect(_on_net_player_state)
	nm.zombie_batch_received.connect(_on_net_zombie_batch)
	nm.vehicle_batch_received.connect(_on_net_vehicle_batch)
	nm.zombie_hit_requested.connect(_on_net_zombie_hit_requested)
	nm.world_action_received.connect(_on_net_world_action)
	nm.prop_built_received.connect(_on_net_prop_built)
	nm.world_snapshot_received.connect(_on_net_world_snapshot)
	nm.tracer_received.connect(_spawn_tracer)
	nm.shout_received.connect(func(_id: int, orig: Vector3, nick: String) -> void:
		_broadcast_noise(orig, 26.0)
		_spawn_floating_speech(orig + Vector3(0.0, 2.2, 0.0), "EI! AQUI!", Color(1.0, 0.86, 0.28))
		touch_controls.show_toast("%s gritou: \"EI! AQUI!\"" % nick)
	)
	nm.chat_received.connect(func(_id: int, nick: String, mode: String, message: String, orig: Vector3) -> void:
		if is_instance_valid(pz_panels):
			pz_panels.append_chat("[%s] %s: %s" % [mode, nick, message])
		if mode != "Rádio":
			var r := 6.0 if mode == "Sussurrar" else (26.0 if mode == "Gritar" else 13.0)
			_broadcast_noise(orig, r)
		_spawn_floating_speech(orig + Vector3(0.0, 2.3, 0.0), "%s: %s" % [nick, message], Color(0.66, 0.94, 0.98))
		touch_controls.show_toast("[%s] %s: %s" % [mode, nick, message])
	)
	nm.weather_changed_net.connect(func(m: int) -> void:
		set_weather_mode(m)
	)


func _on_net_peer_joined(peer_id: int, nick: String) -> void:
	if not has_node("/root/NetManager"):
		return
	var nm := get_node("/root/NetManager")
	touch_controls.update_coop_badge(nm.is_online, nm.get_connection_summary())
	if is_instance_valid(pz_panels):
		pz_panels.append_chat("[Sistema] %s entrou na partida Co-op!" % nick)
	if nm.is_host:
		var doors_open: Array = []
		for d in world_builder.interactive_doors:
			doors_open.append(bool(d.get("is_open", false)))
		var snap := {
			"weather": _weather_mode,
			"minutes": survival_stats.game_minutes,
			"day": survival_stats.day_count,
			"gen": world_builder.generator_running,
			"sw": world_builder.house_switch_on,
			"doors": doors_open,
			"sys": pz_systems.get_world_snapshot() if is_instance_valid(pz_systems) else {},
		}
		nm.send_world_snapshot_to(peer_id, snap)


func _on_net_world_snapshot(snap: Dictionary) -> void:
	set_weather_mode(int(snap.get("weather", _weather_mode)))
	survival_stats.game_minutes = float(snap.get("minutes", survival_stats.game_minutes))
	survival_stats.day_count = int(snap.get("day", survival_stats.day_count))
	if bool(snap.get("gen", false)) != world_builder.generator_running:
		world_builder.toggle_generator()
	if bool(snap.get("sw", true)) != world_builder.house_switch_on:
		world_builder.toggle_house_light_switch()
	var doors_open: Array = snap.get("doors", [])
	for i in range(mini(doors_open.size(), world_builder.interactive_doors.size())):
		if bool(doors_open[i]) != bool(world_builder.interactive_doors[i].get("is_open", false)):
			world_builder.toggle_door(world_builder.interactive_doors[i])
	if is_instance_valid(pz_systems) and snap.has("sys"):
		pz_systems.apply_world_snapshot(snap["sys"])
	touch_controls.show_toast("Mundo sincronizado com o Host!")


func _step_network(delta: float) -> void:
	if not has_node("/root/NetManager"):
		return
	var nm := get_node("/root/NetManager")
	if not nm.is_online:
		return

	_net_send_timer += delta
	if _net_send_timer >= 0.066:   # ~15 Hz
		_net_send_timer = 0.0
		touch_controls.update_coop_badge(true, nm.get_connection_summary())
		nm.send_player_state({
			"x": player.global_position.x,
			"y": player.global_position.y,
			"z": player.global_position.z,
			"yaw": player.character_model.rotation.y,
			"outfit": int(player.character_model.outfit),
			"weapon": int(player.character_model.weapon_type),
			"move": Vector2(player.velocity.x, player.velocity.z).length() / maxf(player.walk_speed, 0.1),
			"sprint": player.is_sprinting,
			"crouch": player.is_crouching,
			"aim": player.is_aiming,
			"sit": player.is_sitting,
			"fl": player.flashlight_on and _active_vehicle == null,
			"driving": _active_vehicle != null,
			"hp": survival_stats.health,
			"bleeding": survival_stats.bleeding_rate > 0.05,
			"name": nm.local_name,
		})

	if nm.is_host:
		_zombie_sync_timer += delta
		if _zombie_sync_timer >= 0.085:   # ~12 Hz
			_zombie_sync_timer = 0.0
			var batch: Array = []
			for z in world_builder.zombies:
				if is_instance_valid(z):
					batch.append(z.get_net_state())
			nm.send_zombie_batch(batch)

	# Sincronia de veículos (quem estiver dirigindo ou o Host envia a posição dos carros!)
	_vehicle_sync_timer += delta
	if _vehicle_sync_timer >= 0.10:   # ~10 Hz
		_vehicle_sync_timer = 0.0
		var vbatch: Array = []
		if _active_vehicle != null:
			vbatch.append(_active_vehicle.get_net_state())
		elif nm.is_host:
			for c in world_builder.vehicles:
				if is_instance_valid(c):
					vbatch.append(c.get_net_state())
		if not vbatch.is_empty():
			nm.send_vehicle_batch(vbatch)

	# Interpolação suave dos avatares remotos + lanterna + nameplate de vida
	for pid in _remote_players:
		var rp: Dictionary = _remote_players[pid]
		var rnode: Node3D = rp["root"]
		if not is_instance_valid(rnode):
			continue
		var st: Dictionary = rp["last_state"]
		rnode.visible = not bool(st.get("driving", false))
		rnode.global_position = rnode.global_position.lerp(rp["target_pos"], 1.0 - exp(-12.0 * delta))
		var rmod: ZomboidCharacterModel = rp["model"]
		rmod.rotation.y = lerp_angle(rmod.rotation.y, float(rp["target_yaw"]), 1.0 - exp(-12.0 * delta))
		var rfl: SpotLight3D = rp.get("flashlight", null)
		if is_instance_valid(rfl):
			rfl.visible = bool(st.get("fl", false)) and rnode.visible
			rfl.rotation.y = rmod.rotation.y + PI
		var rlbl: Label3D = rp.get("label", null)
		if is_instance_valid(rlbl):
			var rhp := int(float(st.get("hp", 100.0)))
			var bld := bool(st.get("bleeding", false))
			rlbl.text = "%s [%d%%]%s" % [str(st.get("name", "Amigo")), rhp, " !" if bld else ""]
			rlbl.modulate = Color(0.98, 0.34, 0.26) if (bld or rhp < 40) else Color(0.56, 0.94, 0.98)
		var ranim: ZomboidAnimator = rp["anim"]
		ranim.update_animation(
			delta,
			clampf(float(st.get("move", 0.0)), 0.0, 1.0),
			Vector2(0.0, float(st.get("move", 0.0))),
			bool(st.get("sprint", false)),
			bool(st.get("crouch", false)),
			bool(st.get("aim", false)),
			bool(st.get("sit", false))
		)


func _on_net_player_state(peer_id: int, st: Dictionary) -> void:
	if not _remote_players.has(peer_id):
		var root_n := Node3D.new()
		root_n.name = "RemotePlayer_%d" % peer_id
		var mod := ZomboidCharacterModel.new()
		var anim := ZomboidAnimator.new()
		var lbl := Label3D.new()
		lbl.text = str(st.get("name", "Amigo"))
		lbl.font_size = 32
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.position = Vector3(0.0, 2.08, 0.0)
		lbl.modulate = Color(0.56, 0.94, 0.98)
		var fl := SpotLight3D.new()
		fl.position = Vector3(0.0, 1.25, 0.0)
		fl.light_color = Color(1.0, 0.96, 0.86)
		fl.light_energy = 2.6
		fl.spot_range = 13.0
		fl.spot_angle = 32.0
		fl.visible = false
		root_n.add_child(mod)
		root_n.add_child(anim)
		root_n.add_child(lbl)
		root_n.add_child(fl)
		add_child(root_n)
		anim.setup(mod)
		root_n.global_position = Vector3(float(st["x"]), float(st["y"]), float(st["z"]))
		_remote_players[peer_id] = {
			"root": root_n,
			"model": mod,
			"anim": anim,
			"label": lbl,
			"flashlight": fl,
			"target_pos": root_n.global_position,
			"target_yaw": float(st["yaw"]),
			"last_state": st,
		}
	var rp: Dictionary = _remote_players[peer_id]
	rp["target_pos"] = Vector3(float(st["x"]), float(st["y"]), float(st["z"]))
	rp["target_yaw"] = float(st["yaw"])
	rp["last_state"] = st
	var mod2: ZomboidCharacterModel = rp["model"]
	if int(mod2.outfit) != int(st.get("outfit", 0)):
		mod2.outfit = int(st.get("outfit", 0)) as ZomboidCharacterModel.OutfitPreset
	if int(mod2.weapon_type) != int(st.get("weapon", 0)):
		mod2.weapon_type = int(st.get("weapon", 0)) as ZomboidCharacterModel.WeaponType


func _on_net_peer_left(peer_id: int, nick: String) -> void:
	if _remote_players.has(peer_id):
		var rp: Dictionary = _remote_players[peer_id]
		if is_instance_valid(rp["root"]):
			rp["root"].queue_free()
		_remote_players.erase(peer_id)
	if is_instance_valid(pz_panels):
		pz_panels.append_chat("[Sistema] %s saiu da sala." % nick)


func _on_net_zombie_batch(states: Array) -> void:
	var n := mini(states.size(), world_builder.zombies.size())
	for i in range(n):
		var z: ZomboidZombie = world_builder.zombies[i]
		if is_instance_valid(z):
			z.network_puppet = true
			z.apply_net_state(states[i])


func _on_net_vehicle_batch(states: Array) -> void:
	for st in states:
		var idx := int(st.get("i", -1))
		if idx >= 0 and idx < world_builder.vehicles.size():
			var c: ZomboidVehicle = world_builder.vehicles[idx]
			if is_instance_valid(c):
				c.apply_net_state(st)


func _on_net_zombie_hit_requested(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool) -> void:
	if z_idx >= 0 and z_idx < world_builder.zombies.size():
		var z: ZomboidZombie = world_builder.zombies[z_idx]
		if is_instance_valid(z):
			z.apply_damage(dmg, knock_dir, knock_down, is_crit)
			_spawn_blood_burst(z.global_position + Vector3(0.0, 1.2, 0.0), knock_dir)


func _on_net_world_action(action: String, index: int) -> void:
	match action:
		"door":
			if index >= 0 and index < world_builder.interactive_doors.size():
				world_builder.toggle_door(world_builder.interactive_doors[index])
		"generator":
			world_builder.toggle_generator()
		"light_switch":
			world_builder.toggle_house_light_switch()


func _on_net_prop_built(kind: String, pos: Vector3, extra: int, sender_name: String) -> void:
	if is_instance_valid(pz_systems):
		pz_systems.apply_remote_build(kind, pos, extra)
	touch_controls.show_toast("%s construiu/ativou: %s" % [sender_name, kind])
