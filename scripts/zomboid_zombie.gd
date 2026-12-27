@tool
class_name ZomboidZombie
extends CharacterBody3D

signal attacked_player(damage: float)
signal died(zombie: ZomboidZombie)

enum AIState {
	IDLE,
	WANDER,
	CHASE,
	ATTACK,
	KNOCKED_DOWN,
	DEAD,
}

@export var max_hp: float = 100.0
@export var walk_speed: float = 1.02
@export var chase_speed: float = 1.85
@export var sight_range: float = 11.5
@export var attack_range: float = 1.28

var hp: float = 100.0
var ai_state: AIState = AIState.WANDER
var target_player: Node3D
var _visual_seed: int = 0

var _rig: Node3D
var _shadow: MeshInstance3D
var _pelvis: Node3D
var _spine: Node3D
var _chest: Node3D
var _head: Node3D
var _shoulder_l: Node3D
var _forearm_l: Node3D
var _shoulder_r: Node3D
var _forearm_r: Node3D
var _hip_l: Node3D
var _shin_l: Node3D
var _hip_r: Node3D
var _shin_r: Node3D
var _blood_pool: MeshInstance3D
var _body_mats: Array[StandardMaterial3D] = []

var _facing_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var _wander_dir: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _attack_cooldown: float = 0.0
var _anim_phase: float = 0.0
var _flash_timer: float = 0.0
var _investigate_pos: Vector3 = Vector3.ZERO
var _has_investigate: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2 | 4 | 8
	_visual_seed = int(abs(position.x * 37.0 + position.z * 91.0)) + 7
	_rng.seed = _visual_seed
	hp = max_hp
	_anim_phase = _rng.randf_range(0.0, TAU)
	_facing_dir = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
	_build_organic_zombie()


func hear_noise(origin: Vector3, radius: float) -> void:
	if ai_state == AIState.DEAD or ai_state == AIState.KNOCKED_DOWN:
		return
	if global_position.distance_to(origin) <= radius:
		_investigate_pos = origin
		_has_investigate = true
		if ai_state == AIState.IDLE or ai_state == AIState.WANDER:
			ai_state = AIState.CHASE


func apply_damage(amount: float, knock_dir: Vector3, knock_down: bool) -> void:
	if ai_state == AIState.DEAD:
		return
	var eff_dmg := amount * (1.8 if ai_state == AIState.KNOCKED_DOWN else 1.0)
	hp -= eff_dmg
	_flash_timer = 0.16

	var push := Vector3(knock_dir.x, 0.0, knock_dir.z).normalized()
	velocity.x = push.x * (4.8 if knock_down else 2.8)
	velocity.z = push.z * (4.8 if knock_down else 2.8)

	if hp <= 0.0:
		ai_state = AIState.DEAD
		collision_layer = 0
		collision_mask = 0
		if is_instance_valid(_blood_pool):
			_blood_pool.visible = true
		died.emit(self)
	elif knock_down:
		ai_state = AIState.KNOCKED_DOWN
		_state_timer = 3.0


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		for m in _body_mats:
			m.emission_enabled = _flash_timer > 0.0
			m.emission = Color(0.65, 0.10, 0.08)
			m.emission_energy_multiplier = (_flash_timer / 0.16) * 0.65

	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta

	var move_dir := Vector3.ZERO
	var speed := 0.0

	match ai_state:
		AIState.DEAD:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))
			_update_zombie_animation(delta, 0.0)
			return
		AIState.KNOCKED_DOWN:
			_state_timer -= delta
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * delta))
			move_and_slide()
			if _state_timer <= 0.0:
				ai_state = AIState.CHASE
			_update_zombie_animation(delta, 0.0)
			return
		AIState.IDLE, AIState.WANDER:
			_check_player_detection()
			_state_timer -= delta
			if _state_timer <= 0.0:
				if ai_state == AIState.IDLE:
					ai_state = AIState.WANDER
					_state_timer = _rng.randf_range(2.0, 4.5)
					_wander_dir = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
				else:
					ai_state = AIState.IDLE
					_state_timer = _rng.randf_range(1.2, 3.0)
					_wander_dir = Vector3.ZERO
			if ai_state == AIState.WANDER:
				move_dir = _wander_dir
				speed = walk_speed
		AIState.CHASE:
			var chase_target := _get_chase_point()
			if chase_target == Vector3.INF:
				ai_state = AIState.IDLE
				_state_timer = 1.5
			else:
				var to_t := chase_target - global_position
				to_t.y = 0.0
				var dist := to_t.length()
				if is_instance_valid(target_player) and target_player.visible and global_position.distance_to(target_player.global_position) <= attack_range:
					ai_state = AIState.ATTACK
					_state_timer = 0.48
				elif dist > 0.5:
					move_dir = to_t / dist
					speed = chase_speed
				else:
					_has_investigate = false
					ai_state = AIState.IDLE
					_state_timer = 1.5
		AIState.ATTACK:
			_state_timer -= delta
			if is_instance_valid(target_player):
				var to_p := target_player.global_position - global_position
				to_p.y = 0.0
				if to_p.length_squared() > 0.01:
					_facing_dir = to_p.normalized()
			if _state_timer <= 0.22 and _attack_cooldown <= 0.0:
				_attack_cooldown = 1.35
				if is_instance_valid(target_player) and target_player.visible and global_position.distance_to(target_player.global_position) <= attack_range + 0.35:
					attacked_player.emit(12.0)
			if _state_timer <= 0.0:
				ai_state = AIState.CHASE

	var target_vel := move_dir * speed
	velocity.x = lerpf(velocity.x, target_vel.x, 1.0 - exp(-7.5 * delta))
	velocity.z = lerpf(velocity.z, target_vel.z, 1.0 - exp(-7.5 * delta))
	velocity.y = 0.0
	move_and_slide()

	if move_dir.length_squared() > 0.02:
		_facing_dir = _facing_dir.lerp(move_dir.normalized(), 1.0 - exp(-6.0 * delta)).normalized()

	var yaw := atan2(-_facing_dir.x, -_facing_dir.z)
	if is_instance_valid(_rig):
		_rig.rotation.y = lerp_angle(_rig.rotation.y, yaw, 1.0 - exp(-8.0 * delta))

	_update_zombie_animation(delta, Vector2(velocity.x, velocity.z).length())


func _check_player_detection() -> void:
	if not is_instance_valid(target_player) or not target_player.visible:
		return
	var dist := global_position.distance_to(target_player.global_position)
	var eff_range := sight_range
	if target_player.get("is_crouching"):
		eff_range *= 0.52
	elif target_player.get("is_sprinting"):
		eff_range *= 1.35
	if dist <= eff_range:
		ai_state = AIState.CHASE


func _get_chase_point() -> Vector3:
	if is_instance_valid(target_player) and target_player.visible:
		if global_position.distance_to(target_player.global_position) <= sight_range * 1.45:
			return target_player.global_position
	if _has_investigate:
		return _investigate_pos
	return Vector3.INF


func _update_zombie_animation(delta: float, spd: float) -> void:
	if not is_instance_valid(_pelvis):
		return
	var w := 1.0 - exp(-10.0 * delta)

	if ai_state == AIState.DEAD or ai_state == AIState.KNOCKED_DOWN:
		_pelvis.position = _pelvis.position.lerp(Vector3(0.0, 0.16, 0.0), w)
		_pelvis.rotation = _pelvis.rotation.lerp(Vector3(1.52, 0.0, 0.18), w)
		_spine.rotation = _spine.rotation.lerp(Vector3(0.0, 0.0, 0.0), w)
		_chest.rotation = _chest.rotation.lerp(Vector3(0.0, 0.0, 0.0), w)
		_shoulder_l.rotation = _shoulder_l.rotation.lerp(Vector3(0.35, 0.0, -0.62), w)
		_forearm_l.rotation = _forearm_l.rotation.lerp(Vector3(0.45, 0.0, 0.0), w)
		_shoulder_r.rotation = _shoulder_r.rotation.lerp(Vector3(0.22, 0.0, 0.54), w)
		_forearm_r.rotation = _forearm_r.rotation.lerp(Vector3(0.55, 0.0, 0.0), w)
		_hip_l.rotation = _hip_l.rotation.lerp(Vector3(-0.08, 0.0, -0.18), w)
		_shin_l.rotation = _shin_l.rotation.lerp(Vector3(-0.22, 0.0, 0.0), w)
		_hip_r.rotation = _hip_r.rotation.lerp(Vector3(0.14, 0.0, 0.22), w)
		_shin_r.rotation = _shin_r.rotation.lerp(Vector3(-0.35, 0.0, 0.0), w)
		return

	_anim_phase += delta * (3.0 + spd * 2.9)
	var s := sin(_anim_phase)
	var c := cos(_anim_phase)
	var chasing := ai_state == AIState.CHASE or ai_state == AIState.ATTACK
	var limp := 0.12 if (_visual_seed % 2 == 0) else -0.10

	var bob := absf(s) * 0.042 * clampf(spd, 0.15, 1.0)
	_pelvis.position = _pelvis.position.lerp(Vector3(s * 0.032, 0.88 - 0.04 + bob, 0.0), w)
	_pelvis.rotation = _pelvis.rotation.lerp(Vector3(-0.08, s * 0.13, c * 0.08 + limp * 0.4), w)

	var hunch := -0.28 if chasing else -0.16
	_spine.rotation = _spine.rotation.lerp(Vector3(hunch * 0.6, -s * 0.08, limp), w)
	_chest.rotation = _chest.rotation.lerp(Vector3(hunch * 0.55, -s * 0.12, -limp * 0.4), w)
	_head.rotation = _head.rotation.lerp(Vector3(0.26, sin(_anim_phase * 0.48) * 0.20, 0.18 * signf(limp)), w)

	# Braços articulados orgânicos (esticados com cotovelos levemente dobrados ao perseguir!)
	if chasing:
		var reach := 1.48 if ai_state == AIState.ATTACK else 1.15
		_shoulder_l.rotation = _shoulder_l.rotation.lerp(Vector3(reach + s * 0.18, -0.14, -0.16), w)
		_forearm_l.rotation = _forearm_l.rotation.lerp(Vector3(0.42 + maxf(0.0, s) * 0.25, 0.0, 0.0), w)
		_shoulder_r.rotation = _shoulder_r.rotation.lerp(Vector3(reach - s * 0.18, 0.14, 0.16), w)
		_forearm_r.rotation = _forearm_r.rotation.lerp(Vector3(0.46 + maxf(0.0, -s) * 0.25, 0.0, 0.0), w)
	else:
		_shoulder_l.rotation = _shoulder_l.rotation.lerp(Vector3(0.30 + s * 0.24, 0.0, -0.14), w)
		_forearm_l.rotation = _forearm_l.rotation.lerp(Vector3(0.45, 0.0, 0.0), w)
		_shoulder_r.rotation = _shoulder_r.rotation.lerp(Vector3(0.24 - s * 0.24, 0.0, 0.14), w)
		_forearm_r.rotation = _forearm_r.rotation.lerp(Vector3(0.48, 0.0, 0.0), w)

	# Passada arrastada realista com dobra de joelhos!
	var leg_amp := clampf(spd * 0.34, 0.0, 0.50)
	_hip_l.rotation = _hip_l.rotation.lerp(Vector3(0.10 + s * leg_amp, 0.0, -0.04), w)
	_shin_l.rotation = _shin_l.rotation.lerp(Vector3(-0.22 - maxf(0.0, -c) * 0.55 * clampf(spd, 0.0, 1.0), 0.0, 0.0), w)
	_hip_r.rotation = _hip_r.rotation.lerp(Vector3(0.10 - s * leg_amp, 0.0, 0.04), w)
	_shin_r.rotation = _shin_r.rotation.lerp(Vector3(-0.22 - maxf(0.0, c) * 0.55 * clampf(spd, 0.0, 1.0), 0.0, 0.0), w)


func _build_organic_zombie() -> void:
	var old_rig := get_node_or_null("ZombieRig")
	if old_rig:
		old_rig.free()
	var old_col := get_node_or_null("ZombieCol")
	if old_col:
		old_col.free()
	_body_mats.clear()

	var col := CollisionShape3D.new()
	col.name = "ZombieCol"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0.0, 0.84, 0.0)
	add_child(col)

	_rig = Node3D.new()
	_rig.name = "ZombieRig"
	add_child(_rig)

	# Sombra suave de contato no chão (contact_shadow.png — ZERO zumbi flutuando!)
	_shadow = MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(1.06, 1.06)
	_shadow.mesh = sq
	_shadow.rotation_degrees.x = -90.0
	_shadow.position = Vector3(0.0, 0.018, 0.0)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = PBRMaterials.load_tex("contact_shadow.png")
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow.material_override = smat
	_rig.add_child(_shadow)

	# Poça de sangue ao morrer
	_blood_pool = MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(1.32, 1.32)
	_blood_pool.mesh = bq
	_blood_pool.rotation_degrees.x = -90.0
	_blood_pool.position = Vector3(0.0, 0.020, 0.25)
	_blood_pool.visible = false
	_blood_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bmat := StandardMaterial3D.new()
	bmat.albedo_texture = _make_blob_tex(Color(0.36, 0.04, 0.04), 0.74)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blood_pool.material_override = bmat
	_rig.add_child(_blood_pool)

	# Texturas PBR sóbrias e sujas estilo ksjf5s.jpg e 3f7y19.jpg
	var cloth_idx := _visual_seed % 4
	var skin_mat := PBRMaterials.make_pbr("zombie_skin", Vector3(1.0, 1.0, 1.0), 0.5, 0.0)
	var shirt_mat := PBRMaterials.make_pbr("zombie_cloth_%d" % cloth_idx, Vector3(1.0, 1.0, 1.0), 0.7, 0.0)
	var pants_tints: Array[Color] = [Color(0.86, 0.88, 0.92), Color(0.56, 0.56, 0.54), Color(0.76, 0.70, 0.60)]
	var pants_tint: Color = pants_tints[(_visual_seed / 3) % 3]
	var pants_mat := PBRMaterials.make_pbr("fabric_denim", Vector3(1.2, 1.4, 1.2), 0.65, 0.0, pants_tint)
	var hair_mat := PBRMaterials.make_solid(Color(0.16, 0.13, 0.10), 0.92)
	var shoe_mat := PBRMaterials.make_solid(Color(0.14, 0.12, 0.11), 0.88)
	var eye_mat := PBRMaterials.make_solid(Color(0.09, 0.08, 0.08), 0.82)
	_body_mats = [skin_mat, shirt_mat, pants_mat]

	# === PELVIS, SPINE & CHEST ORGÂNICOS E ESGUIOS (3f7y19.jpg!) ===
	_pelvis = _make_joint("Pelvis", _rig, Vector3(0.0, 0.88, 0.0))
	_add_m(_pelvis, _tapered(0.124, 0.118, 0.16, 0.72), Vector3.ZERO, pants_mat)

	_spine = _make_joint("Spine", _pelvis, Vector3(0.0, 0.08, 0.0))
	_add_m(_spine, _tapered(0.118, 0.134, 0.21, 0.68), Vector3(0.0, 0.10, 0.0), shirt_mat)

	_chest = _make_joint("Chest", _spine, Vector3(0.0, 0.21, 0.0))
	_add_m(_chest, _tapered(0.132, 0.148, 0.24, 0.68), Vector3(0.0, 0.11, 0.0), shirt_mat)
	# Pescoço + Cabeça esculpida
	_add_m(_chest, _tapered(0.048, 0.044, 0.08, 0.92), Vector3(0.0, 0.25, -0.01), skin_mat)

	_head = _make_joint("Head", _chest, Vector3(0.0, 0.295, -0.012))
	var cranium := SphereMesh.new()
	cranium.radius = 0.094
	cranium.height = 0.205
	cranium.radial_segments = 10
	cranium.rings = 6
	var cr_i := _add_m(_head, cranium, Vector3(0.0, 0.102, 0.0), skin_mat)
	cr_i.scale = Vector3(0.88, 1.04, 0.96)
	# Olhos fundos sutis + cabelo
	var eye := SphereMesh.new()
	eye.radius = 0.011
	eye.height = 0.018
	_add_m(_head, eye, Vector3(-0.028, 0.114, -0.082), eye_mat)
	_add_m(_head, eye, Vector3(0.028, 0.114, -0.082), eye_mat)
	if _visual_seed % 5 != 0:
		var hair := SphereMesh.new()
		hair.radius = 0.098
		hair.height = 0.145
		hair.radial_segments = 9
		hair.rings = 5
		_add_m(_head, hair, Vector3(0.0, 0.145, 0.020), hair_mat)

	# === BRAÇOS ARTICULADOS ORGÂNICOS ENCAIXADOS ===
	for side in [-1.0, 1.0]:
		var sh := _make_joint("Sh", _chest, Vector3(side * 0.172, 0.18, 0.0))
		var cap_s := SphereMesh.new()
		cap_s.radius = 0.052
		cap_s.height = 0.105
		cap_s.radial_segments = 8
		cap_s.rings = 4
		_add_m(sh, cap_s, Vector3(0.0, -0.01, 0.0), shirt_mat)
		_add_m(sh, _tapered(0.042, 0.050, 0.24, 0.92), Vector3(0.0, -0.120, 0.0), shirt_mat)

		var fa := _make_joint("Fa", sh, Vector3(0.0, -0.24, 0.0))
		var elb := SphereMesh.new()
		elb.radius = 0.038
		elb.height = 0.076
		elb.radial_segments = 8
		elb.rings = 4
		_add_m(fa, elb, Vector3.ZERO, skin_mat)
		_add_m(fa, _tapered(0.031, 0.040, 0.23, 0.92), Vector3(0.0, -0.115, 0.0), skin_mat)
		var hand := SphereMesh.new()
		hand.radius = 0.035
		hand.height = 0.080
		hand.radial_segments = 7
		hand.rings = 4
		_add_m(fa, hand, Vector3(0.0, -0.240, -0.01), skin_mat)

		if side < 0.0:
			_shoulder_l = sh
			_forearm_l = fa
		else:
			_shoulder_r = sh
			_forearm_r = fa

	# === PERNAS ARTICULADAS ORGÂNICAS ===
	for side in [-1.0, 1.0]:
		var hp := _make_joint("Hp", _pelvis, Vector3(side * 0.078, -0.04, 0.0))
		var hcap := SphereMesh.new()
		hcap.radius = 0.066
		hcap.height = 0.13
		hcap.radial_segments = 8
		hcap.rings = 4
		_add_m(hp, hcap, Vector3(0.0, -0.02, 0.0), pants_mat)
		_add_m(hp, _tapered(0.056, 0.072, 0.41, 0.92), Vector3(0.0, -0.205, 0.0), pants_mat)

		var sn := _make_joint("Sn", hp, Vector3(0.0, -0.41, 0.0))
		var kcap := SphereMesh.new()
		kcap.radius = 0.062
		kcap.height = 0.12
		kcap.radial_segments = 8
		kcap.rings = 4
		_add_m(sn, kcap, Vector3.ZERO, pants_mat)
		_add_m(sn, _tapered(0.052, 0.062, 0.38, 0.92), Vector3(0.0, -0.19, 0.0), pants_mat)

		var shoe := CapsuleMesh.new()
		shoe.radius = 0.048
		shoe.height = 0.19
		var sh_i := _add_m(sn, shoe, Vector3(0.0, -0.39, -0.04), shoe_mat)
		sh_i.rotation_degrees.x = 90.0

		if side < 0.0:
			_hip_l = hp
			_shin_l = sn
		else:
			_hip_r = hp
			_shin_r = sn


func _make_joint(jname: String, p: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = jname
	n.position = pos
	p.add_child(n)
	return n


func _add_m(p: Node3D, mesh_res: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh_res
	m.position = pos
	m.material_override = mat
	p.add_child(m)
	return m


func _tapered(r_bot: float, r_top: float, h: float, z_sc: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var y0 := -h * 0.5
	var y1 := h * 0.5
	var rb: Array[Vector3] = []
	var rt: Array[Vector3] = []
	for i in range(segs):
		var a := (TAU * float(i)) / float(segs)
		rb.append(Vector3(cos(a) * r_bot, y0, sin(a) * z_sc * r_bot))
		rt.append(Vector3(cos(a) * r_top, y1, sin(a) * z_sc * r_top))
	for i in range(segs):
		var nxt := (i + 1) % segs
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(rb[i])
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(rt[nxt])
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(rt[i])
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(rb[i])
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(rb[nxt])
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(rt[nxt])
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3(0.0, y1, 0.0))
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(rt[i])
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(rt[nxt])
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3(0.0, y0, 0.0))
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(rb[nxt])
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(rb[i])
	st.generate_normals()
	return st.commit()


func _make_blob_tex(base_col: Color, max_alpha: float) -> ImageTexture:
	var sz := 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(sz * 0.5, sz * 0.5)
	var mr := sz * 0.46
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center) / mr
			var a := clampf(1.0 - d * d, 0.0, 1.0)
			img.set_pixel(x, y, Color(base_col.r, base_col.g, base_col.b, a * a * max_alpha))
	return ImageTexture.create_from_image(img)
