class_name ZomboidAnimator
extends Node

signal attack_hit_frame
signal shove_hit_frame
signal footstep_triggered

enum AnimState {
	IDLE,
	WALK,
	SPRINT,
	CROUCH_IDLE,
	CROUCH_WALK,
	AIM_IDLE,
	AIM_STRAFE,
	SWING,
	SHOVE,
	SIT,
}

@export var swing_duration: float = 0.42
@export var shove_duration: float = 0.36

var model: ZomboidCharacterModel
var current_state: AnimState = AnimState.IDLE

var _cycle_time: float = 0.0
var _idle_time: float = 0.0
var _prev_step_phase: float = 0.0

var _action_timer: float = 0.0
var _action_duration: float = 0.0
var _action_hit_emitted: bool = false
var _active_action: AnimState = AnimState.IDLE

var _pelvis_base_y: float = 0.90


func setup(character_model: ZomboidCharacterModel) -> void:
	model = character_model


func is_performing_action() -> bool:
	return _action_timer > 0.0


func trigger_swing() -> bool:
	if _action_timer > 0.0:
		return false
	_active_action = AnimState.SWING
	_action_duration = swing_duration
	_action_timer = swing_duration
	_action_hit_emitted = false
	return true


func trigger_shove() -> bool:
	if _action_timer > 0.0:
		return false
	_active_action = AnimState.SHOVE
	_action_duration = shove_duration
	_action_timer = shove_duration
	_action_hit_emitted = false
	return true


func get_state_name() -> String:
	match current_state:
		AnimState.IDLE:
			return "PARADO (IDLE)"
		AnimState.WALK:
			return "ANDANDO (WALK)"
		AnimState.SPRINT:
			return "CORRENDO (SPRINT)"
		AnimState.CROUCH_IDLE:
			return "AGACHADO (SNEAK)"
		AnimState.CROUCH_WALK:
			return "FURTIVO (SNEAK WALK)"
		AnimState.AIM_IDLE:
			return "MIRANDO (COMBAT)"
		AnimState.AIM_STRAFE:
			return "COMBATE (STRAFE)"
		AnimState.SWING:
			return "ATACANDO (SWING)"
		AnimState.SHOVE:
			return "EMPURRÃO (SHOVE)"
		AnimState.SIT:
			return "SENTADO (SIT)"
	return "IDLE"


func update_animation(
	delta: float,
	move_ratio: float,
	local_move: Vector2,
	is_sprinting: bool,
	is_crouching: bool,
	is_aiming: bool,
	is_sitting: bool
) -> void:
	if not is_instance_valid(model) or not is_instance_valid(model.pelvis):
		return

	_idle_time += delta

	# Atualiza temporizador de ações de combate (Swing / Shove)
	var action_progress := 0.0
	if _action_timer > 0.0:
		_action_timer = maxf(0.0, _action_timer - delta)
		action_progress = 1.0 - (_action_timer / maxf(_action_duration, 0.001))
		if _active_action == AnimState.SWING and not _action_hit_emitted and action_progress >= 0.38:
			_action_hit_emitted = true
			attack_hit_frame.emit()
		elif _active_action == AnimState.SHOVE and not _action_hit_emitted and action_progress >= 0.28:
			_action_hit_emitted = true
			shove_hit_frame.emit()

	# Decide estado principal de locomoção/postura
	var loco_state := _resolve_locomotion_state(move_ratio, is_sprinting, is_crouching, is_aiming, is_sitting)
	current_state = _active_action if _action_timer > 0.0 else loco_state

	# Avança ciclo de passada conforme velocidade
	var cadence := 0.0
	match loco_state:
		AnimState.WALK:
			cadence = 6.8 * maxf(move_ratio, 0.35)
		AnimState.SPRINT:
			cadence = 10.6 * maxf(move_ratio, 0.55)
		AnimState.CROUCH_WALK:
			cadence = 5.0 * maxf(move_ratio, 0.35)
		AnimState.AIM_STRAFE:
			cadence = 6.2 * maxf(move_ratio, 0.35)
		_:
			cadence = 0.0

	if cadence > 0.0:
		_cycle_time += delta * cadence
		var step_phase := sin(_cycle_time)
		if (_prev_step_phase <= 0.0 and step_phase > 0.0) or (_prev_step_phase >= 0.0 and step_phase < 0.0):
			footstep_triggered.emit()
		_prev_step_phase = step_phase

	# Constrói pose alvo de locomoção
	var pose := _create_neutral_pose()
	match loco_state:
		AnimState.IDLE:
			_pose_idle(pose)
		AnimState.WALK:
			_pose_walk(pose, move_ratio)
		AnimState.SPRINT:
			_pose_sprint(pose, move_ratio)
		AnimState.CROUCH_IDLE:
			_pose_crouch_idle(pose)
		AnimState.CROUCH_WALK:
			_pose_crouch_walk(pose, move_ratio)
		AnimState.AIM_IDLE:
			_pose_aim_idle(pose)
		AnimState.AIM_STRAFE:
			_pose_aim_strafe(pose, local_move, move_ratio)
		AnimState.SIT:
			_pose_sit(pose)

	# Sobrepõe ações de tronco/braços (Swing ou Shove) mantendo as pernas vivas!
	var trail_alpha := 0.0
	if _action_timer > 0.0:
		if _active_action == AnimState.SWING:
			trail_alpha = _overlay_swing(pose, action_progress)
		elif _active_action == AnimState.SHOVE:
			_overlay_shove(pose, action_progress)

	model.set_swing_trail_alpha(trail_alpha)

	# Interpolação suave (mais rápida durante ataques/empurrão)
	var blend_rate := 24.0 if _action_timer > 0.0 else 12.5
	var weight := 1.0 - exp(-blend_rate * delta)
	_apply_pose(pose, weight)


func _resolve_locomotion_state(
	move_ratio: float,
	is_sprinting: bool,
	is_crouching: bool,
	is_aiming: bool,
	is_sitting: bool
) -> AnimState:
	if is_sitting and move_ratio < 0.08:
		return AnimState.SIT
	if is_aiming:
		return AnimState.AIM_STRAFE if move_ratio > 0.08 else AnimState.AIM_IDLE
	if is_crouching:
		return AnimState.CROUCH_WALK if move_ratio > 0.08 else AnimState.CROUCH_IDLE
	if move_ratio > 0.08:
		return AnimState.SPRINT if is_sprinting else AnimState.WALK
	return AnimState.IDLE


func _create_neutral_pose() -> Dictionary:
	return {
		"pelvis_pos": Vector3(0.0, _pelvis_base_y, 0.0),
		"pelvis_rot": Vector3.ZERO,
		"spine_rot": Vector3.ZERO,
		"chest_rot": Vector3.ZERO,
		"head_rot": Vector3.ZERO,
		"backpack_rot": Vector3.ZERO,
		"shoulder_l": Vector3.ZERO,
		"forearm_l": Vector3.ZERO,
		"shoulder_r": Vector3.ZERO,
		"forearm_r": Vector3.ZERO,
		"hip_l": Vector3.ZERO,
		"shin_l": Vector3.ZERO,
		"foot_l": Vector3.ZERO,
		"hip_r": Vector3.ZERO,
		"shin_r": Vector3.ZERO,
		"foot_r": Vector3.ZERO,
		"weapon_rot": Vector3.ZERO,
		"shadow_scale": 1.0,
	}


func _pose_idle(p: Dictionary) -> void:
	var breath := sin(_idle_time * 2.2)
	var look := sin(_idle_time * 0.55) * 0.14

	p["pelvis_pos"] = Vector3(0.0, _pelvis_base_y + breath * 0.006, 0.0)
	p["pelvis_rot"] = Vector3(0.0, 0.05, 0.015 * sin(_idle_time * 0.9))
	p["spine_rot"] = Vector3(-0.04 + breath * 0.012, -0.04, 0.0)
	p["chest_rot"] = Vector3(-0.03 + breath * 0.018, -0.03, 0.0)
	p["head_rot"] = Vector3(0.04 - breath * 0.01, look, 0.0)

	# Postura relaxada de sobrevivente (braços levemente afastados e cotovelos dobrados)
	p["shoulder_l"] = Vector3(0.08, 0.0, -0.10 - breath * 0.015)
	p["forearm_l"] = Vector3(0.26, 0.0, 0.0)
	p["shoulder_r"] = Vector3(0.14, 0.0, 0.10 + breath * 0.015)
	p["forearm_r"] = Vector3(0.36, 0.0, 0.0)
	p["weapon_rot"] = Vector3(0.18, 0.0, 0.0)

	# Base natural com leve abertura dos pés
	p["hip_l"] = Vector3(0.04, 0.06, -0.03)
	p["shin_l"] = Vector3(-0.08, 0.0, 0.0)
	p["foot_l"] = Vector3(0.04, 0.0, 0.0)
	p["hip_r"] = Vector3(-0.04, -0.06, 0.03)
	p["shin_r"] = Vector3(-0.06, 0.0, 0.0)
	p["foot_r"] = Vector3(0.10, 0.0, 0.0)


func _pose_walk(p: Dictionary, ratio: float) -> void:
	var s := sin(_cycle_time)
	var c := cos(_cycle_time)
	var amp := clampf(ratio, 0.4, 1.0)
	var bob := absf(s) * 0.038 * amp

	p["pelvis_pos"] = Vector3(s * 0.018 * amp, _pelvis_base_y - 0.025 + bob, 0.0)
	p["pelvis_rot"] = Vector3(-0.03, s * 0.12 * amp, -c * 0.035 * amp)
	p["spine_rot"] = Vector3(-0.08 * amp, -s * 0.08 * amp, 0.0)
	p["chest_rot"] = Vector3(-0.05 * amp, -s * 0.11 * amp, 0.0)
	p["head_rot"] = Vector3(0.10 * amp, s * 0.06 * amp, 0.0)
	p["backpack_rot"] = Vector3(-bob * 0.9, 0.0, s * 0.04)

	# Pernas (ciclo natural com flexão de joelho na fase de retorno)
	var leg_l := s * 0.48 * amp
	var leg_r := -s * 0.48 * amp
	var knee_l := -maxf(0.0, -c) * 0.68 * amp - 0.08
	var knee_r := -maxf(0.0, c) * 0.68 * amp - 0.08

	p["hip_l"] = Vector3(leg_l, 0.0, -0.02)
	p["shin_l"] = Vector3(knee_l, 0.0, 0.0)
	p["foot_l"] = Vector3(-leg_l * 0.35 - knee_l * 0.35, 0.0, 0.0)

	p["hip_r"] = Vector3(leg_r, 0.0, 0.02)
	p["shin_r"] = Vector3(knee_r, 0.0, 0.0)
	p["foot_r"] = Vector3(-leg_r * 0.35 - knee_r * 0.35, 0.0, 0.0)

	# Braços em contra-fase (braço da arma mais controlado, igual Project Zomboid)
	p["shoulder_l"] = Vector3(-s * 0.42 * amp + 0.06, 0.0, -0.09)
	p["forearm_l"] = Vector3(0.32 + maxf(0.0, -s) * 0.28 * amp, 0.0, 0.0)

	p["shoulder_r"] = Vector3(s * 0.32 * amp + 0.10, 0.0, 0.10)
	p["forearm_r"] = Vector3(0.42 + maxf(0.0, s) * 0.22 * amp, 0.0, 0.0)
	p["weapon_rot"] = Vector3(0.22, 0.0, 0.0)


func _pose_sprint(p: Dictionary, ratio: float) -> void:
	var s := sin(_cycle_time)
	var c := cos(_cycle_time)
	var amp := clampf(ratio, 0.6, 1.0)
	var bob := absf(s) * 0.075 * amp

	p["pelvis_pos"] = Vector3(s * 0.024 * amp, _pelvis_base_y - 0.06 + bob, 0.0)
	p["pelvis_rot"] = Vector3(-0.08, s * 0.18 * amp, -c * 0.05 * amp)
	p["spine_rot"] = Vector3(-0.22 * amp, -s * 0.12 * amp, 0.0)
	p["chest_rot"] = Vector3(-0.14 * amp, -s * 0.18 * amp, 0.0)
	p["head_rot"] = Vector3(0.30 * amp, s * 0.08 * amp, 0.0)
	p["backpack_rot"] = Vector3(-bob * 1.4, 0.0, s * 0.07)

	var leg_l := s * 0.78 * amp
	var leg_r := -s * 0.78 * amp
	var knee_l := -maxf(0.0, -c) * 1.18 * amp - 0.14
	var knee_r := -maxf(0.0, c) * 1.18 * amp - 0.14

	p["hip_l"] = Vector3(leg_l, 0.0, -0.02)
	p["shin_l"] = Vector3(knee_l, 0.0, 0.0)
	p["foot_l"] = Vector3(-leg_l * 0.30 - knee_l * 0.25, 0.0, 0.0)

	p["hip_r"] = Vector3(leg_r, 0.0, 0.02)
	p["shin_r"] = Vector3(knee_r, 0.0, 0.0)
	p["foot_r"] = Vector3(-leg_r * 0.30 - knee_r * 0.25, 0.0, 0.0)

	# Braços bombeando dobrados
	p["shoulder_l"] = Vector3(-s * 0.75 * amp + 0.14, 0.0, -0.14)
	p["forearm_l"] = Vector3(1.18 + maxf(0.0, -s) * 0.30, 0.0, 0.0)

	p["shoulder_r"] = Vector3(s * 0.58 * amp + 0.18, 0.0, 0.14)
	p["forearm_r"] = Vector3(1.10 + maxf(0.0, s) * 0.25, 0.0, 0.0)
	p["weapon_rot"] = Vector3(0.45, 0.0, 0.0)


func _pose_crouch_idle(p: Dictionary) -> void:
	var breath := sin(_idle_time * 2.4)
	var look := sin(_idle_time * 0.7) * 0.18

	p["pelvis_pos"] = Vector3(0.0, _pelvis_base_y - 0.24 + breath * 0.008, 0.02)
	p["pelvis_rot"] = Vector3(-0.08, 0.06, 0.0)
	p["spine_rot"] = Vector3(-0.26 + breath * 0.015, -0.04, 0.0)
	p["chest_rot"] = Vector3(-0.18 + breath * 0.015, -0.04, 0.0)
	p["head_rot"] = Vector3(0.38, look, 0.0)
	p["shadow_scale"] = 1.12

	# Joelhos bem dobrados com pés firmes no chão
	p["hip_l"] = Vector3(0.68, 0.10, -0.08)
	p["shin_l"] = Vector3(-1.12, 0.0, 0.0)
	p["foot_l"] = Vector3(0.44, 0.0, 0.0)

	p["hip_r"] = Vector3(0.54, -0.10, 0.08)
	p["shin_r"] = Vector3(-0.98, 0.0, 0.0)
	p["foot_r"] = Vector3(0.44, 0.0, 0.0)

	# Braços recolhidos em postura furtiva (icônica do Zomboid)
	p["shoulder_l"] = Vector3(0.38, 0.0, -0.18)
	p["forearm_l"] = Vector3(0.88, 0.0, 0.0)
	p["shoulder_r"] = Vector3(0.34, 0.0, 0.18)
	p["forearm_r"] = Vector3(0.82, 0.0, 0.0)
	p["weapon_rot"] = Vector3(0.30, 0.0, 0.0)


func _pose_crouch_walk(p: Dictionary, ratio: float) -> void:
	_pose_crouch_idle(p)
	var s := sin(_cycle_time)
	var c := cos(_cycle_time)
	var amp := clampf(ratio, 0.4, 1.0)
	var bob := absf(s) * 0.028 * amp

	p["pelvis_pos"] = Vector3(s * 0.025 * amp, _pelvis_base_y - 0.25 + bob, 0.02)
	p["pelvis_rot"] = Vector3(-0.10, s * 0.12 * amp, -c * 0.04 * amp)
	p["spine_rot"] = Vector3(-0.28, -s * 0.08 * amp, 0.0)
	p["chest_rot"] = Vector3(-0.18, -s * 0.10 * amp, 0.0)
	p["head_rot"] = Vector3(0.42, s * 0.06 * amp, 0.0)

	p["hip_l"] = Vector3(0.64 + s * 0.34 * amp, 0.06, -0.07)
	p["shin_l"] = Vector3(-1.05 - maxf(0.0, -c) * 0.36 * amp, 0.0, 0.0)
	p["foot_l"] = Vector3(0.42 - s * 0.18 * amp, 0.0, 0.0)

	p["hip_r"] = Vector3(0.64 - s * 0.34 * amp, -0.06, 0.07)
	p["shin_r"] = Vector3(-1.05 - maxf(0.0, c) * 0.36 * amp, 0.0, 0.0)
	p["foot_r"] = Vector3(0.42 + s * 0.18 * amp, 0.0, 0.0)

	p["shoulder_l"] = Vector3(0.36 - s * 0.22 * amp, 0.0, -0.18)
	p["forearm_l"] = Vector3(0.92, 0.0, 0.0)
	p["shoulder_r"] = Vector3(0.32 + s * 0.18 * amp, 0.0, 0.18)
	p["forearm_r"] = Vector3(0.86, 0.0, 0.0)


func _pose_aim_idle(p: Dictionary) -> void:
	var breath := sin(_idle_time * 3.0)

	# Postura atlética lateral clássica de combate do Project Zomboid!
	p["pelvis_pos"] = Vector3(0.0, _pelvis_base_y - 0.07 + breath * 0.008, 0.0)
	p["pelvis_rot"] = Vector3(-0.04, -0.22, 0.0)
	p["spine_rot"] = Vector3(-0.10, -0.14, 0.0)
	p["chest_rot"] = Vector3(-0.06 + breath * 0.015, -0.26, 0.0)
	# Cabeça olhando fixamente para a mira (-Z)
	p["head_rot"] = Vector3(0.14, 0.54, 0.0)
	p["shadow_scale"] = 1.06

	# Base firme de combate
	p["hip_l"] = Vector3(0.28, 0.14, -0.08)
	p["shin_l"] = Vector3(-0.36, 0.0, 0.0)
	p["foot_l"] = Vector3(0.10, 0.0, 0.0)

	p["hip_r"] = Vector3(-0.14, -0.12, 0.08)
	p["shin_r"] = Vector3(-0.26, 0.0, 0.0)
	p["foot_r"] = Vector3(0.32, 0.0, 0.0)

	# Arma erguida pronta para golpear / mirar (postura tática 2 mãos na pistola — EXATO 89zxyi.png!)
	if model.weapon_type == ZomboidCharacterModel.WeaponType.UNARMED:
		p["shoulder_l"] = Vector3(0.85, -0.20, -0.22)
		p["forearm_l"] = Vector3(1.15, 0.0, 0.0)
		p["shoulder_r"] = Vector3(0.75, 0.25, 0.22)
		p["forearm_r"] = Vector3(1.25, 0.0, 0.0)
	elif model.weapon_type == ZomboidCharacterModel.WeaponType.PISTOL_SUPPRESSED:
		p["pelvis_rot"] = Vector3(-0.02, -0.06, 0.0)
		p["chest_rot"] = Vector3(-0.04 + breath * 0.01, -0.06, 0.0)
		p["head_rot"] = Vector3(0.06, 0.08, 0.0)
		# Ambos os braços convergindo para o centro (empunhadura tática de 2 mãos estilo 89zxyi.png!)
		p["shoulder_l"] = Vector3(1.32, -0.22, -0.26)
		p["forearm_l"] = Vector3(0.24, 0.0, 0.0)
		p["shoulder_r"] = Vector3(1.36 + breath * 0.012, 0.16, 0.20)
		p["forearm_r"] = Vector3(0.18, 0.0, 0.0)
		# Cancela a rotação X do braço (+1.54 rad) para o silenciador apontar 100% HORIZONTAL para frente (-Z)!
		p["weapon_rot"] = Vector3(-1.54, -0.14, 0.0)
	else:
		p["shoulder_l"] = Vector3(0.68, -0.35, -0.18)
		p["forearm_l"] = Vector3(0.95, 0.0, 0.0)
		p["shoulder_r"] = Vector3(1.15 + breath * 0.03, -0.25, 0.42)
		p["forearm_r"] = Vector3(1.18, 0.0, 0.0)
		p["weapon_rot"] = Vector3(-0.55, 0.0, -0.20)


func _pose_aim_strafe(p: Dictionary, local_move: Vector2, ratio: float) -> void:
	_pose_aim_idle(p)
	var s := sin(_cycle_time)
	var c := cos(_cycle_time)
	var amp := clampf(ratio, 0.4, 1.0)

	# local_move.y > 0 => avançando para frente; < 0 => recuando (kiting de zumbis!)
	# local_move.x > 0 => strafe direita; < 0 => strafe esquerda
	var fwd := clampf(local_move.y, -1.0, 1.0)
	var lat := clampf(local_move.x, -1.0, 1.0)
	var dir_sign := -1.0 if fwd < -0.15 else 1.0

	var bob := absf(s) * 0.032 * amp
	p["pelvis_pos"] = Vector3(lat * 0.03, _pelvis_base_y - 0.08 + bob, 0.0)

	var stride_fb := s * 0.44 * amp * (absf(fwd) * dir_sign)
	var stride_lr := s * 0.28 * amp * absf(lat)

	p["hip_l"] = Vector3(0.22 + stride_fb, 0.10, -0.08 - stride_lr)
	p["shin_l"] = Vector3(-0.34 - maxf(0.0, -c * dir_sign) * 0.48 * amp, 0.0, 0.0)
	p["foot_l"] = Vector3(0.14 - stride_fb * 0.3, 0.0, 0.0)

	p["hip_r"] = Vector3(-0.08 - stride_fb, -0.10, 0.08 + stride_lr)
	p["shin_r"] = Vector3(-0.30 - maxf(0.0, c * dir_sign) * 0.48 * amp, 0.0, 0.0)
	p["foot_r"] = Vector3(0.26 + stride_fb * 0.3, 0.0, 0.0)

	# Inclinação leve de recuo ao andar para trás mirando
	if fwd < -0.2:
		p["spine_rot"] = p["spine_rot"] + Vector3(0.08 * amp, 0.0, 0.0)


func _pose_sit(p: Dictionary) -> void:
	var breath := sin(_idle_time * 1.9)
	var look := sin(_idle_time * 0.42) * 0.22

	# Sentado no chão com pernas cruzadas (igual a sobrevivente no centro da Foto 1!)
	p["pelvis_pos"] = Vector3(0.0, 0.22, 0.0)
	p["pelvis_rot"] = Vector3(0.14, 0.0, 0.0)
	p["spine_rot"] = Vector3(-0.16 + breath * 0.015, 0.0, 0.0)
	p["chest_rot"] = Vector3(-0.10 + breath * 0.018, 0.0, 0.0)
	p["head_rot"] = Vector3(0.14, look, 0.0)
	p["shadow_scale"] = 1.32

	# Pernas cruzadas recolhidas (igual à sobrevivente sentada no centro da Foto 1!)
	p["hip_l"] = Vector3(1.26, 0.52, -0.24)
	p["shin_l"] = Vector3(-1.82, -0.45, 0.0)
	p["foot_l"] = Vector3(0.28, 0.0, 0.0)

	p["hip_r"] = Vector3(1.22, -0.52, 0.24)
	p["shin_r"] = Vector3(-1.76, 0.45, 0.0)
	p["foot_r"] = Vector3(0.28, 0.0, 0.0)

	# Mãos descansando no colo/joelhos
	p["shoulder_l"] = Vector3(0.45, -0.20, -0.18)
	p["forearm_l"] = Vector3(0.75, 0.0, 0.0)
	p["shoulder_r"] = Vector3(0.45, 0.20, 0.18)
	p["forearm_r"] = Vector3(0.75, 0.0, 0.0)
	p["weapon_rot"] = Vector3(0.45, 0.35, 0.0)


func _overlay_swing(p: Dictionary, t: float) -> float:
	# 3 fases: 0.00-0.28 Wind-up | 0.28-0.56 Strike | 0.56-1.00 Recovery
	var trail_alpha := 0.0
	if t < 0.28:
		var k := _ease_out(t / 0.28)
		p["spine_rot"] = Vector3(-0.08, lerpf(-0.10, -0.35, k), 0.0)
		p["chest_rot"] = Vector3(-0.06, lerpf(-0.25, -0.78, k), 0.0)
		p["head_rot"] = Vector3(0.12, lerpf(0.35, 0.82, k), 0.0)
		p["shoulder_r"] = Vector3(lerpf(1.0, 1.45, k), lerpf(-0.2, -0.65, k), lerpf(0.35, 0.72, k))
		p["forearm_r"] = Vector3(lerpf(1.0, 1.35, k), 0.0, 0.0)
		p["shoulder_l"] = Vector3(0.65, -0.35, -0.22)
		p["forearm_l"] = Vector3(0.95, 0.0, 0.0)
		p["weapon_rot"] = Vector3(-0.65, 0.0, -0.25)
	elif t < 0.58:
		var k := _ease_in_out((t - 0.28) / 0.30)
		trail_alpha = sin(k * PI) * 0.48
		p["pelvis_pos"] = p["pelvis_pos"] + Vector3(0.0, -0.03 * sin(k * PI), -0.08 * sin(k * PI))
		p["spine_rot"] = Vector3(-0.16, lerpf(-0.35, 0.34, k), 0.0)
		p["chest_rot"] = Vector3(-0.14, lerpf(-0.78, 0.76, k), 0.0)
		p["head_rot"] = Vector3(0.16, lerpf(0.82, -0.58, k), 0.0)
		p["shoulder_r"] = Vector3(lerpf(1.45, 1.15, k), lerpf(-0.65, 0.95, k), lerpf(0.72, -0.25, k))
		p["forearm_r"] = Vector3(lerpf(1.35, 0.24, k), 0.0, 0.0)
		p["shoulder_l"] = Vector3(lerpf(0.65, 0.25, k), lerpf(-0.35, 0.35, k), -0.30)
		p["forearm_l"] = Vector3(0.85, 0.0, 0.0)
		p["weapon_rot"] = Vector3(lerpf(-0.65, 0.35, k), 0.0, lerpf(-0.25, 0.35, k))
	else:
		var k := _ease_out((t - 0.58) / 0.42)
		p["spine_rot"] = Vector3(-0.12, lerpf(0.34, -0.10, k), 0.0)
		p["chest_rot"] = Vector3(-0.08, lerpf(0.76, -0.20, k), 0.0)
		p["head_rot"] = Vector3(0.14, lerpf(-0.58, 0.30, k), 0.0)
		p["shoulder_r"] = Vector3(lerpf(1.15, 0.85, k), lerpf(0.95, -0.10, k), lerpf(-0.25, 0.25, k))
		p["forearm_r"] = Vector3(lerpf(0.24, 0.85, k), 0.0, 0.0)
		p["shoulder_l"] = Vector3(lerpf(0.25, 0.50, k), 0.0, -0.18)
		p["forearm_l"] = Vector3(0.75, 0.0, 0.0)
		p["weapon_rot"] = Vector3(lerpf(0.35, -0.20, k), 0.0, 0.0)
	return trail_alpha


func _overlay_shove(p: Dictionary, t: float) -> void:
	# Empurrão clássico com a barra de espaço no Project Zomboid!
	if t < 0.22:
		var k := _ease_out(t / 0.22)
		p["spine_rot"] = Vector3(lerpf(-0.06, 0.06, k), 0.0, 0.0)
		p["chest_rot"] = Vector3(0.04, 0.0, 0.0)
		p["shoulder_l"] = Vector3(lerpf(0.3, 0.15, k), 0.0, -0.28)
		p["forearm_l"] = Vector3(lerpf(0.5, 1.55, k), 0.0, 0.0)
		p["shoulder_r"] = Vector3(lerpf(0.3, 0.15, k), 0.0, 0.28)
		p["forearm_r"] = Vector3(lerpf(0.5, 1.55, k), 0.0, 0.0)
	elif t < 0.56:
		var k := _ease_out((t - 0.22) / 0.34)
		p["pelvis_pos"] = p["pelvis_pos"] + Vector3(0.0, -0.04 * sin(k * PI), -0.11 * sin(k * PI))
		p["spine_rot"] = Vector3(lerpf(0.06, -0.22, k), 0.0, 0.0)
		p["chest_rot"] = Vector3(lerpf(0.04, -0.16, k), 0.0, 0.0)
		p["head_rot"] = Vector3(0.28, 0.0, 0.0)
		p["shoulder_l"] = Vector3(lerpf(0.15, 1.48, k), -0.14, -0.16)
		p["forearm_l"] = Vector3(lerpf(1.55, 0.14, k), 0.0, 0.0)
		p["shoulder_r"] = Vector3(lerpf(0.15, 1.48, k), 0.14, 0.16)
		p["forearm_r"] = Vector3(lerpf(1.55, 0.14, k), 0.0, 0.0)
		p["weapon_rot"] = Vector3(0.35, 0.0, 0.85)
	else:
		var k := _ease_out((t - 0.56) / 0.44)
		p["spine_rot"] = Vector3(lerpf(-0.22, -0.06, k), 0.0, 0.0)
		p["chest_rot"] = Vector3(lerpf(-0.16, -0.04, k), 0.0, 0.0)
		p["shoulder_l"] = Vector3(lerpf(1.48, 0.25, k), 0.0, -0.14)
		p["forearm_l"] = Vector3(lerpf(0.14, 0.55, k), 0.0, 0.0)
		p["shoulder_r"] = Vector3(lerpf(1.48, 0.25, k), 0.0, 0.14)
		p["forearm_r"] = Vector3(lerpf(0.14, 0.55, k), 0.0, 0.0)
		p["weapon_rot"] = Vector3(lerpf(0.35, 0.15, k), 0.0, lerpf(0.85, 0.0, k))


func _apply_pose(p: Dictionary, w: float) -> void:
	model.pelvis.position = model.pelvis.position.lerp(p["pelvis_pos"], w)
	model.pelvis.rotation = model.pelvis.rotation.lerp(p["pelvis_rot"], w)
	model.spine.rotation = model.spine.rotation.lerp(p["spine_rot"], w)
	model.chest.rotation = model.chest.rotation.lerp(p["chest_rot"], w)
	model.head.rotation = model.head.rotation.lerp(p["head_rot"], w)
	if is_instance_valid(model.backpack_node):
		model.backpack_node.rotation = model.backpack_node.rotation.lerp(p["backpack_rot"], w)

	model.shoulder_l.rotation = model.shoulder_l.rotation.lerp(p["shoulder_l"], w)
	model.forearm_l.rotation = model.forearm_l.rotation.lerp(p["forearm_l"], w)
	model.shoulder_r.rotation = model.shoulder_r.rotation.lerp(p["shoulder_r"], w)
	model.forearm_r.rotation = model.forearm_r.rotation.lerp(p["forearm_r"], w)

	model.hip_l.rotation = model.hip_l.rotation.lerp(p["hip_l"], w)
	model.shin_l.rotation = model.shin_l.rotation.lerp(p["shin_l"], w)
	model.foot_l.rotation = model.foot_l.rotation.lerp(p["foot_l"], w)

	model.hip_r.rotation = model.hip_r.rotation.lerp(p["hip_r"], w)
	model.shin_r.rotation = model.shin_r.rotation.lerp(p["shin_r"], w)
	model.foot_r.rotation = model.foot_r.rotation.lerp(p["foot_r"], w)

	if is_instance_valid(model.weapon_socket):
		model.weapon_socket.rotation = model.weapon_socket.rotation.lerp(p["weapon_rot"], w)

	if is_instance_valid(model.ground_shadow):
		var target_scale := Vector3.ONE * float(p["shadow_scale"])
		model.ground_shadow.scale = model.ground_shadow.scale.lerp(target_scale, w)


func _ease_out(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - c) * (1.0 - c)


func _ease_in_out(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)
