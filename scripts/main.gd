extends Node3D

@onready var world_builder: TestWorldBuilder = $TestWorld
@onready var player: ZomboidPlayer = $Player
@onready var camera_rig: ZomboidCamera = $ZomboidCamera
@onready var touch_controls: CanvasLayer = $TouchControls
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment

var _is_rainy_dusk: bool = false


func _ready() -> void:
	camera_rig.follow_target = player
	camera_rig.global_position = player.global_position
	player.set_camera_rig(camera_rig)

	# Conectar sinais do jogador
	player.state_updated.connect(touch_controls.set_state_text)
	player.attack_performed.connect(_on_player_attack_performed)

	# Conectar controles virtuais e toolbar de testes
	touch_controls.move_vector_changed.connect(player.set_virtual_move)
	touch_controls.attack_pressed.connect(player.request_attack)
	touch_controls.shove_pressed.connect(player.request_shove)
	touch_controls.aim_toggled.connect(player.set_virtual_aim)
	touch_controls.sprint_toggled.connect(player.set_virtual_sprint)
	touch_controls.crouch_toggled.connect(_on_crouch_toggled)
	touch_controls.sit_pressed.connect(player.toggle_sit)

	touch_controls.zoom_delta_requested.connect(camera_rig.zoom_by)
	touch_controls.closeup_toggled.connect(_on_closeup_toggled)
	touch_controls.outfit_cycle_requested.connect(_on_outfit_cycle)
	touch_controls.weapon_cycle_requested.connect(_on_weapon_cycle)
	touch_controls.weather_toggle_requested.connect(_on_weather_toggle)

	_apply_weather_preset(false)


func _process(delta: float) -> void:
	if is_instance_valid(world_builder) and is_instance_valid(player):
		world_builder.update_cutaway(player.global_position, delta)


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
		# Atmosfera chuvosa e escura inspirada na Foto 1
		sun_light.light_color = Color(0.56, 0.62, 0.74)
		sun_light.light_energy = 0.42
		if env:
			env.background_color = Color(0.06, 0.07, 0.09)
			env.ambient_light_color = Color(0.24, 0.27, 0.34)
			env.ambient_light_energy = 0.52
	else:
		# Atmosfera diurna nublada de Kentucky inspirada nas Fotos 2 e 3
		sun_light.light_color = Color(0.98, 0.94, 0.85)
		sun_light.light_energy = 1.18
		if env:
			env.background_color = Color(0.18, 0.22, 0.19)
			env.ambient_light_color = Color(0.56, 0.60, 0.54)
			env.ambient_light_energy = 0.62

	world_builder.set_rain_enabled(rainy_dusk)
	touch_controls.set_weather_label(rainy_dusk)


func _on_player_attack_performed(
	origin: Vector3,
	forward_dir: Vector3,
	attack_range: float,
	force: float,
	is_shove: bool
) -> void:
	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	var hit_any := false

	for dummy in world_builder.dummies:
		if not is_instance_valid(dummy):
			continue
		var to_dummy := dummy.global_position - origin
		to_dummy.y = 0.0
		var dist := to_dummy.length()
		if dist <= attack_range and dist > 0.01:
			var dir_to := to_dummy / dist
			# Cone frontal de ~110 graus (estilo arco de combate do Project Zomboid)
			if fwd.dot(dir_to) >= 0.42:
				dummy.apply_hit(dir_to, force * (1.2 if is_shove else 1.0))
				hit_any = true

	if hit_any:
		camera_rig.add_shake(0.14 if not is_shove else 0.10)
