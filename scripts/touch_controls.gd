extends CanvasLayer

@export var only_on_touchscreen: bool = false
@export var normal_alpha: float = 0.72
@export var pressed_alpha: float = 1.0

@onready var _buttons: Array[TouchScreenButton] = [
	$HUDRoot/DPadAnchor/BtnUp,
	$HUDRoot/DPadAnchor/BtnDown,
	$HUDRoot/DPadAnchor/BtnLeft,
	$HUDRoot/DPadAnchor/BtnRight,
	$HUDRoot/ActionAnchor/BtnAction,
]


func _ready() -> void:
	for button in _buttons:
		button.visibility_mode = (
			TouchScreenButton.VISIBILITY_TOUCHSCREEN_ONLY
			if only_on_touchscreen
			else TouchScreenButton.VISIBILITY_ALWAYS
		)
		_set_button_alpha(button, normal_alpha)
		button.pressed.connect(_on_button_pressed.bind(button))
		button.released.connect(_on_button_released.bind(button))


func _on_button_pressed(button: TouchScreenButton) -> void:
	_set_button_alpha(button, pressed_alpha)


func _on_button_released(button: TouchScreenButton) -> void:
	_set_button_alpha(button, normal_alpha)


func _set_button_alpha(button: TouchScreenButton, alpha: float) -> void:
	button.modulate.a = alpha
