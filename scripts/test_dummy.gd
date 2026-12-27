@tool
class_name TestDummy
extends StaticBody3D

var _visual: Node3D
var _body_meshes: Array[MeshInstance3D] = []
var _tilt_velocity: Vector2 = Vector2.ZERO
var _tilt_angle: Vector2 = Vector2.ZERO
var _flash_timer: float = 0.0
var _base_colors: Array[Color] = []


func _ready() -> void:
	_build_dummy()


func _process(delta: float) -> void:
	# Física de mola para o boneco balançar ao receber golpe ou empurrão
	var stiffness := 95.0
	var damping := 8.5
	var accel := -_tilt_angle * stiffness - _tilt_velocity * damping
	_tilt_velocity += accel * delta
	_tilt_angle += _tilt_velocity * delta

	if is_instance_valid(_visual):
		_visual.rotation.x = clampf(_tilt_angle.y, -0.75, 0.75)
		_visual.rotation.z = clampf(-_tilt_angle.x, -0.75, 0.75)

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		var k := _flash_timer / 0.18
		for i in range(_body_meshes.size()):
			var mat := _body_meshes[i].material_override as StandardMaterial3D
			if mat:
				mat.albedo_color = _base_colors[i].lerp(Color(0.95, 0.32, 0.25), k * 0.7)


func apply_hit(from_dir: Vector3, force: float) -> void:
	var flat := Vector3(from_dir.x, 0.0, from_dir.z).normalized()
	_tilt_velocity += Vector2(flat.x, flat.z) * (6.5 * force)
	_flash_timer = 0.18


func _build_dummy() -> void:
	collision_layer = 1
	collision_mask = 0

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.30
	shape.height = 1.65
	col.shape = shape
	col.position = Vector3(0.0, 0.825, 0.0)
	add_child(col)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	# Base de madeira
	_add_part(CylinderMesh.new(), Vector3(0.0, 0.04, 0.0), Vector3(0.7, 0.08, 0.7), Color(0.32, 0.24, 0.16))
	# Poste central
	_add_part(CylinderMesh.new(), Vector3(0.0, 0.72, 0.0), Vector3(0.14, 1.35, 0.14), Color(0.45, 0.34, 0.22))
	# Torso de estopa/alvo
	_add_part(BoxMesh.new(), Vector3(0.0, 1.12, 0.0), Vector3(0.44, 0.56, 0.24), Color(0.56, 0.49, 0.38))
	# Travessa dos braços
	_add_part(BoxMesh.new(), Vector3(0.0, 1.24, 0.0), Vector3(0.92, 0.10, 0.10), Color(0.42, 0.31, 0.20))
	# Cabeça alvo
	_add_part(SphereMesh.new(), Vector3(0.0, 1.56, 0.0), Vector3(0.24, 0.28, 0.24), Color(0.62, 0.54, 0.42))
	# Faixa vermelha de alvo no peito
	_add_part(BoxMesh.new(), Vector3(0.0, 1.14, 0.0), Vector3(0.46, 0.12, 0.26), Color(0.68, 0.20, 0.18))


func _add_part(mesh_res: Mesh, pos: Vector3, part_scale: Vector3, col: Color) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh_res
	inst.position = pos
	inst.scale = part_scale
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.90
	inst.material_override = mat
	_visual.add_child(inst)
	_body_meshes.append(inst)
	_base_colors.append(col)
