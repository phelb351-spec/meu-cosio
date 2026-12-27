@tool
class_name ZomboidCharacterModel
extends Node3D

enum OutfitPreset {
	SURVIVOR,      # Estilo 89zxyi.png: camisa clara, jeans azul desbotado, mochila militar verde
	CIVILIAN,      # Estilo jqahrr.jpg: camisa social branca, calça preta
	CONSTRUCTION,  # Estilo Foto 1: xadrez verde, colete amarelo, capacete
	FARMER,        # Estilo Foto 2: camiseta clara, macacão jeans, boné azul
}

enum WeaponType {
	BASEBALL_BAT,
	PISTOL_SUPPRESSED,
	CROWBAR,
	SLEDGEHAMMER,
	UNARMED,
}

@export var outfit: OutfitPreset = OutfitPreset.SURVIVOR:
	set(value):
		outfit = value
		if is_inside_tree():
			_rebuild_character()

@export var weapon_type: WeaponType = WeaponType.BASEBALL_BAT:
	set(value):
		weapon_type = value
		if is_inside_tree():
			_rebuild_weapon()

@export var show_backpack: bool = true:
	set(value):
		show_backpack = value
		if is_instance_valid(backpack_node):
			backpack_node.visible = value

# Referências dos ossos articulados usadas pelo ZomboidAnimator
var rig_root: Node3D
var ground_shadow: MeshInstance3D
var pelvis: Node3D
var spine: Node3D
var chest: Node3D
var backpack_node: Node3D
var neck: Node3D
var head: Node3D
var shoulder_l: Node3D
var forearm_l: Node3D
var hand_l: Node3D
var shoulder_r: Node3D
var forearm_r: Node3D
var hand_r: Node3D
var weapon_socket: Node3D
var swing_arc_mesh: MeshInstance3D
var hip_l: Node3D
var shin_l: Node3D
var foot_l: Node3D
var hip_r: Node3D
var shin_r: Node3D
var foot_r: Node3D

var _materials: Dictionary = {}


func _ready() -> void:
	_rebuild_character()


func cycle_outfit() -> String:
	outfit = ((int(outfit) + 1) % OutfitPreset.size()) as OutfitPreset
	match outfit:
		OutfitPreset.SURVIVOR:
			return "Sobrevivente"
		OutfitPreset.CIVILIAN:
			return "Civil (Casa)"
		OutfitPreset.CONSTRUCTION:
			return "Obra (Foto 1)"
		OutfitPreset.FARMER:
			return "Fazenda (Foto 2)"
	return "Sobrevivente"


func cycle_weapon() -> String:
	weapon_type = ((int(weapon_type) + 1) % WeaponType.size()) as WeaponType
	match weapon_type:
		WeaponType.BASEBALL_BAT:
			return "Taco Beisebol"
		WeaponType.PISTOL_SUPPRESSED:
			return "Pistola Silenciada"
		WeaponType.CROWBAR:
			return "Pé de Cabra"
		WeaponType.SLEDGEHAMMER:
			return "Marreta"
		WeaponType.UNARMED:
			return "Desarmado"
	return "Taco Beisebol"


func set_swing_trail_alpha(alpha: float) -> void:
	if not is_instance_valid(swing_arc_mesh):
		return
	swing_arc_mesh.visible = alpha > 0.01 and weapon_type != WeaponType.UNARMED
	if swing_arc_mesh.visible:
		var mat := swing_arc_mesh.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color.a = clampf(alpha, 0.0, 0.55)


func _rebuild_character() -> void:
	if is_instance_valid(rig_root):
		rig_root.queue_free()
		rig_root = null
	var existing := get_node_or_null("RigRoot")
	if existing:
		existing.free()

	_materials = _build_materials()

	rig_root = Node3D.new()
	rig_root.name = "RigRoot"
	add_child(rig_root)

	# Sombra de contato no chão (muito característica de Project Zomboid)
	ground_shadow = MeshInstance3D.new()
	ground_shadow.name = "GroundShadow"
	var shadow_quad := QuadMesh.new()
	shadow_quad.size = Vector2(1.06, 1.06)
	ground_shadow.mesh = shadow_quad
	ground_shadow.rotation_degrees.x = -90.0
	ground_shadow.position = Vector3(0.0, 0.018, 0.0)
	ground_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_shadow.material_override = _materials["shadow"]
	rig_root.add_child(ground_shadow)

	# === PELVIS (proporção humana realista estilo Project Zomboid — jqahrr.jpg / 89zxyi.png!) ===
	pelvis = _make_joint("Pelvis", rig_root, Vector3(0.0, 0.90, 0.0))
	_add_mesh(
		"PelvisMesh",
		pelvis,
		_create_tapered_limb(0.130, 0.124, 0.16, 0.72, 10, false),
		Vector3(0.0, 0.0, 0.0),
		_materials["pants"]
	)
	# Cinto de couro + fivela metálica
	_add_mesh(
		"Belt",
		pelvis,
		_create_tapered_limb(0.134, 0.132, 0.040, 0.74, 10, false),
		Vector3(0.0, 0.055, 0.0),
		_materials["leather"]
	)
	var buckle := BoxMesh.new()
	buckle.size = Vector3(0.044, 0.036, 0.018)
	_add_mesh("BeltBuckle", pelvis, buckle, Vector3(0.0, 0.055, -0.098), _materials["metal"])

	# === SPINE & CHEST ===
	spine = _make_joint("Spine", pelvis, Vector3(0.0, 0.08, 0.0))
	_add_mesh(
		"Abdomen",
		spine,
		_create_tapered_limb(0.124, 0.138, 0.22, 0.70, 10, false),
		Vector3(0.0, 0.10, 0.0),
		_materials["shirt"]
	)

	chest = _make_joint("Chest", spine, Vector3(0.0, 0.22, 0.0))
	# Tronco superior mais esguio e anatômico
	_add_mesh(
		"ChestCore",
		chest,
		_create_tapered_limb(0.138, 0.154, 0.25, 0.68, 10, false),
		Vector3(0.0, 0.11, 0.0),
		_materials["shirt"]
	)
	# Jaqueta / Colete aberto por cima da camisa
	_build_outerwear(chest)

	# Gola da camisa
	_add_mesh(
		"Collar",
		chest,
		_create_tapered_limb(0.082, 0.070, 0.050, 0.90, 10, false),
		Vector3(0.0, 0.235, -0.005),
		_materials["shirt"]
	)

	# === MOCHILA DE SOBREVIVÊNCIA ORGÂNICA (89zxyi.png!) ===
	backpack_node = _make_joint("Backpack", chest, Vector3(0.0, 0.09, 0.132))
	_build_backpack(backpack_node)
	backpack_node.visible = show_backpack

	# === PESCOÇO & CABEÇA ===
	neck = _make_joint("Neck", chest, Vector3(0.0, 0.245, -0.006))
	_add_mesh(
		"NeckMesh",
		neck,
		_create_tapered_limb(0.050, 0.046, 0.082, 0.92, 10, false),
		Vector3(0.0, 0.03, 0.0),
		_materials["skin"]
	)

	head = _make_joint("Head", neck, Vector3(0.0, 0.064, -0.004))
	_build_head(head)

	# === BRAÇOS ENCAIXADOS NATURALMENTE NOS OMBROS ===
	shoulder_l = _make_joint("ShoulderL", chest, Vector3(-0.178, 0.185, 0.0))
	_build_arm(shoulder_l, true)

	shoulder_r = _make_joint("ShoulderR", chest, Vector3(0.178, 0.185, 0.0))
	_build_arm(shoulder_r, false)

	# === PERNAS ===
	hip_l = _make_joint("HipL", pelvis, Vector3(-0.080, -0.04, 0.0))
	_build_leg(hip_l, true)

	hip_r = _make_joint("HipR", pelvis, Vector3(0.080, -0.04, 0.0))
	_build_leg(hip_r, false)

	_rebuild_weapon()


func _build_outerwear(parent_chest: Node3D) -> void:
	if outfit == OutfitPreset.CIVILIAN or outfit == OutfitPreset.SURVIVOR:
		return

	if outfit == OutfitPreset.FARMER:
		_add_mesh(
			"OverallsBib",
			parent_chest,
			_create_tapered_limb(0.142, 0.134, 0.21, 0.72, 12, false),
			Vector3(0.0, 0.05, -0.006),
			_materials["outerwear"]
		)
		var strap_mesh := BoxMesh.new()
		strap_mesh.size = Vector3(0.036, 0.23, 0.19)
		_add_mesh("StrapL", parent_chest, strap_mesh, Vector3(-0.072, 0.135, 0.0), _materials["outerwear"])
		_add_mesh("StrapR", parent_chest, strap_mesh, Vector3(0.072, 0.135, 0.0), _materials["outerwear"])
		return

	_add_mesh(
		"JacketShell",
		parent_chest,
		_create_tapered_limb(0.146, 0.164, 0.28, 0.70, 12, false),
		Vector3(0.0, 0.095, 0.010),
		_materials["outerwear"]
	)
	var chest_v := BoxMesh.new()
	chest_v.size = Vector3(0.095, 0.26, 0.035)
	_add_mesh("ShirtFrontReveal", parent_chest, chest_v, Vector3(0.0, 0.10, -0.102), _materials["shirt"])

	if outfit == OutfitPreset.CONSTRUCTION:
		_add_mesh(
			"ReflectiveStripeLow",
			parent_chest,
			_create_tapered_limb(0.152, 0.154, 0.034, 0.72, 12, false),
			Vector3(0.0, 0.02, 0.010),
			_materials["reflective"]
		)
		_add_mesh(
			"ReflectiveStripeHigh",
			parent_chest,
			_create_tapered_limb(0.160, 0.162, 0.034, 0.72, 12, false),
			Vector3(0.0, 0.115, 0.010),
			_materials["reflective"]
		)


func _build_backpack(parent_bp: Node3D) -> void:
	# Mochila arredondada de sobrevivência (ZERO caixa retangular rígida!)
	var pack_body := CapsuleMesh.new()
	pack_body.radius = 0.11
	pack_body.height = 0.34
	pack_body.radial_segments = 12
	var pb := _add_mesh("PackMain", parent_bp, pack_body, Vector3(0.0, 0.02, 0.03), _materials["backpack"])
	pb.scale = Vector3(1.05, 1.0, 0.62)

	var top_flap := SphereMesh.new()
	top_flap.radius = 0.11
	top_flap.height = 0.14
	top_flap.radial_segments = 12
	top_flap.rings = 5
	var tf := _add_mesh("PackFlap", parent_bp, top_flap, Vector3(0.0, 0.14, 0.035), _materials["backpack_trim"])
	tf.scale = Vector3(1.08, 0.85, 0.68)

	var pocket := SphereMesh.new()
	pocket.radius = 0.075
	pocket.height = 0.14
	pocket.radial_segments = 10
	pocket.rings = 4
	var pk := _add_mesh("PackPocket", parent_bp, pocket, Vector3(0.0, -0.05, 0.088), _materials["backpack_trim"])
	pk.scale = Vector3(1.15, 0.90, 0.55)

	var bedroll := CylinderMesh.new()
	bedroll.top_radius = 0.044
	bedroll.bottom_radius = 0.044
	bedroll.height = 0.25
	bedroll.radial_segments = 12
	var roll_inst := _add_mesh("Bedroll", parent_bp, bedroll, Vector3(0.0, -0.155, 0.038), _materials["bedroll"])
	roll_inst.rotation_degrees.z = 90.0

	var strap := BoxMesh.new()
	strap.size = Vector3(0.032, 0.24, 0.20)
	_add_mesh("PackStrapL", parent_bp, strap, Vector3(-0.095, 0.07, -0.11), _materials["leather"])
	_add_mesh("PackStrapR", parent_bp, strap, Vector3(0.095, 0.07, -0.11), _materials["leather"])


func _build_head(parent_head: Node3D) -> void:
	# Cabeça humana orgânica e proporcional (ZERO mandíbula/cabelo quadrado!)
	var cranium := SphereMesh.new()
	cranium.radius = 0.096
	cranium.height = 0.215
	cranium.radial_segments = 14
	cranium.rings = 8
	var head_mesh := _add_mesh("Cranium", parent_head, cranium, Vector3(0.0, 0.108, 0.0), _materials["skin"])
	head_mesh.scale = Vector3(0.88, 1.04, 0.96)

	var nose := SphereMesh.new()
	nose.radius = 0.015
	nose.height = 0.032
	nose.radial_segments = 6
	nose.rings = 4
	_add_mesh("Nose", parent_head, nose, Vector3(0.0, 0.100, -0.090), _materials["skin"])

	var eye := SphereMesh.new()
	eye.radius = 0.010
	eye.height = 0.016
	eye.radial_segments = 6
	eye.rings = 4
	_add_mesh("EyeL", parent_head, eye, Vector3(-0.028, 0.118, -0.085), _materials["dark_detail"])
	_add_mesh("EyeR", parent_head, eye, Vector3(0.028, 0.118, -0.085), _materials["dark_detail"])

	# Cabelo orgânico cheio cobrindo toda a coroa + nuca + barba curta realista no Sobrevivente (EXATO 89zxyi.png e jqahrr.jpg!)
	var hair_dome := SphereMesh.new()
	hair_dome.radius = 0.105
	hair_dome.height = 0.195
	hair_dome.radial_segments = 14
	hair_dome.rings = 8
	var hd := _add_mesh("HairDome", parent_head, hair_dome, Vector3(0.0, 0.146, 0.008), _materials["hair"])
	hd.scale = Vector3(0.95, 0.98, 1.01)

	var hair_back := SphereMesh.new()
	hair_back.radius = 0.094
	hair_back.height = 0.155
	hair_back.radial_segments = 12
	hair_back.rings = 6
	var hb := _add_mesh("HairBack", parent_head, hair_back, Vector3(0.0, 0.112, 0.032), _materials["hair"])
	hb.scale = Vector3(0.92, 0.96, 0.85)

	if outfit == OutfitPreset.SURVIVOR:
		var beard := SphereMesh.new()
		beard.radius = 0.072
		beard.height = 0.092
		beard.radial_segments = 10
		beard.rings = 5
		var bd := _add_mesh("Beard", parent_head, beard, Vector3(0.0, 0.056, -0.036), _materials["hair"])
		bd.scale = Vector3(0.96, 0.92, 0.88)

	# Chapéu / Capacete apenas em Obra e Fazenda (Sobrevivente e Civil mostram cabelo real como nas fotos!)
	if outfit == OutfitPreset.CONSTRUCTION:
		var helmet_dome := SphereMesh.new()
		helmet_dome.radius = 0.114
		helmet_dome.height = 0.16
		helmet_dome.radial_segments = 12
		helmet_dome.rings = 5
		_add_mesh("HardHatDome", parent_head, helmet_dome, Vector3(0.0, 0.168, 0.004), _materials["hat"])
		var helmet_brim := CylinderMesh.new()
		helmet_brim.top_radius = 0.130
		helmet_brim.bottom_radius = 0.134
		helmet_brim.height = 0.020
		helmet_brim.radial_segments = 14
		_add_mesh("HardHatBrim", parent_head, helmet_brim, Vector3(0.0, 0.158, -0.014), _materials["hat"])
	elif outfit == OutfitPreset.FARMER:
		var cap_crown := SphereMesh.new()
		cap_crown.radius = 0.106
		cap_crown.height = 0.14
		cap_crown.radial_segments = 12
		cap_crown.rings = 5
		_add_mesh("CapCrown", parent_head, cap_crown, Vector3(0.0, 0.166, 0.004), _materials["hat"])
		var cap_visor := CylinderMesh.new()
		cap_visor.top_radius = 0.082
		cap_visor.bottom_radius = 0.086
		cap_visor.height = 0.014
		cap_visor.radial_segments = 12
		var visor := _add_mesh("CapVisor", parent_head, cap_visor, Vector3(0.0, 0.154, -0.072), _materials["hat"])
		visor.scale = Vector3(1.0, 1.0, 0.85)
		visor.rotation_degrees.x = 12.0


func _build_arm(parent_shoulder: Node3D, is_left: bool) -> void:
	var suffix := "L" if is_left else "R"

	var shoulder_cap := SphereMesh.new()
	shoulder_cap.radius = 0.056
	shoulder_cap.height = 0.11
	shoulder_cap.radial_segments = 8
	shoulder_cap.rings = 5
	var sleeve_mat: StandardMaterial3D = _materials["outerwear"] if outfit == OutfitPreset.SURVIVOR else _materials["shirt"]
	_add_mesh("ShoulderCap" + suffix, parent_shoulder, shoulder_cap, Vector3(0.0, -0.01, 0.0), sleeve_mat)

	_add_mesh(
		"UpperArm" + suffix,
		parent_shoulder,
		_create_tapered_limb(0.045, 0.055, 0.25, 0.92, 8, true),
		Vector3(0.0, -0.125, 0.0),
		sleeve_mat
	)
	_add_mesh(
		"SleeveCuff" + suffix,
		parent_shoulder,
		_create_tapered_limb(0.050, 0.050, 0.036, 0.92, 8, false),
		Vector3(0.0, -0.225, 0.0),
		_materials["shirt"]
	)

	var forearm := _make_joint("Forearm" + suffix, parent_shoulder, Vector3(0.0, -0.25, 0.0))
	var elbow_cap := SphereMesh.new()
	elbow_cap.radius = 0.040
	elbow_cap.height = 0.080
	elbow_cap.radial_segments = 8
	elbow_cap.rings = 4
	_add_mesh("ElbowCap" + suffix, forearm, elbow_cap, Vector3.ZERO, _materials["skin"])

	_add_mesh(
		"ForearmMesh" + suffix,
		forearm,
		_create_tapered_limb(0.034, 0.042, 0.23, 0.92, 8, true),
		Vector3(0.0, -0.115, 0.0),
		_materials["skin"]
	)

	if is_left:
		var watch := CylinderMesh.new()
		watch.top_radius = 0.040
		watch.bottom_radius = 0.040
		watch.height = 0.026
		watch.radial_segments = 10
		_add_mesh("WristWatch", forearm, watch, Vector3(0.0, -0.19, 0.0), _materials["dark_detail"])

	var hand := _make_joint("Hand" + suffix, forearm, Vector3(0.0, -0.23, 0.0))
	var palm := SphereMesh.new()
	palm.radius = 0.036
	palm.height = 0.082
	palm.radial_segments = 8
	palm.rings = 4
	var pm := _add_mesh("Palm" + suffix, hand, palm, Vector3(0.0, -0.038, -0.006), _materials["skin"])
	pm.scale = Vector3(0.85, 1.0, 0.72)

	if is_left:
		forearm_l = forearm
		hand_l = hand
	else:
		forearm_r = forearm
		hand_r = hand
		weapon_socket = _make_joint("WeaponSocket", hand, Vector3(0.0, -0.055, -0.025))


func _build_leg(parent_hip: Node3D, is_left: bool) -> void:
	var suffix := "L" if is_left else "R"

	# Articulação superior da coxa
	var hip_cap := SphereMesh.new()
	hip_cap.radius = 0.082
	hip_cap.height = 0.16
	hip_cap.radial_segments = 8
	hip_cap.rings = 4
	_add_mesh("HipCap" + suffix, parent_hip, hip_cap, Vector3(0.0, -0.02, 0.0), _materials["pants"])

	# Coxa (calça jeans larga estilo Zomboid)
	_add_mesh(
		"Thigh" + suffix,
		parent_hip,
		_create_tapered_limb(0.070, 0.088, 0.42, 0.92, 8, true),
		Vector3(0.0, -0.21, 0.0),
		_materials["pants"]
	)

	# Canela (pivô no joelho)
	var shin := _make_joint("Shin" + suffix, parent_hip, Vector3(0.0, -0.42, 0.0))
	var knee_cap := SphereMesh.new()
	knee_cap.radius = 0.068
	knee_cap.height = 0.135
	knee_cap.radial_segments = 8
	knee_cap.rings = 4
	_add_mesh("KneeCap" + suffix, shin, knee_cap, Vector3.ZERO, _materials["pants"])

	_add_mesh(
		"ShinMesh" + suffix,
		shin,
		_create_tapered_limb(0.056, 0.068, 0.39, 0.92, 8, true),
		Vector3(0.0, -0.195, 0.0),
		_materials["pants"]
	)

	# Pé / Bota de trabalho (pivô no tornozelo y = 0.05 do chão)
	var foot := _make_joint("Foot" + suffix, shin, Vector3(0.0, -0.39, 0.0))
	var boot_upper := BoxMesh.new()
	boot_upper.size = Vector3(0.105, 0.082, 0.21)
	_add_mesh("BootUpper" + suffix, foot, boot_upper, Vector3(0.0, -0.005, -0.042), _materials["boots"])

	var boot_sole := BoxMesh.new()
	boot_sole.size = Vector3(0.112, 0.028, 0.225)
	_add_mesh("BootSole" + suffix, foot, boot_sole, Vector3(0.0, -0.040, -0.044), _materials["dark_detail"])

	if is_left:
		shin_l = shin
		foot_l = foot
	else:
		shin_r = shin
		foot_r = foot


func _rebuild_weapon() -> void:
	if not is_instance_valid(weapon_socket):
		return
	for child in weapon_socket.get_children():
		child.queue_free()

	swing_arc_mesh = null
	if weapon_type == WeaponType.UNARMED:
		return

	# Rastro translúcido do golpe (visível apenas no pico do swing)
	var arc_mesh := BoxMesh.new()
	arc_mesh.size = Vector3(0.02, 0.65, 0.26)
	swing_arc_mesh = _add_mesh("SwingArc", weapon_socket, arc_mesh, Vector3(0.0, 0.05, -0.52), _materials["swing_trail"])
	swing_arc_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	swing_arc_mesh.visible = false

	match weapon_type:
		WeaponType.BASEBALL_BAT:
			var handle := CylinderMesh.new()
			handle.top_radius = 0.020
			handle.bottom_radius = 0.018
			handle.height = 0.28
			handle.radial_segments = 10
			var h_inst := _add_mesh("BatGrip", weapon_socket, handle, Vector3(0.0, 0.0, -0.05), _materials["dark_detail"])
			h_inst.rotation_degrees.x = 90.0

			var barrel := CylinderMesh.new()
			barrel.top_radius = 0.036
			barrel.bottom_radius = 0.021
			barrel.height = 0.60
			barrel.radial_segments = 10
			var b_inst := _add_mesh("BatBarrel", weapon_socket, barrel, Vector3(0.0, 0.0, -0.48), _materials["wood"])
			b_inst.rotation_degrees.x = 90.0

		WeaponType.PISTOL_SUPPRESSED:
			# Pistola tática com silenciador (EXATO 89zxyi.png!)
			var grip := BoxMesh.new()
			grip.size = Vector3(0.034, 0.11, 0.052)
			var g_inst := _add_mesh("PistolGrip", weapon_socket, grip, Vector3(0.0, -0.02, -0.02), _materials["dark_detail"])
			g_inst.rotation_degrees.x = 16.0

			var slide := BoxMesh.new()
			slide.size = Vector3(0.036, 0.044, 0.22)
			_add_mesh("PistolSlide", weapon_socket, slide, Vector3(0.0, 0.042, -0.10), _materials["dark_metal"])

			var sup := CylinderMesh.new()
			sup.top_radius = 0.019
			sup.bottom_radius = 0.019
			sup.height = 0.24
			sup.radial_segments = 12
			var s_i := _add_mesh("PistolSuppressor", weapon_socket, sup, Vector3(0.0, 0.045, -0.32), _materials["dark_metal"])
			s_i.rotation_degrees.x = 90.0

		WeaponType.CROWBAR:
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.016
			shaft.bottom_radius = 0.016
			shaft.height = 0.72
			shaft.radial_segments = 8
			var s_inst := _add_mesh("CrowbarShaft", weapon_socket, shaft, Vector3(0.0, 0.0, -0.32), _materials["crowbar"])
			s_inst.rotation_degrees.x = 90.0

			var hook := BoxMesh.new()
			hook.size = Vector3(0.035, 0.095, 0.045)
			var hk_inst := _add_mesh("CrowbarHook", weapon_socket, hook, Vector3(0.0, 0.038, -0.68), _materials["crowbar"])
			hk_inst.rotation_degrees.x = -25.0

		WeaponType.SLEDGEHAMMER:
			var haft := CylinderMesh.new()
			haft.top_radius = 0.020
			haft.bottom_radius = 0.020
			haft.height = 0.92
			haft.radial_segments = 10
			var hf_inst := _add_mesh("SledgeHaft", weapon_socket, haft, Vector3(0.0, 0.0, -0.38), _materials["sledge_handle"])
			hf_inst.rotation_degrees.x = 90.0

			var head_box := BoxMesh.new()
			head_box.size = Vector3(0.24, 0.095, 0.105)
			_add_mesh("SledgeHead", weapon_socket, head_box, Vector3(0.0, 0.0, -0.82), _materials["dark_metal"])


func _make_joint(joint_name: String, parent_node: Node3D, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = joint_name
	node.position = pos
	parent_node.add_child(node)
	return node


func _add_mesh(
	mesh_name: String,
	parent_node: Node3D,
	mesh_res: Mesh,
	pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh_res
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent_node.add_child(inst)
	return inst


func _create_tapered_limb(
	bottom_radius: float,
	top_radius: float,
	height: float,
	z_scale: float,
	segments: int,
	center_y: bool
) -> ArrayMesh:
	# Malha orgânica SUAVE (smooth_group + index() — ZERO facetas quadradas de Lego!)
	var segs := maxi(14, segments)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y0 := -height * 0.5 if center_y else -height * 0.5
	var y1 := height * 0.5

	var ring_bottom: Array[Vector3] = []
	var ring_top: Array[Vector3] = []
	for i in range(segs):
		var angle := (TAU * float(i)) / float(segs)
		var cx := cos(angle)
		var sz := sin(angle) * z_scale
		ring_bottom.append(Vector3(cx * bottom_radius, y0, sz * bottom_radius))
		ring_top.append(Vector3(cx * top_radius, y1, sz * top_radius))

	st.set_smooth_group(0)
	for i in range(segs):
		var next := (i + 1) % segs
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)

		var b0 := ring_bottom[i]
		var b1 := ring_bottom[next]
		var t0 := ring_top[i]
		var t1 := ring_top[next]

		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)

		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)

	st.set_smooth_group(1)
	for i in range(segs):
		var next := (i + 1) % segs
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3(0.0, y1, 0.0))
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(ring_top[i])
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(ring_top[next])

	st.set_smooth_group(2)
	for i in range(segs):
		var next := (i + 1) % segs
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3(0.0, y0, 0.0))
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(ring_bottom[next])
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(ring_bottom[i])

	st.index()
	st.generate_normals()
	return st.commit()


func _build_materials() -> Dictionary:
	var mats: Dictionary = {}

	var hat_color: Color
	match outfit:
		OutfitPreset.SURVIVOR:
			# Estilo 89zxyi.png: camiseta clara off-white, jeans azul desbotado, mochila oliva!
			mats["shirt"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(2.0, 2.0, 2.0), 0.8, 0.0, Color(2.05, 2.05, 1.98))
			mats["outerwear"] = mats["shirt"]
			mats["pants"] = PBRMaterials.make_pbr("fabric_denim", Vector3(2.0, 2.2, 2.0), 1.0, 0.0, Color(1.18, 1.24, 1.32))
			hat_color = Color(0.16, 0.20, 0.24)
		OutfitPreset.CIVILIAN:
			# Estilo jqahrr.jpg: camisa social branca limpa + calça escura!
			mats["shirt"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(2.0, 2.0, 2.0), 0.7, 0.0, Color(2.25, 2.22, 2.16))
			mats["outerwear"] = mats["shirt"]
			mats["pants"] = PBRMaterials.make_pbr("fabric_denim", Vector3(2.0, 2.2, 2.0), 1.0, 0.0, Color(0.42, 0.42, 0.46))
			hat_color = Color(0.14, 0.14, 0.16)
		OutfitPreset.CONSTRUCTION:
			mats["shirt"] = PBRMaterials.make_pbr("fabric_flannel_green", Vector3(2.2, 2.2, 2.2), 0.9, 0.0)
			mats["outerwear"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(2.0, 2.0, 2.0), 0.8, 0.0, Color(2.45, 2.22, 0.45))
			mats["pants"] = PBRMaterials.make_pbr("fabric_denim", Vector3(2.0, 2.2, 2.0), 1.0, 0.0)
			hat_color = Color(0.92, 0.72, 0.12)
		OutfitPreset.FARMER:
			mats["shirt"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(2.0, 2.0, 2.0), 0.7, 0.0, Color(2.2, 2.15, 2.05))
			mats["outerwear"] = PBRMaterials.make_pbr("fabric_denim", Vector3(2.0, 2.2, 2.0), 1.0, 0.0, Color(1.05, 1.08, 1.12))
			mats["pants"] = mats["outerwear"]
			hat_color = Color(0.14, 0.35, 0.68)

	mats["skin"] = PBRMaterials.make_solid(Color(0.84, 0.66, 0.53), 0.78)
	mats["hair"] = PBRMaterials.make_solid(Color(0.20, 0.14, 0.09), 0.88)
	mats["hat"] = PBRMaterials.make_solid(hat_color, 0.55 if outfit == OutfitPreset.CONSTRUCTION else 0.86)
	mats["boots"] = PBRMaterials.make_solid(Color(0.25, 0.16, 0.10), 0.76)
	mats["leather"] = PBRMaterials.make_solid(Color(0.19, 0.12, 0.08), 0.72)
	mats["dark_detail"] = PBRMaterials.make_solid(Color(0.10, 0.10, 0.11), 0.82)
	mats["metal"] = PBRMaterials.make_solid(Color(0.76, 0.72, 0.54), 0.36, 0.65)
	mats["dark_metal"] = PBRMaterials.make_solid(Color(0.24, 0.26, 0.29), 0.42, 0.60)
	mats["reflective"] = PBRMaterials.make_solid(Color(0.88, 0.90, 0.92), 0.28, 0.30)
	mats["backpack"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(1.8, 1.8, 1.8), 1.1, 0.0, Color(0.95, 1.02, 0.88))
	mats["backpack_trim"] = PBRMaterials.make_solid(Color(0.18, 0.22, 0.15), 0.90)
	mats["bedroll"] = PBRMaterials.make_pbr("fabric_canvas", Vector3(1.6, 1.6, 1.6), 0.9, 0.0, Color(1.65, 1.45, 1.10))
	mats["wood"] = PBRMaterials.make_solid(Color(0.70, 0.52, 0.31), 0.66)
	mats["crowbar"] = PBRMaterials.make_solid(Color(0.18, 0.34, 0.52), 0.38, 0.58)
	mats["sledge_handle"] = PBRMaterials.make_solid(Color(0.60, 0.19, 0.14), 0.72)

	var trail := StandardMaterial3D.new()
	trail.albedo_color = Color(0.95, 0.96, 1.0, 0.0)
	trail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["swing_trail"] = trail

	var shadow := StandardMaterial3D.new()
	shadow.albedo_texture = PBRMaterials.load_tex("contact_shadow.png")
	shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mats["shadow"] = shadow

	return mats


func _make_matte_material(
	color: Color,
	tex: Texture2D,
	rough: float = 0.88,
	metal: float = 0.0
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = tex
	mat.roughness = rough
	mat.metallic = metal
	if tex != null:
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return mat


func _make_fabric_texture(base_color: Color, grain: float) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_color.r * 1000.0 + base_color.g * 2000.0 + base_color.b * 3000.0)
	for y in range(32):
		for x in range(32):
			var weave := 0.025 if ((x + y) % 2 == 0) else -0.02
			var noise := rng.randf_range(-grain, grain)
			var shade := clampf(1.0 + weave + noise, 0.75, 1.2)
			var c := Color(
				clampf(base_color.r * shade, 0.0, 1.0),
				clampf(base_color.g * shade, 0.0, 1.0),
				clampf(base_color.b * shade, 0.0, 1.0),
				1.0
			)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_plaid_texture(base_col: Color, dark_col: Color, accent_col: Color) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var mx := x % 8
			var my := y % 8
			var c := base_col
			if mx < 2 or my < 2:
				c = c.lerp(dark_col, 0.55)
			if mx < 2 and my < 2:
				c = dark_col
			if mx == 4 or my == 4:
				c = c.lerp(accent_col, 0.35)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_blob_shadow_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size * 0.5, size * 0.5)
	var max_r := size * 0.46
	for y in range(size):
		for x in range(size):
			var dist := Vector2(x + 0.5, y + 0.5).distance_to(center) / max_r
			var alpha := clampf(1.0 - dist * dist, 0.0, 1.0)
			alpha = alpha * alpha * 0.52
			img.set_pixel(x, y, Color(0.02, 0.03, 0.04, alpha))
	return ImageTexture.create_from_image(img)
