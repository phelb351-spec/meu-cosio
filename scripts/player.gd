extends CharacterBody2D

@export var speed: float = 280.0
@export var dash_speed: float = 650.0
@export var dash_duration: float = 0.15
@export var dash_cooldown: float = 0.45

@onready var visual: Node2D = $Visual

var facing_direction: Vector2 = Vector2.RIGHT
var _dash_timer: float = 0.0
var _cooldown_timer: float = 0.0


func _physics_process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	var input_direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if input_direction != Vector2.ZERO:
		facing_direction = input_direction.normalized()
		visual.rotation = facing_direction.angle()

	if Input.is_action_just_pressed("action") and _dash_timer <= 0.0 and _cooldown_timer <= 0.0:
		_dash_timer = dash_duration
		_cooldown_timer = dash_cooldown

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = facing_direction * dash_speed
	else:
		velocity = input_direction * speed

	move_and_slide()
