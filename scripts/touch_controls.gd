extends CanvasLayer

signal move_vector_changed(vec: Vector2)
signal attack_pressed
signal shove_pressed
signal aim_toggled(active: bool)
signal sprint_toggled(active: bool)
signal crouch_toggled(active: bool)
signal sit_pressed
signal vault_pressed
signal interact_pressed
signal hotbar_item_pressed(item_id: String)

signal drive_gas_changed(pressed: bool)
signal drive_brake_changed(pressed: bool)
signal drive_headlights_pressed
signal drive_horn_pressed
signal drive_exit_pressed

signal zoom_delta_requested(delta_zoom: float)
signal closeup_toggled
signal outfit_cycle_requested
signal weapon_cycle_requested
signal weather_toggle_requested
signal flashlight_toggled
signal menu_pressed
signal reload_pressed
signal shout_pressed
signal panel_requested
signal speed_cycle_requested
signal mute_toggled


# === MOODLE VETORIAL ESTILO PROJECT ZOMBOID (SEM CAIXA DE TEXTO FEIA / SEM EMOJI QUEBRADO) ===
class _PZMoodleBadge extends Control:
	var icon_key: String = "OK"
	var bg_col: Color = Color(0.22, 0.56, 0.28)

	func _init(ikey: String, col: Color) -> void:
		icon_key = ikey
		bg_col = col
		custom_minimum_size = Vector2(36, 36)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		# Sombra externa + medalhão duplo estilo PZ
		draw_circle(c + Vector2(1.0, 2.0), r + 1.0, Color(0.0, 0.0, 0.0, 0.48))
		draw_circle(c, r, bg_col)
		draw_arc(c, r, 0.0, TAU, 28, Color(0.95, 0.94, 0.88, 0.92), 2.0)
		draw_arc(c, r - 3.0, 0.0, TAU, 24, Color(0.05, 0.07, 0.06, 0.55), 1.2)

		var fg := Color(0.98, 0.97, 0.92, 0.98)
		match icon_key:
			"OK":
				# Escudo / Check limpo
				draw_polyline(PackedVector2Array([
					c + Vector2(-6.5, 0.5),
					c + Vector2(-1.5, 5.5),
					c + Vector2(7.0, -5.0),
				]), fg, 2.6)
			"SNG", "HP":
				# Gota de sangue / cruz médica
				draw_line(c + Vector2(0.0, -6.5), c + Vector2(0.0, 6.5), fg, 3.2)
				draw_line(c + Vector2(-6.5, 0.0), c + Vector2(6.5, 0.0), fg, 3.2)
			"SED":
				# Gota d'água vetorial
				var drop := PackedVector2Array([
					c + Vector2(0.0, -7.5),
					c + Vector2(5.5, 1.5),
					c + Vector2(0.0, 7.0),
					c + Vector2(-5.5, 1.5),
				])
				draw_colored_polygon(drop, fg)
			"FOM":
				# Garfo e faca minimalistas
				draw_line(c + Vector2(-3.5, -6.5), c + Vector2(-3.5, 6.5), fg, 2.2)
				draw_line(c + Vector2(3.5, -6.5), c + Vector2(3.5, 6.5), fg, 2.2)
				draw_line(c + Vector2(-6.0, -6.5), c + Vector2(-1.0, -6.5), fg, 1.8)
			"CAN":
				# Raio de exaustão/fadiga
				var bolt := PackedVector2Array([
					c + Vector2(2.0, -7.5),
					c + Vector2(-4.5, 1.0),
					c + Vector2(0.5, 1.0),
					c + Vector2(-2.0, 7.5),
					c + Vector2(5.0, -1.0),
					c + Vector2(0.0, -1.0),
				])
				draw_colored_polygon(bolt, fg)
			"PAN", "STR":
				# Exclamação de pânico
				draw_line(c + Vector2(0.0, -7.0), c + Vector2(0.0, 2.0), fg, 3.2)
				draw_circle(c + Vector2(0.0, 6.0), 2.0, fg)
			"INF", "NAU":
				# Biohazard / caveira minimalista
				draw_circle(c + Vector2(0.0, -1.5), 5.0, fg)
				draw_circle(c + Vector2(-2.0, -2.0), 1.4, bg_col)
				draw_circle(c + Vector2(2.0, -2.0), 1.4, bg_col)
				draw_rect(Rect2(c + Vector2(-3.0, 3.0), Vector2(6.0, 3.2)), fg, true)
			_:
				draw_string(ThemeDB.fallback_font, c + Vector2(-9.0, 4.0), icon_key.left(3), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, fg)


@onready var joystick_area: Control = $HUDRoot/JoystickArea
@onready var joystick_knob: Panel = $HUDRoot/JoystickArea/Knob

# Top-Left PZ Sidebar
@onready var left_sidebar: PanelContainer = $HUDRoot/LeftSidebar
@onready var hp_bar: ProgressBar = $HUDRoot/LeftSidebar/VBox/HPBar
@onready var stamina_bar: ProgressBar = $HUDRoot/LeftSidebar/VBox/StaminaBar
@onready var state_label: Label = $HUDRoot/LeftSidebar/VBox/StateLabel
@onready var weapon_btn: Button = $HUDRoot/LeftSidebar/VBox/BtnWeapon
@onready var outfit_btn: Button = $HUDRoot/LeftSidebar/VBox/QuickRow/BtnOutfit
@onready var closeup_btn: Button = $HUDRoot/LeftSidebar/VBox/QuickRow/BtnCloseup
@onready var weather_btn: Button = $HUDRoot/LeftSidebar/VBox/LightRow/BtnWeather
@onready var flashlight_btn: Button = $HUDRoot/LeftSidebar/VBox/LightRow/BtnFlashlight

# Top-Right Digital Watch & Moodles
@onready var watch_panel: PanelContainer = $HUDRoot/WatchPanel
@onready var watch_time_label: Label = $HUDRoot/WatchPanel/VBox/TimeLabel
@onready var watch_meta_label: Label = $HUDRoot/WatchPanel/VBox/MetaLabel
@onready var btn_zoom_out: Button = $HUDRoot/WatchPanel/VBox/ZoomRow/BtnZoomOut
@onready var btn_zoom_in: Button = $HUDRoot/WatchPanel/VBox/ZoomRow/BtnZoomIn
@onready var moodles_box: VBoxContainer = $HUDRoot/MoodlesColumn

# Top-Center Toast + Bottom-Center Context / Hotbar / Car Dashboard
@onready var toast_panel: PanelContainer = $HUDRoot/ToastPanel
@onready var toast_label: Label = $HUDRoot/ToastPanel/ToastLabel
@onready var context_btn: Button = $HUDRoot/BottomCenter/ContextBtn
@onready var hotbar_panel: PanelContainer = $HUDRoot/BottomCenter/HotbarPanel
@onready var btn_hb_bandage: Button = $HUDRoot/BottomCenter/HotbarPanel/HBox/BtnBandage
@onready var btn_hb_food: Button = $HUDRoot/BottomCenter/HotbarPanel/HBox/BtnFood
@onready var btn_hb_water: Button = $HUDRoot/BottomCenter/HotbarPanel/HBox/BtnWater
@onready var btn_hb_fuel: Button = $HUDRoot/BottomCenter/HotbarPanel/HBox/BtnFuel

@onready var car_dash_panel: PanelContainer = $HUDRoot/BottomCenter/CarDashboard
@onready var car_name_label: Label = $HUDRoot/BottomCenter/CarDashboard/VBox/CarName
@onready var car_speed_label: Label = $HUDRoot/BottomCenter/CarDashboard/VBox/StatsRow/SpeedLabel
@onready var car_fuel_bar: ProgressBar = $HUDRoot/BottomCenter/CarDashboard/VBox/StatsRow/FuelBar
@onready var car_lights_label: Label = $HUDRoot/BottomCenter/CarDashboard/VBox/StatsRow/LightsLabel

# Bottom-Right Mobile Clusters (On Foot vs Driving)
@onready var foot_cluster: Control = $HUDRoot/FootCluster
@onready var btn_attack: Button = $HUDRoot/FootCluster/BtnAttack
@onready var btn_shove: Button = $HUDRoot/FootCluster/BtnShove
@onready var btn_aim: Button = $HUDRoot/FootCluster/BtnAim
@onready var btn_sprint: Button = $HUDRoot/FootCluster/BtnSprint
@onready var btn_crouch: Button = $HUDRoot/FootCluster/BtnCrouch
@onready var btn_sit: Button = $HUDRoot/FootCluster/BtnSit

@onready var drive_cluster: Control = $HUDRoot/DriveCluster
@onready var btn_gas: Button = $HUDRoot/DriveCluster/BtnGas
@onready var btn_brake: Button = $HUDRoot/DriveCluster/BtnBrake
@onready var btn_headlights: Button = $HUDRoot/DriveCluster/BtnHeadlights
@onready var btn_horn: Button = $HUDRoot/DriveCluster/BtnHorn
@onready var btn_exit_car: Button = $HUDRoot/DriveCluster/BtnExitCar

var _joy_touch_id: int = -1
var _joy_active_mouse: bool = false
var _joy_max_radius: float = 40.0
var _toast_timer: float = 0.0
var _minimap: ZomboidMinimap = null
var _coop_pill: PanelContainer = null
var _coop_lbl: Label = null


func _ready() -> void:
	joystick_area.gui_input.connect(_on_joystick_gui_input)

	btn_attack.pressed.connect(func() -> void: attack_pressed.emit())
	btn_shove.pressed.connect(func() -> void: shove_pressed.emit())
	btn_aim.toggled.connect(func(v: bool) -> void: aim_toggled.emit(v))
	btn_sprint.toggled.connect(func(v: bool) -> void: sprint_toggled.emit(v))
	btn_crouch.toggled.connect(func(v: bool) -> void: crouch_toggled.emit(v))
	btn_sit.pressed.connect(func() -> void: sit_pressed.emit())

	btn_gas.button_down.connect(func() -> void: drive_gas_changed.emit(true))
	btn_gas.button_up.connect(func() -> void: drive_gas_changed.emit(false))
	btn_brake.button_down.connect(func() -> void: drive_brake_changed.emit(true))
	btn_brake.button_up.connect(func() -> void: drive_brake_changed.emit(false))
	btn_headlights.pressed.connect(func() -> void: drive_headlights_pressed.emit())
	btn_horn.pressed.connect(func() -> void: drive_horn_pressed.emit())
	btn_exit_car.pressed.connect(func() -> void: drive_exit_pressed.emit())

	context_btn.pressed.connect(func() -> void: interact_pressed.emit())
	btn_hb_bandage.pressed.connect(func() -> void: hotbar_item_pressed.emit("bandage"))
	btn_hb_food.pressed.connect(func() -> void: hotbar_item_pressed.emit("food"))
	btn_hb_water.pressed.connect(func() -> void: hotbar_item_pressed.emit("water"))
	btn_hb_fuel.pressed.connect(func() -> void: hotbar_item_pressed.emit("fuel"))

	btn_zoom_in.pressed.connect(func() -> void: zoom_delta_requested.emit(-1.6))
	btn_zoom_out.pressed.connect(func() -> void: zoom_delta_requested.emit(1.6))
	closeup_btn.pressed.connect(func() -> void: closeup_toggled.emit())
	outfit_btn.pressed.connect(func() -> void: outfit_cycle_requested.emit())
	weapon_btn.pressed.connect(func() -> void: weapon_cycle_requested.emit())
	weather_btn.pressed.connect(func() -> void: weather_toggle_requested.emit())
	flashlight_btn.pressed.connect(func() -> void: flashlight_toggled.emit())

	toast_panel.visible = false
	context_btn.visible = false
	set_driving_mode(false)
	_reset_knob()
	_mount_minimap()
	_apply_hud_art_theme()


func _make_glass_style(bg: Color, border: Color, left_w: int = 2, radius: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = left_w
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = border
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	sb.shadow_size = 6
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _apply_hud_art_theme() -> void:
	# Skin tático translúcido coeso em toda a HUD!
	left_sidebar.add_theme_stylebox_override("panel", _make_glass_style(Color(0.045, 0.056, 0.052, 0.84), Color(0.68, 0.24, 0.20, 0.85), 3, 6))
	watch_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.032, 0.050, 0.058, 0.92), Color(0.32, 0.70, 0.78, 0.85), 2, 6))
	toast_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.05, 0.06, 0.055, 0.92), Color(0.90, 0.72, 0.26, 0.92), 3, 5))
	hotbar_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.045, 0.055, 0.052, 0.86), Color(0.42, 0.50, 0.44, 0.78), 2, 6))
	car_dash_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.035, 0.052, 0.062, 0.92), Color(0.86, 0.62, 0.20, 0.88), 3, 6))

	# Contexto [E] destacado com brilho âmbar
	var ctx_sb := _make_glass_style(Color(0.14, 0.11, 0.06, 0.94), Color(0.95, 0.68, 0.22, 0.96), 3, 12)
	context_btn.add_theme_stylebox_override("normal", ctx_sb)
	context_btn.add_theme_stylebox_override("hover", ctx_sb)
	context_btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))

	# Hotbar com faixas de cor por tipo de item
	btn_hb_bandage.add_theme_stylebox_override("normal", _make_glass_style(Color(0.14, 0.07, 0.07, 0.88), Color(0.88, 0.28, 0.24), 3, 4))
	btn_hb_food.add_theme_stylebox_override("normal", _make_glass_style(Color(0.14, 0.11, 0.06, 0.88), Color(0.90, 0.66, 0.20), 3, 4))
	btn_hb_water.add_theme_stylebox_override("normal", _make_glass_style(Color(0.06, 0.12, 0.15, 0.88), Color(0.28, 0.72, 0.92), 3, 4))
	btn_hb_fuel.add_theme_stylebox_override("normal", _make_glass_style(Color(0.15, 0.09, 0.05, 0.88), Color(0.92, 0.46, 0.16), 3, 4))

	# Botão compacto PULAR [V] no FootCluster para celulares!
	var btn_vault := Button.new()
	btn_vault.name = "BtnVault"
	btn_vault.text = "PULAR"
	btn_vault.position = Vector2(68.0, -14.0)
	btn_vault.size = Vector2(60.0, 36.0)
	btn_vault.focus_mode = Control.FOCUS_NONE
	btn_vault.add_theme_font_size_override("font_size", 9)
	btn_vault.add_theme_stylebox_override("normal", _make_glass_style(Color(0.08, 0.12, 0.10, 0.84), Color(0.46, 0.78, 0.56), 2, 6))
	btn_vault.pressed.connect(func() -> void: vault_pressed.emit())
	foot_cluster.add_child(btn_vault)


func _mount_minimap() -> void:
	_minimap = ZomboidMinimap.new()
	_minimap.name = "PZMinimap"
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.anchor_left = 1.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = -132.0
	_minimap.offset_top = -270.0
	_minimap.offset_right = -10.0
	_minimap.offset_bottom = -148.0
	$HUDRoot.add_child(_minimap)

	var top_buttons := [
		["BtnPauseMenu", "☰ MENU", -224.0, -138.0, Color(0.86, 0.28, 0.22), func() -> void: menu_pressed.emit()],
		["BtnShout", "GRITAR", -306.0, -230.0, Color(0.90, 0.68, 0.22), func() -> void: shout_pressed.emit()],
		["BtnReload", "REC [R]", -388.0, -312.0, Color(0.42, 0.78, 0.46), func() -> void: reload_pressed.emit()],
		["BtnPanels", "SOBREV.", -474.0, -394.0, Color(0.36, 0.74, 0.94), func() -> void: panel_requested.emit()],
		["BtnSpeed", "1x", -524.0, -480.0, Color(0.68, 0.72, 0.64), func() -> void: speed_cycle_requested.emit()],
		["BtnMute", "SOM", -578.0, -530.0, Color(0.68, 0.72, 0.64), func() -> void: mute_toggled.emit()],
	]
	for spec in top_buttons:
		var b := Button.new()
		b.name = spec[0]
		b.text = spec[1]
		b.anchor_left = 1.0
		b.anchor_top = 0.0
		b.anchor_right = 1.0
		b.anchor_bottom = 0.0
		b.offset_left = float(spec[2])
		b.offset_top = 10.0
		b.offset_right = float(spec[3])
		b.offset_bottom = 42.0
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		var sb := _make_glass_style(Color(0.055, 0.070, 0.065, 0.88), spec[4], 2, 5)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		b.add_theme_stylebox_override("normal", sb)
		var hov := sb.duplicate() as StyleBoxFlat
		hov.bg_color = Color(0.14, 0.18, 0.16, 0.96)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
		b.pressed.connect(spec[5])
		$HUDRoot.add_child(b)

	# Badge discreto de Co-op Online (aparece automaticamente no multiplayer!)
	_coop_pill = PanelContainer.new()
	_coop_pill.visible = false
	_coop_pill.anchor_left = 0.0
	_coop_pill.anchor_top = 0.0
	_coop_pill.offset_left = 10.0
	_coop_pill.offset_top = 154.0
	_coop_pill.offset_right = 178.0
	_coop_pill.offset_bottom = 178.0
	_coop_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coop_pill.add_theme_stylebox_override("panel", _make_glass_style(Color(0.04, 0.10, 0.13, 0.88), Color(0.28, 0.80, 0.94), 3, 4))
	_coop_lbl = Label.new()
	_coop_lbl.text = "CO-OP ONLINE"
	_coop_lbl.add_theme_font_size_override("font_size", 10)
	_coop_lbl.add_theme_color_override("font_color", Color(0.74, 0.96, 1.0))
	_coop_pill.add_child(_coop_lbl)
	$HUDRoot.add_child(_coop_pill)


func update_minimap(p_pos: Vector3, p_dir: Vector3, v_pos: Array[Vector3], z_pos: Array[Vector3], teammates: Array[Dictionary] = []) -> void:
	if is_instance_valid(_minimap):
		_minimap.update_radar(p_pos, p_dir, v_pos, z_pos, teammates)


func update_coop_badge(is_online: bool, summary_txt: String) -> void:
	if is_instance_valid(_coop_pill):
		_coop_pill.visible = is_online
		if is_online and is_instance_valid(_coop_lbl):
			_coop_lbl.text = summary_txt


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_panel.visible = false


func set_driving_mode(driving: bool) -> void:
	foot_cluster.visible = not driving
	drive_cluster.visible = driving
	hotbar_panel.visible = not driving
	car_dash_panel.visible = driving
	if driving:
		context_btn.visible = false


func update_car_dashboard(car_name: String, kmh: int, fuel_pct: float, lights_on: bool) -> void:
	car_name_label.text = car_name
	car_speed_label.text = "%d km/h" % kmh
	car_fuel_bar.value = fuel_pct
	car_lights_label.text = "FAROL: ON" if lights_on else "FAROL: OFF"


func set_context_prompt(text: String) -> void:
	context_btn.visible = not text.is_empty()
	context_btn.text = text


func show_toast(msg: String) -> void:
	toast_label.text = msg
	toast_panel.visible = true
	_toast_timer = 2.8


func update_survival_ui(stats: SurvivalStats) -> void:
	hp_bar.value = stats.health
	stamina_bar.value = stats.stamina
	watch_time_label.text = stats.get_clock_text()
	watch_meta_label.text = "DIA %d • %.0f°C • K:%d" % [stats.day_count, stats.temperature_c, stats.kills]

	btn_hb_bandage.text = "Band (%d)" % int(stats.inventory.get("bandage", 0))
	btn_hb_food.text = "Com (%d)" % int(stats.inventory.get("food", 0))
	btn_hb_water.text = "Água (%d)" % int(stats.inventory.get("water", 0))
	btn_hb_fuel.text = "Gas (%d)" % int(stats.inventory.get("fuel", 0))

	for child in moodles_box.get_children():
		child.queue_free()

	for m in stats.get_active_moodles():
		var badge := _PZMoodleBadge.new(str(m["icon"]), m["color"])
		moodles_box.add_child(badge)


func set_state_text(text: String) -> void:
	if is_instance_valid(state_label):
		state_label.text = text


func set_outfit_label(name_text: String) -> void:
	if is_instance_valid(outfit_btn):
		outfit_btn.text = name_text


func set_weapon_label(name_text: String) -> void:
	if is_instance_valid(weapon_btn):
		weapon_btn.text = "Arma: " + name_text


func set_weather_label(is_rainy: bool) -> void:
	set_weather_text("Noite" if is_rainy else "Dia")


func set_weather_text(label_txt: String) -> void:
	if is_instance_valid(weather_btn):
		weather_btn.text = label_txt


func set_flashlight_label(is_on: bool) -> void:
	if is_instance_valid(flashlight_btn):
		flashlight_btn.text = "Lanterna: ON" if is_on else "Lanterna"


func set_closeup_label(is_close: bool) -> void:
	if is_instance_valid(closeup_btn):
		closeup_btn.text = "Perto" if is_close else "Zomboid"


func _input(event: InputEvent) -> void:
	if _joy_touch_id != -1:
		if event is InputEventScreenDrag:
			var ev := event as InputEventScreenDrag
			if ev.index == _joy_touch_id:
				var local_pos := ev.position - joystick_area.global_position
				_update_joystick(local_pos)
		elif event is InputEventScreenTouch:
			var ev := event as InputEventScreenTouch
			if not ev.pressed and ev.index == _joy_touch_id:
				_joy_touch_id = -1
				_reset_knob()
	elif _joy_active_mouse:
		if event is InputEventMouseMotion:
			var ev := event as InputEventMouseMotion
			var local_pos := ev.position - joystick_area.global_position
			_update_joystick(local_pos)
		elif event is InputEventMouseButton:
			var ev := event as InputEventMouseButton
			if ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
				_joy_active_mouse = false
				_reset_knob()


func _on_joystick_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed and _joy_touch_id == -1:
			_joy_touch_id = ev.index
			_update_joystick(ev.position)
			joystick_area.accept_event()
		elif not ev.pressed and ev.index == _joy_touch_id:
			_joy_touch_id = -1
			_reset_knob()
			joystick_area.accept_event()
	elif event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if ev.index == _joy_touch_id:
			_update_joystick(ev.position)
			joystick_area.accept_event()
	elif event is InputEventMouseButton and _joy_touch_id == -1:
		var ev := event as InputEventMouseButton
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_joy_active_mouse = true
				_update_joystick(ev.position)
			else:
				_joy_active_mouse = false
				_reset_knob()
			joystick_area.accept_event()
	elif event is InputEventMouseMotion and _joy_active_mouse and _joy_touch_id == -1:
		var ev := event as InputEventMouseMotion
		_update_joystick(ev.position)
		joystick_area.accept_event()


func _update_joystick(local_pos: Vector2) -> void:
	var center := joystick_area.size * 0.5
	var delta := local_pos - center
	if delta.length() > _joy_max_radius:
		delta = delta.normalized() * _joy_max_radius
	joystick_knob.position = center + delta - joystick_knob.size * 0.5

	var normalized := delta / _joy_max_radius
	if normalized.length() < 0.12:
		normalized = Vector2.ZERO
	move_vector_changed.emit(normalized)


func _reset_knob() -> void:
	if is_instance_valid(joystick_area) and is_instance_valid(joystick_knob):
		joystick_knob.position = (joystick_area.size - joystick_knob.size) * 0.5
	move_vector_changed.emit(Vector2.ZERO)
