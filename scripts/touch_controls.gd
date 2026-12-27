extends CanvasLayer

signal move_vector_changed(vec: Vector2)
signal attack_pressed
signal shove_pressed
signal aim_toggled(active: bool)
signal sprint_toggled(active: bool)
signal crouch_toggled(active: bool)
signal sit_pressed
signal zoom_delta_requested(delta_zoom: float)
signal closeup_toggled
signal outfit_cycle_requested
signal weapon_cycle_requested
signal weather_toggle_requested

@onready var joystick_area: Control = $HUDRoot/JoystickArea
@onready var joystick_knob: Panel = $HUDRoot/JoystickArea/Knob
@onready var state_label: Label = $HUDRoot/InfoPanel/VBox/StateValue
@onready var outfit_btn: Button = $HUDRoot/TopToolbar/BtnOutfit
@onready var weapon_btn: Button = $HUDRoot/TopToolbar/BtnWeapon
@onready var weather_btn: Button = $HUDRoot/TopToolbar/BtnWeather
@onready var closeup_btn: Button = $HUDRoot/TopToolbar/BtnCloseup

@onready var btn_attack: Button = $HUDRoot/ActionCluster/BtnAttack
@onready var btn_shove: Button = $HUDRoot/ActionCluster/BtnShove
@onready var btn_aim: Button = $HUDRoot/ActionCluster/BtnAim
@onready var btn_sprint: Button = $HUDRoot/ActionCluster/BtnSprint
@onready var btn_crouch: Button = $HUDRoot/ActionCluster/BtnCrouch
@onready var btn_sit: Button = $HUDRoot/ActionCluster/BtnSit

@onready var btn_zoom_in: Button = $HUDRoot/TopToolbar/BtnZoomIn
@onready var btn_zoom_out: Button = $HUDRoot/TopToolbar/BtnZoomOut

var _joy_touch_id: int = -1
var _joy_active_mouse: bool = false
var _joy_max_radius: float = 54.0


func _ready() -> void:
	joystick_area.gui_input.connect(_on_joystick_gui_input)

	btn_attack.pressed.connect(func() -> void: attack_pressed.emit())
	btn_shove.pressed.connect(func() -> void: shove_pressed.emit())
	btn_aim.toggled.connect(func(v: bool) -> void: aim_toggled.emit(v))
	btn_sprint.toggled.connect(func(v: bool) -> void: sprint_toggled.emit(v))
	btn_crouch.toggled.connect(func(v: bool) -> void: crouch_toggled.emit(v))
	btn_sit.pressed.connect(func() -> void: sit_pressed.emit())

	btn_zoom_in.pressed.connect(func() -> void: zoom_delta_requested.emit(-1.5))
	btn_zoom_out.pressed.connect(func() -> void: zoom_delta_requested.emit(1.5))
	closeup_btn.pressed.connect(func() -> void: closeup_toggled.emit())
	outfit_btn.pressed.connect(func() -> void: outfit_cycle_requested.emit())
	weapon_btn.pressed.connect(func() -> void: weapon_cycle_requested.emit())
	weather_btn.pressed.connect(func() -> void: weather_toggle_requested.emit())

	_reset_knob()


func set_state_text(text: String) -> void:
	if is_instance_valid(state_label):
		state_label.text = text


func set_outfit_label(name_text: String) -> void:
	if is_instance_valid(outfit_btn):
		outfit_btn.text = "Roupa: " + name_text


func set_weapon_label(name_text: String) -> void:
	if is_instance_valid(weapon_btn):
		weapon_btn.text = "Arma: " + name_text


func set_weather_label(is_rainy: bool) -> void:
	if is_instance_valid(weather_btn):
		weather_btn.text = "Clima: Noite Chuvosa" if is_rainy else "Clima: Dia Nublado"


func set_closeup_label(is_close: bool) -> void:
	if is_instance_valid(closeup_btn):
		closeup_btn.text = "Câmera: Perto" if is_close else "Câmera: Zomboid"


func sync_crouch_toggle(active: bool) -> void:
	if is_instance_valid(btn_crouch):
		btn_crouch.set_pressed_no_signal(active)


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
