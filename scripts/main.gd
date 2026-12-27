extends Node3D

@onready var world_builder: TestWorldBuilder = $TestWorld
@onready var player: ZomboidPlayer = $Player
@onready var camera_rig: ZomboidCamera = $ZomboidCamera
@onready var touch_controls: CanvasLayer = $TouchControls
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var survival_stats: SurvivalStats = $SurvivalStats
@onready var vision_rect: ColorRect = $VisionLayer/VisionRect

var _is_rainy_dusk: bool = false
var _active_vehicle: ZomboidVehicle = null
var _nearby_vehicle: ZomboidVehicle = null
var _nearby_loot: Dictionary = {}
var _nearby_door: Dictionary = {}

var _mobile_joy: Vector2 = Vector2.ZERO
var _mobile_gas: bool = false
var _mobile_brake: bool = false
var _sprint_noise_timer: float = 0.0


func _ready() -> void:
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

	_apply_weather_preset(false)
	_on_stats_changed()
	touch_controls.show_toast("Dia 1 — Casa Inicial. Saqueie o armário ou explore a rua!")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		_handle_interact()
	elif event.is_action_pressed("flashlight") and _active_vehicle == null:
		_on_flashlight_toggled()
	elif event.is_action_pressed("headlights") and _active_vehicle != null:
		_toggle_vehicle_headlights()
	elif event.is_action_pressed("horn") and _active_vehicle != null:
		_honk_vehicle_horn()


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

	var nearby_z := 0
	for z in world_builder.zombies:
		if is_instance_valid(z) and z.ai_state != ZomboidZombie.AIState.DEAD:
			if z.global_position.distance_to(focus_pos) < 8.5:
				nearby_z += 1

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
	if not _nearby_loot.is_empty() and not _nearby_loot["looted"]:
		_nearby_loot["looted"] = true
		survival_stats.add_loot(_nearby_loot["item"], _nearby_loot["qty"], _nearby_loot["item_name"])
		touch_controls.set_context_prompt("")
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
	mat.set_shader_parameter("player_uv", p_uv)
	mat.set_shader_parameter("facing_dir", f_dir)
	mat.set_shader_parameter("aspect", vp_size.x / vp_size.y)
	mat.set_shader_parameter("vision_strength", (0.64 if not has_beam else 0.44) if _is_rainy_dusk else 0.22)
	mat.set_shader_parameter("view_distance", 1.05 if has_beam else 0.74)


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
	_is_rainy_dusk = not _is_rainy_dusk
	_apply_weather_preset(_is_rainy_dusk)


func _apply_weather_preset(rainy_dusk: bool) -> void:
	var env := world_env.environment
	if rainy_dusk:
		# Noite chuvosa azul-profundo estilo Foto ksjf5s & 7c9y7g (destaca postes, lanterna, neon e fogueira!)
		sun_light.light_color = Color(0.36, 0.46, 0.72)
		sun_light.light_energy = 0.20
		sun_light.shadow_opacity = 0.14
		if env:
			env.background_color = Color(0.03, 0.04, 0.08)
			env.ambient_light_color = Color(0.16, 0.21, 0.34)
			env.ambient_light_energy = 0.42
			env.adjustment_saturation = 0.86
			env.adjustment_contrast = 1.06
	else:
		# Iluminação diurna nublada autêntica de Project Zomboid (calibrada em tg7l36 e ic7sy0!)
		sun_light.light_color = Color(0.96, 0.92, 0.84)
		sun_light.light_energy = 0.56
		sun_light.shadow_opacity = 0.22
		if env:
			env.background_color = Color(0.16, 0.19, 0.15)
			env.ambient_light_color = Color(0.74, 0.75, 0.69)
			env.ambient_light_energy = 0.65
			env.adjustment_saturation = 0.92
			env.adjustment_contrast = 1.06

	world_builder.set_rain_enabled(rainy_dusk)
	touch_controls.set_weather_label(rainy_dusk)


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
