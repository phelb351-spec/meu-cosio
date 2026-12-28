extends CanvasLayer

signal move_vector_changed(vec: Vector2)
signal attack_pressed
signal shove_pressed
signal aim_toggled(active: bool)
signal sprint_toggled(active: bool)
signal crouch_toggled(active: bool)
signal sit_pressed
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

@onready var joystick_area: Control = $HUDRoot/JoystickArea
@onready var joystick_knob: Panel = $HUDRoot/JoystickArea/Knob

# Top-Left PZ Sidebar
@onready var hp_bar: ProgressBar = $HUDRoot/LeftSidebar/VBox/HPBar
@onready var stamina_bar: ProgressBar = $HUDRoot/LeftSidebar/VBox/StaminaBar
@onready var state_label: Label = $HUDRoot/LeftSidebar/VBox/StateLabel
@onready var weapon_btn: Button = $HUDRoot/LeftSidebar/VBox/BtnWeapon
@onready var outfit_btn: Button = $HUDRoot/LeftSidebar/VBox/QuickRow/BtnOutfit
@onready var closeup_btn: Button = $HUDRoot/LeftSidebar/VBox/QuickRow/BtnCloseup
@onready var weather_btn: Button = $HUDRoot/LeftSidebar/VBox/LightRow/BtnWeather
@onready var flashlight_btn: Button = $HUDRoot/LeftSidebar/VBox/LightRow/BtnFlashlight

# Top-Right Digital Watch & Moodles (Foto 4!)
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


func _ready() -> void:
	joystick_area.gui_input.connect(_on_joystick_gui_input)

	# Controles a pé
	btn_attack.pressed.connect(func() -> void: attack_pressed.emit())
	btn_shove.pressed.connect(func() -> void: shove_pressed.emit())
	btn_aim.toggled.connect(func(v: bool) -> void: aim_toggled.emit(v))
	btn_sprint.toggled.connect(func(v: bool) -> void: sprint_toggled.emit(v))
	btn_crouch.toggled.connect(func(v: bool) -> void: crouch_toggled.emit(v))
	btn_sit.pressed.connect(func() -> void: sit_pressed.emit())

	# Controles dirigindo
	btn_gas.button_down.connect(func() -> void: drive_gas_changed.emit(true))
	btn_gas.button_up.connect(func() -> void: drive_gas_changed.emit(false))
	btn_brake.button_down.connect(func() -> void: drive_brake_changed.emit(true))
	btn_brake.button_up.connect(func() -> void: drive_brake_changed.emit(false))
	btn_headlights.pressed.connect(func() -> void: drive_headlights_pressed.emit())
	btn_horn.pressed.connect(func() -> void: drive_horn_pressed.emit())
	btn_exit_car.pressed.connect(func() -> void: drive_exit_pressed.emit())

	# Interação / Hotbar / Toolbar PZ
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


var _minimap: ZomboidMinimap = null


func _mount_minimap() -> void:
	# Minimapa pergaminho estilo Project Zomboid (89zxyi.png) compacto no canto direito acima dos botões!
	_minimap = ZomboidMinimap.new()
	_minimap.name = "PZMinimap"
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.anchor_left = 1.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = -126.0
	_minimap.offset_top = -258.0
	_minimap.offset_right = -10.0
	_minimap.offset_bottom = -142.0
	$HUDRoot.add_child(_minimap)

	var menu_btn := Button.new()
	menu_btn.name = "BtnPauseMenu"
	menu_btn.text = "☰ MENU"
	menu_btn.anchor_left = 1.0
	menu_btn.anchor_top = 0.0
	menu_btn.anchor_right = 1.0
	menu_btn.anchor_bottom = 0.0
	menu_btn.offset_left = -224.0
	menu_btn.offset_top = 10.0
	menu_btn.offset_right = -134.0
	menu_btn.offset_bottom = 44.0
	menu_btn.add_theme_font_size_override("font_size", 13)
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.10, 0.12, 0.10, 0.88)
	msb.border_width_left = 1
	msb.border_width_top = 1
	msb.border_width_right = 1
	msb.border_width_bottom = 1
	msb.border_color = Color(0.68, 0.24, 0.20, 0.90)
	msb.corner_radius_top_left = 4
	msb.corner_radius_top_right = 4
	msb.corner_radius_bottom_right = 4
	msb.corner_radius_bottom_left = 4
	menu_btn.add_theme_stylebox_override("normal", msb)
	menu_btn.pressed.connect(func() -> void: menu_pressed.emit())
	$HUDRoot.add_child(menu_btn)

	# Botões extras PZ compactos (Gritar Q / Recarregar R)
	var shout_btn := Button.new()
	shout_btn.name = "BtnShout"
	shout_btn.text = "GRITAR"
	shout_btn.anchor_left = 1.0
	shout_btn.anchor_top = 0.0
	shout_btn.anchor_right = 1.0
	shout_btn.anchor_bottom = 0.0
	shout_btn.offset_left = -306.0
	shout_btn.offset_top = 10.0
	shout_btn.offset_right = -232.0
	shout_btn.offset_bottom = 44.0
	shout_btn.add_theme_font_size_override("font_size", 12)
	var ssb := msb.duplicate() as StyleBoxFlat
	ssb.border_color = Color(0.84, 0.64, 0.22, 0.90)
	shout_btn.add_theme_stylebox_override("normal", ssb)
	shout_btn.pressed.connect(func() -> void: shout_pressed.emit())
	$HUDRoot.add_child(shout_btn)

	var reload_btn := Button.new()
	reload_btn.name = "BtnReload"
	reload_btn.text = "REC [R]"
	reload_btn.anchor_left = 1.0
	reload_btn.anchor_top = 0.0
	reload_btn.anchor_right = 1.0
	reload_btn.anchor_bottom = 0.0
	reload_btn.offset_left = -388.0
	reload_btn.offset_top = 10.0
	reload_btn.offset_right = -314.0
	reload_btn.offset_bottom = 44.0
	reload_btn.add_theme_font_size_override("font_size", 12)
	var rsb := msb.duplicate() as StyleBoxFlat
	rsb.border_color = Color(0.45, 0.72, 0.45, 0.90)
	reload_btn.add_theme_stylebox_override("normal", rsb)
	reload_btn.pressed.connect(func() -> void: reload_pressed.emit())
	$HUDRoot.add_child(reload_btn)

	var panels_btn := Button.new()
	panels_btn.name = "BtnPanels"
	panels_btn.text = "SOBREV."
	panels_btn.anchor_left = 1.0
	panels_btn.anchor_top = 0.0
	panels_btn.anchor_right = 1.0
	panels_btn.anchor_bottom = 0.0
	panels_btn.offset_left = -472.0
	panels_btn.offset_top = 10.0
	panels_btn.offset_right = -396.0
	panels_btn.offset_bottom = 44.0
	panels_btn.add_theme_font_size_override("font_size", 12)
	var psb := msb.duplicate() as StyleBoxFlat
	psb.border_color = Color(0.55, 0.72, 0.90, 0.90)
	panels_btn.add_theme_stylebox_override("normal", psb)
	panels_btn.pressed.connect(func() -> void: panel_requested.emit())
	$HUDRoot.add_child(panels_btn)

	var speed_btn := Button.new()
	speed_btn.name = "BtnSpeed"
	speed_btn.text = "1x"
	speed_btn.anchor_left = 1.0
	speed_btn.anchor_top = 0.0
	speed_btn.anchor_right = 1.0
	speed_btn.anchor_bottom = 0.0
	speed_btn.offset_left = -522.0
	speed_btn.offset_top = 10.0
	speed_btn.offset_right = -480.0
	speed_btn.offset_bottom = 44.0
	speed_btn.add_theme_font_size_override("font_size", 12)
	speed_btn.add_theme_stylebox_override("normal", msb)
	speed_btn.pressed.connect(func() -> void: speed_cycle_requested.emit())
	$HUDRoot.add_child(speed_btn)

	var mute_btn := Button.new()
	mute_btn.name = "BtnMute"
	mute_btn.text = "SOM"
	mute_btn.anchor_left = 1.0
	mute_btn.anchor_top = 0.0
	mute_btn.anchor_right = 1.0
	mute_btn.anchor_bottom = 0.0
	mute_btn.offset_left = -576.0
	mute_btn.offset_top = 10.0
	mute_btn.offset_right = -530.0
	mute_btn.offset_bottom = 44.0
	mute_btn.add_theme_font_size_override("font_size", 12)
	mute_btn.add_theme_stylebox_override("normal", msb)
	mute_btn.pressed.connect(func() -> void: mute_toggled.emit())
	$HUDRoot.add_child(mute_btn)


func update_minimap(p_pos: Vector3, p_dir: Vector3, v_pos: Array[Vector3], z_pos: Array[Vector3]) -> void:
	if is_instance_valid(_minimap):
		_minimap.update_radar(p_pos, p_dir, v_pos, z_pos)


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
	_toast_timer = 2.6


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
		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(32, 32)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = m["color"]
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(0.92, 0.92, 0.88, 0.85)
		sb.corner_radius_top_left = 16
		sb.corner_radius_top_right = 16
		sb.corner_radius_bottom_right = 16
		sb.corner_radius_bottom_left = 16
		badge.add_theme_stylebox_override("panel", sb)

		var lbl := Label.new()
		lbl.text = m["icon"]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		badge.add_child(lbl)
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
