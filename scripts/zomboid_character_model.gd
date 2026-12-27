@tool
class_name ZomboidCharacterModel
extends Node3D

enum OutfitPreset {
	SURVIVOR,      # Camisa xadrez vermelha, jaqueta jeans, boné, mochila
	CONSTRUCTION,  # Estilo Foto 1: xadrez verde, colete amarelo, capacete
	FARMER,        # Estilo Foto 2: camiseta clara, macacão jeans, boné azul
}

enum WeaponType {
	BASEBALL_BAT,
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
	shadow_quad.size = Vector2(0.82, 0.82)
	ground_shadow.mesh = shadow_quad
	ground_shadow.rotation_degrees.x = -90.0
	ground_shadow.position = Vector3(0.0, 0.022, 0.0)
	ground_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_shadow.material_override = _materials["shadow"]
	rig_root.add_child(ground_shadow)

	# === PELVIS (centro do corpo: y = 0.90m) ===
	pelvis = _make_joint("Pelvis", rig_root, Vector3(0.0, 0.90, 0.0))
	_add_mesh(
		"PelvisMesh",
		pelvis,
		_create_tapered_limb(0.155, 0.145, 0.17, 0.72, 8, false),
		Vector3(0.0, 0.0, 0.0),
		_materials["pants"]
	)
	# Cinto de couro + fivela metálica
	_add_mesh(
		"Belt",
		pelvis,
		_create_tapered_limb(0.162, 0.160, 0.045, 0.74, 8, false),
		Vector3(0.0, 0.055, 0.0),
		_materials["leather"]
	)
	var buckle := BoxMesh.new()
	buckle.size = Vector3(0.055, 0.042, 0.022)
	_add_mesh("BeltBuckle", pelvis, buckle, Vector3(0.0, 0.055, -0.118), _materials["metal"])

	# === SPINE & CHEST ===
	spine = _make_joint("Spine", pelvis, Vector3(0.0, 0.08, 0.0))
	_add_mesh(
		"Abdomen",
		spine,
		_create_tapered_limb(0.148, 0.165, 0.22, 0.70, 8, false),
		Vector3(0.0, 0.10, 0.0),
		_materials["shirt"]
	)

	chest = _make_joint("Chest", spine, Vector3(0.0, 0.22, 0.0))
	# Tronco superior (camisa xadrez / base)
	_add_mesh(
		"ChestCore",
		chest,
		_create_tapered_limb(0.165, 0.185, 0.26, 0.68, 8, false),
		Vector3(0.0, 0.11, 0.0),
		_materials["shirt"]
	)
	# Jaqueta / Colete aberto por cima da camisa
	_build_outerwear(chest)

	# Gola da camisa
	_add_mesh(
		"Collar",
		chest,
		_create_tapered_limb(0.095, 0.082, 0.055, 0.90, 8, false),
		Vector3(0.0, 0.24, -0.005),
		_materials["shirt"]
	)

	# === MOCHILA DE SOBREVIVÊNCIA ===
	backpack_node = _make_joint("Backpack", chest, Vector3(0.0, 0.09, 0.155))
	_build_backpack(backpack_node)
	backpack_node.visible = show_backpack

	# === PESCOÇO & CABEÇA ===
	neck = _make_joint("Neck", chest, Vector3(0.0, 0.25, -0.008))
	_add_mesh(
		"NeckMesh",
		neck,
		_create_tapered_limb(0.058, 0.054, 0.085, 0.92, 8, false),
		Vector3(0.0, 0.03, 0.0),
		_materials["skin"]
	)

	head = _make_joint("Head", neck, Vector3(0.0, 0.065, -0.006))
	_build_head(head)

	# === BRAÇOS ===
	shoulder_l = _make_joint("ShoulderL", chest, Vector3(-0.225, 0.185, 0.0))
	_build_arm(shoulder_l, true)

	shoulder_r = _make_joint("ShoulderR", chest, Vector3(0.225, 0.185, 0.0))
	_build_arm(shoulder_r, false)

	# === PERNAS ===
	hip_l = _make_joint("HipL", pelvis, Vector3(-0.098, -0.04, 0.0))
	_build_leg(hip_l, true)

	hip_r = _make_joint("HipR", pelvis, Vector3(0.098, -0.04, 0.0))
	_build_leg(hip_r, false)

	_rebuild_weapon()


func _build_outerwear(parent_chest: Node3D) -> void:
	if outfit == OutfitPreset.FARMER:
		# Macacão jeans (peitoral + alças sobre a camiseta)
		var bib := BoxMesh.new()
		bib.size = Vector3(0.20, 0.22, 0.04)
		_add_mesh("OverallsBib", parent_chest, bib, Vector3(0.0, 0.08, -0.115), _materials["outerwear"])
		var strap_mesh := BoxMesh.new()
		strap_mesh.size = Vector3(0.042, 0.25, 0.22)
		_add_mesh("StrapL", parent_chest, strap_mesh, Vector3(-0.085, 0.13, 0.0), _materials["outerwear"])
		_add_mesh("StrapR", parent_chest, strap_mesh, Vector3(0.085, 0.13, 0.0), _materials["outerwear"])
		return

	# Jaqueta aberta (Survivor) ou Colete refletivo (Construction)
	var jacket_back := BoxMesh.new()
	jacket_back.size = Vector3(0.32, 0.34, 0.075)
	_add_mesh("JacketBack", parent_chest, jacket_back, Vector3(0.0, 0.06, 0.095), _materials["outerwear"])

	var side_panel := BoxMesh.new()
	side_panel.size = Vector3(0.115, 0.34, 0.21)
	_add_mesh("JacketLeft", parent_chest, side_panel, Vector3(-0.125, 0.06, -0.005), _materials["outerwear"])
	_add_mesh("JacketRight", parent_chest, side_panel, Vector3(0.125, 0.06, -0.005), _materials["outerwear"])

	if outfit == OutfitPreset.CONSTRUCTION:
		# Faixas refletivas prateadas horizontais no colete (igual Foto 1!)
		var stripe := BoxMesh.new()
		stripe.size = Vector3(0.37, 0.036, 0.255)
		_add_mesh("ReflectiveStripeLow", parent_chest, stripe, Vector3(0.0, 0.0, 0.005), _materials["reflective"])
		_add_mesh("ReflectiveStripeHigh", parent_chest, stripe, Vector3(0.0, 0.10, 0.005), _materials["reflective"])


func _build_backpack(parent_bp: Node3D) -> void:
	# Corpo principal da mochila tática/acampamento
	var main_pack := BoxMesh.new()
	main_pack.size = Vector3(0.28, 0.36, 0.15)
	_add_mesh("PackMain", parent_bp, main_pack, Vector3(0.0, 0.02, 0.04), _materials["backpack"])

	# Tampa superior arredondada
	var top_flap := BoxMesh.new()
	top_flap.size = Vector3(0.29, 0.09, 0.16)
	_add_mesh("PackFlap", parent_bp, top_flap, Vector3(0.0, 0.19, 0.04), _materials["backpack_trim"])

	# Bolso externo inferior
	var pocket := BoxMesh.new()
	pocket.size = Vector3(0.22, 0.14, 0.06)
	_add_mesh("PackPocket", parent_bp, pocket, Vector3(0.0, -0.06, 0.125), _materials["backpack_trim"])

	# Colchonete/saco de dormir enrolado preso embaixo da mochila
	var bedroll := CylinderMesh.new()
	bedroll.top_radius = 0.055
	bedroll.bottom_radius = 0.055
	bedroll.height = 0.32
	bedroll.radial_segments = 8
	var roll_inst := _add_mesh("Bedroll", parent_bp, bedroll, Vector3(0.0, -0.185, 0.05), _materials["bedroll"])
	roll_inst.rotation_degrees.z = 90.0

	# Alças passando por cima dos ombros
	var strap := BoxMesh.new()
	strap.size = Vector3(0.04, 0.28, 0.24)
	_add_mesh("PackStrapL", parent_bp, strap, Vector3(-0.12, 0.08, -0.14), _materials["leather"])
	_add_mesh("PackStrapR", parent_bp, strap, Vector3(0.12, 0.08, -0.14), _materials["leather"])


func _build_head(parent_head: Node3D) -> void:
	# Crânio low-poly estilizado realista
	var cranium := SphereMesh.new()
	cranium.radius = 0.105
	cranium.height = 0.22
	cranium.radial_segments = 10
	cranium.rings = 6
	var head_mesh := _add_mesh("Cranium", parent_head, cranium, Vector3(0.0, 0.115, 0.0), _materials["skin"])
	head_mesh.scale = Vector3(0.92, 1.04, 0.98)

	# Mandíbula / queixo ligeiramente marcado
	var jaw := BoxMesh.new()
	jaw.size = Vector3(0.13, 0.085, 0.13)
	_add_mesh("Jaw", parent_head, jaw, Vector3(0.0, 0.055, -0.025), _materials["skin"])

	# Nariz
	var nose := BoxMesh.new()
	nose.size = Vector3(0.028, 0.042, 0.032)
	_add_mesh("Nose", parent_head, nose, Vector3(0.0, 0.105, -0.102), _materials["skin"])

	# Olhos e sobrancelhas (leitura clara no zoom próximo)
	var eye := BoxMesh.new()
	eye.size = Vector3(0.024, 0.016, 0.012)
	_add_mesh("EyeL", parent_head, eye, Vector3(-0.036, 0.125, -0.095), _materials["dark_detail"])
	_add_mesh("EyeR", parent_head, eye, Vector3(0.036, 0.125, -0.095), _materials["dark_detail"])

	var brow := BoxMesh.new()
	brow.size = Vector3(0.036, 0.011, 0.016)
	_add_mesh("BrowL", parent_head, brow, Vector3(-0.037, 0.142, -0.095), _materials["hair"])
	_add_mesh("BrowR", parent_head, brow, Vector3(0.037, 0.142, -0.095), _materials["hair"])

	# Orelhas
	var ear := BoxMesh.new()
	ear.size = Vector3(0.024, 0.046, 0.028)
	_add_mesh("EarL", parent_head, ear, Vector3(-0.098, 0.11, 0.005), _materials["skin"])
	_add_mesh("EarR", parent_head, ear, Vector3(0.098, 0.11, 0.005), _materials["skin"])

	# Cabelo base (parte de trás e laterais)
	var hair_back := BoxMesh.new()
	hair_back.size = Vector3(0.195, 0.14, 0.14)
	_add_mesh("HairBack", parent_head, hair_back, Vector3(0.0, 0.14, 0.038), _materials["hair"])

	# Chapéu / Capacete conforme preset
	if outfit == OutfitPreset.CONSTRUCTION:
		# Capacete de obra amarelo (exatamente como na Foto 1!)
		var helmet_dome := SphereMesh.new()
		helmet_dome.radius = 0.122
		helmet_dome.height = 0.17
		helmet_dome.radial_segments = 10
		helmet_dome.rings = 5
		_add_mesh("HardHatDome", parent_head, helmet_dome, Vector3(0.0, 0.175, 0.005), _materials["hat"])
		var helmet_brim := CylinderMesh.new()
		helmet_brim.top_radius = 0.138
		helmet_brim.bottom_radius = 0.142
		helmet_brim.height = 0.022
		helmet_brim.radial_segments = 10
		_add_mesh("HardHatBrim", parent_head, helmet_brim, Vector3(0.0, 0.165, -0.015), _materials["hat"])
		var helmet_ridge := BoxMesh.new()
		helmet_ridge.size = Vector3(0.04, 0.035, 0.21)
		_add_mesh("HardHatRidge", parent_head, helmet_ridge, Vector3(0.0, 0.245, 0.005), _materials["hat"])
	else:
		# Boné clássico de sobrevivente (Survivor / Farmer)
		var cap_crown := SphereMesh.new()
		cap_crown.radius = 0.116
		cap_crown.height = 0.15
		cap_crown.radial_segments = 10
		cap_crown.rings = 5
		_add_mesh("CapCrown", parent_head, cap_crown, Vector3(0.0, 0.175, 0.005), _materials["hat"])
		var cap_visor := BoxMesh.new()
		cap_visor.size = Vector3(0.165, 0.018, 0.12)
		var visor := _add_mesh("CapVisor", parent_head, cap_visor, Vector3(0.0, 0.162, -0.105), _materials["hat"])
		visor.rotation_degrees.x = 10.0


func _build_arm(parent_shoulder: Node3D, is_left: bool) -> void:
	var suffix := "L" if is_left else "R"

	# Deltoide / ombro arredondado para evitar buracos nas rotações
	var shoulder_cap := SphereMesh.new()
	shoulder_cap.radius = 0.068
	shoulder_cap.height = 0.13
	shoulder_cap.radial_segments = 8
	shoulder_cap.rings = 4
	var sleeve_mat: StandardMaterial3D = _materials["outerwear"] if outfit == OutfitPreset.SURVIVOR else _materials["shirt"]
	_add_mesh("ShoulderCap" + suffix, parent_shoulder, shoulder_cap, Vector3(0.0, -0.01, 0.0), sleeve_mat)

	# Braço superior (manga)
	_add_mesh(
		"UpperArm" + suffix,
		parent_shoulder,
		_create_tapered_limb(0.056, 0.066, 0.26, 0.92, 8, true),
		Vector3(0.0, -0.13, 0.0),
		sleeve_mat
	)
	# Dobra da manga arregaçada
	_add_mesh(
		"SleeveCuff" + suffix,
		parent_shoulder,
		_create_tapered_limb(0.062, 0.062, 0.04, 0.92, 8, false),
		Vector3(0.0, -0.23, 0.0),
		_materials["shirt"]
	)

	# Antebraço (pivô no cotovelo)
	var forearm := _make_joint("Forearm" + suffix, parent_shoulder, Vector3(0.0, -0.26, 0.0))
	var elbow_cap := SphereMesh.new()
	elbow_cap.radius = 0.048
	elbow_cap.height = 0.095
	elbow_cap.radial_segments = 8
	elbow_cap.rings = 4
	_add_mesh("ElbowCap" + suffix, forearm, elbow_cap, Vector3.ZERO, _materials["skin"])

	_add_mesh(
		"ForearmMesh" + suffix,
		forearm,
		_create_tapered_limb(0.041, 0.050, 0.23, 0.92, 8, true),
		Vector3(0.0, -0.115, 0.0),
		_materials["skin"]
	)

	if is_left:
		# Relógio de pulso digital clássico de sobrevivente no pulso esquerdo!
		var watch := BoxMesh.new()
		watch.size = Vector3(0.088, 0.032, 0.088)
		_add_mesh("WristWatch", forearm, watch, Vector3(0.0, -0.19, 0.0), _materials["dark_detail"])

	# Mão
	var hand := _make_joint("Hand" + suffix, forearm, Vector3(0.0, -0.23, 0.0))
	var palm := BoxMesh.new()
	palm.size = Vector3(0.062, 0.092, 0.075)
	_add_mesh("Palm" + suffix, hand, palm, Vector3(0.0, -0.042, -0.008), _materials["skin"])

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
			# Taco de beisebol clássico de Project Zomboid (apontando para -Z a partir da mão)
			var handle := CylinderMesh.new()
			handle.top_radius = 0.020
			handle.bottom_radius = 0.018
			handle.height = 0.28
			handle.radial_segments = 8
			var h_inst := _add_mesh("BatGrip", weapon_socket, handle, Vector3(0.0, 0.0, -0.05), _materials["dark_detail"])
			h_inst.rotation_degrees.x = 90.0

			var barrel := CylinderMesh.new()
			barrel.top_radius = 0.036
			barrel.bottom_radius = 0.021
			barrel.height = 0.60
			barrel.radial_segments = 8
			var b_inst := _add_mesh("BatBarrel", weapon_socket, barrel, Vector3(0.0, 0.0, -0.48), _materials["wood"])
			b_inst.rotation_degrees.x = 90.0

		WeaponType.CROWBAR:
			# Pé de cabra azul/aço (arma queridinha do Zomboid!)
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.016
			shaft.bottom_radius = 0.016
			shaft.height = 0.72
			shaft.radial_segments = 6
			var s_inst := _add_mesh("CrowbarShaft", weapon_socket, shaft, Vector3(0.0, 0.0, -0.32), _materials["crowbar"])
			s_inst.rotation_degrees.x = 90.0

			var hook := BoxMesh.new()
			hook.size = Vector3(0.035, 0.095, 0.045)
			var hk_inst := _add_mesh("CrowbarHook", weapon_socket, hook, Vector3(0.0, 0.038, -0.68), _materials["crowbar"])
			hk_inst.rotation_degrees.x = -25.0

		WeaponType.SLEDGEHAMMER:
			# Marreta pesada (exatamente como o personagem da Foto 1!)
			var haft := CylinderMesh.new()
			haft.top_radius = 0.020
			haft.bottom_radius = 0.020
			haft.height = 0.92
			haft.radial_segments = 8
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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y0 := -height * 0.5 if center_y else -height * 0.5
	var y1 := height * 0.5

	var ring_bottom: Array[Vector3] = []
	var ring_top: Array[Vector3] = []
	for i in range(segments):
		var angle := (TAU * float(i)) / float(segments)
		var cx := cos(angle)
		var sz := sin(angle) * z_scale
		ring_bottom.append(Vector3(cx * bottom_radius, y0, sz * bottom_radius))
		ring_top.append(Vector3(cx * top_radius, y1, sz * top_radius))

	for i in range(segments):
		var next := (i + 1) % segments
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)

		var b0 := ring_bottom[i]
		var b1 := ring_bottom[next]
		var t0 := ring_top[i]
		var t1 := ring_top[next]

		# Lado externo (winding horário/CW no Godot 4 para normais para fora)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(b0)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(t1)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(t0)

		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(b0)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(b1)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(t1)

		# Tampa superior (+Y)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0.0, y1, 0.0))
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(t0)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(t1)

		# Tampa inferior (-Y)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0.0, y0, 0.0))
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(b1)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(b0)

	st.generate_normals()
	return st.commit()


func _build_materials() -> Dictionary:
	var mats: Dictionary = {}

	var shirt_tex: ImageTexture
	var outerwear_color: Color
	var pants_color := Color(0.20, 0.29, 0.43)
	var hat_color: Color

	match outfit:
		OutfitPreset.SURVIVOR:
			shirt_tex = _make_plaid_texture(Color(0.52, 0.16, 0.14), Color(0.18, 0.11, 0.10), Color(0.76, 0.62, 0.42))
			outerwear_color = Color(0.24, 0.29, 0.23) # Jaqueta verde-oliva desbotada
			hat_color = Color(0.16, 0.20, 0.24)
		OutfitPreset.CONSTRUCTION:
			shirt_tex = _make_plaid_texture(Color(0.18, 0.36, 0.18), Color(0.10, 0.16, 0.10), Color(0.52, 0.58, 0.36))
			outerwear_color = Color(0.86, 0.80, 0.14) # Colete amarelo vibrante (Foto 1)
			hat_color = Color(0.92, 0.72, 0.12)       # Capacete amarelo (Foto 1)
		OutfitPreset.FARMER:
			shirt_tex = _make_fabric_texture(Color(0.78, 0.77, 0.72), 0.05)
			outerwear_color = Color(0.22, 0.33, 0.50) # Macacão jeans
			pants_color = Color(0.22, 0.33, 0.50)
			hat_color = Color(0.14, 0.35, 0.68)       # Boné azul (Foto 2)

	mats["shirt"] = _make_matte_material(Color.WHITE, shirt_tex, 0.90)
	mats["outerwear"] = _make_matte_material(Color.WHITE, _make_fabric_texture(outerwear_color, 0.06), 0.88)
	mats["pants"] = _make_matte_material(Color.WHITE, _make_fabric_texture(pants_color, 0.08), 0.92)
	mats["skin"] = _make_matte_material(Color(0.85, 0.67, 0.54), null, 0.82)
	mats["hair"] = _make_matte_material(Color(0.20, 0.14, 0.09), null, 0.90)
	mats["hat"] = _make_matte_material(hat_color, null, 0.65 if outfit == OutfitPreset.CONSTRUCTION else 0.88)
	mats["boots"] = _make_matte_material(Color(0.26, 0.17, 0.11), null, 0.80)
	mats["leather"] = _make_matte_material(Color(0.20, 0.13, 0.09), null, 0.76)
	mats["dark_detail"] = _make_matte_material(Color(0.11, 0.11, 0.12), null, 0.85)
	mats["metal"] = _make_matte_material(Color(0.76, 0.72, 0.54), null, 0.38, 0.65)
	mats["dark_metal"] = _make_matte_material(Color(0.25, 0.27, 0.30), null, 0.45, 0.60)
	mats["reflective"] = _make_matte_material(Color(0.85, 0.88, 0.90), null, 0.30, 0.25)
	mats["backpack"] = _make_matte_material(Color.WHITE, _make_fabric_texture(Color(0.26, 0.32, 0.22), 0.08), 0.92)
	mats["backpack_trim"] = _make_matte_material(Color(0.19, 0.23, 0.16), null, 0.92)
	mats["bedroll"] = _make_matte_material(Color(0.56, 0.48, 0.34), null, 0.94)
	mats["wood"] = _make_matte_material(Color.WHITE, _make_fabric_texture(Color(0.68, 0.51, 0.31), 0.07), 0.76)
	mats["crowbar"] = _make_matte_material(Color(0.19, 0.34, 0.52), null, 0.42, 0.55)
	mats["sledge_handle"] = _make_matte_material(Color(0.62, 0.20, 0.15), null, 0.74)

	var trail := StandardMaterial3D.new()
	trail.albedo_color = Color(0.95, 0.96, 1.0, 0.0)
	trail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["swing_trail"] = trail

	var shadow := StandardMaterial3D.new()
	shadow.albedo_texture = _make_blob_shadow_texture()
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
