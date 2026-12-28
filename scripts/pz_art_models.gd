class_name PZArtModels
extends RefCounted

# Biblioteca de Modelagem 3D Artística Procedural (SurfaceTool + Shaders Animados + CPUParticles3D GLES3-Safe)
# Zero cubos/cones lisos — cada prop tem silhueta esculpida, materiais PBR, detalhes metálicos e animação viva!

static var _fire_shader: Shader = null
static var _water_shader: Shader = null
static var _mat_cache: Dictionary = {}


static func _get_fire_shader() -> Shader:
	if _fire_shader == null:
		_fire_shader = load("res://shaders/pz_fire.gdshader") as Shader
	return _fire_shader


static func _get_water_shader() -> Shader:
	if _water_shader == null:
		_water_shader = load("res://shaders/pz_water.gdshader") as Shader
	return _water_shader


static func _get_cached_mat(key: String, factory: Callable) -> Material:
	if not _mat_cache.has(key):
		_mat_cache[key] = factory.call()
	return _mat_cache[key] as Material


static func _mat_stone(tint: Color = Color(0.46, 0.44, 0.42)) -> Material:
	var key := "stone_%s" % tint.to_html(false)
	return _get_cached_mat(key, func() -> Material:
		return PBRMaterials.make_pbr("paver_stone", Vector3(1.6, 1.6, 1.6), 1.1, 0.0, tint)
	)


static func _mat_wood_weathered(tint: Color = Color(0.68, 0.56, 0.40)) -> Material:
	var key := "wood_w_%s" % tint.to_html(false)
	return _get_cached_mat(key, func() -> Material:
		return PBRMaterials.make_pbr("fence_cedar", Vector3(1.4, 1.4, 1.4), 1.0, 0.0, tint)
	)


static func _mat_plank(tint: Color = Color(0.84, 0.68, 0.46)) -> Material:
	var key := "plank_%s" % tint.to_html(false)
	return _get_cached_mat(key, func() -> Material:
		return PBRMaterials.make_pbr("wood_wall", Vector3(1.5, 0.8, 1.5), 0.9, 0.0, tint)
	)


static func _mat_iron(tint: Color = Color(0.16, 0.17, 0.18)) -> Material:
	var key := "iron_%s" % tint.to_html(false)
	return _get_cached_mat(key, func() -> Material:
		return PBRMaterials.make_solid(tint, 0.42, 0.82)
	)


static func _mat_brass() -> Material:
	return _get_cached_mat("brass", func() -> Material:
		return PBRMaterials.make_solid(Color(0.76, 0.60, 0.24), 0.32, 0.88)
	)


static func _mat_cloth(tint: Color = Color(0.86, 0.82, 0.72)) -> Material:
	var key := "cloth_%s" % tint.to_html(false)
	return _get_cached_mat(key, func() -> Material:
		return PBRMaterials.make_pbr("fabric_canvas", Vector3(2.2, 2.2, 2.2), 0.85, 0.0, tint)
	)


static func _mat_soil(tint: Color = Color(0.66, 0.52, 0.38)) -> Material:
	var key := "soil_%s" % tint.to_html(false)
	return _get_cached_mat(key, func() -> Material:
		return PBRMaterials.make_pbr("tilled_soil", Vector3(1.6, 1.6, 1.6), 1.05, 0.0, tint)
	)


static func _mat_charcoal() -> Material:
	return _get_cached_mat("charcoal", func() -> Material:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.10, 0.08, 0.07)
		m.roughness = 0.95
		return m
	)


static func _mat_ember() -> Material:
	return _get_cached_mat("ember", func() -> Material:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.34, 0.05)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.28, 0.02)
		m.emission_energy_multiplier = 2.6
		m.roughness = 0.65
		return m
	)


static func _make_flame_mat(phase: float, speed: float = 2.6, intensity: float = 1.65) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _get_fire_shader()
	sm.set_shader_parameter("phase_offset", phase)
	sm.set_shader_parameter("flame_speed", speed)
	sm.set_shader_parameter("flame_intensity", intensity)
	return sm


# === GEOMETRIAS ESCULPIDAS VIA SURFACETOOL ===

static func _make_sculpted_rock(rx: float, ry: float, rz: float, seed_val: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 5
	var segs := 8
	var verts: Array[Array] = []
	for r in range(rings + 1):
		var v_ratio := float(r) / float(rings)
		var phi := v_ratio * PI
		var row: Array = []
		for s in range(segs + 1):
			var u_ratio := float(s) / float(segs)
			var theta := u_ratio * TAU
			var nx := sin(phi) * cos(theta)
			var ny := cos(phi)
			var nz := sin(phi) * sin(theta)
			# Deformação orgânica determinística para facetamento natural de pedra
			var h := sin(nx * 5.3 + float(seed_val) * 1.7) * cos(nz * 4.9 - float(seed_val) * 0.9) * 0.19
			h += sin(ny * 6.1 + nx * 3.7 + float(seed_val)) * 0.11
			var scale_n := 1.0 + h
			var px := nx * rx * scale_n
			var py := ny * ry * scale_n
			if py < -ry * 0.45:
				py = -ry * 0.45  # Base levemente achatada para assentar no chão
			var pz := nz * rz * scale_n
			row.append([Vector3(px, py, pz), Vector2(u_ratio, v_ratio)])
		verts.append(row)
	for r in range(rings):
		for s in range(segs):
			var a: Array = verts[r][s]
			var b: Array = verts[r + 1][s]
			var c: Array = verts[r + 1][s + 1]
			var d: Array = verts[r][s + 1]
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(b[1]); st.add_vertex(b[0])
			st.set_uv(c[1]); st.add_vertex(c[0])
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(c[1]); st.add_vertex(c[0])
			st.set_uv(d[1]); st.add_vertex(d[0])
	st.generate_normals()
	return st.commit()


static func _make_soft_circle_tex(inner_col: Color, outer_col: Color, sz: int = 32) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		var dy := (float(y) - half) / half
		for x in range(sz):
			var dx := (float(x) - half) / half
			var d := sqrt(dx * dx + dy * dy)
			var t := clampf(1.0 - smoothstep(0.15, 0.98, d), 0.0, 1.0)
			var col := outer_col.lerp(inner_col, t)
			col.a *= t * t
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _make_sculpted_mound(width: float, height: float, length: float) -> ArrayMesh:
	# Cúpula elíptica orgânica em coordenadas polares (ZERO cantos retangulares!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 6
	var segs := 16
	var grid: Array[Array] = []
	for ir in range(rings + 1):
		var r_norm := float(ir) / float(rings)
		var row: Array = []
		for iseg in range(segs + 1):
			var u := float(iseg) / float(segs)
			var ang := u * TAU
			var lx := cos(ang) * r_norm
			var lz := sin(ang) * r_norm
			var edge_wobble := 1.0 + sin(ang * 3.0 + 0.7) * 0.06 + cos(ang * 5.0) * 0.04
			var dome := maxf(0.0, 1.0 - r_norm * r_norm)
			var ridge := pow(dome, 0.72) * height
			var clump := (sin(lx * 8.5 + lz * 6.0) * 0.018 + cos(lz * 10.2 - lx * 4.5) * 0.015) * dome
			var px := lx * (width * 0.5) * edge_wobble
			var pz := lz * (length * 0.5) * edge_wobble
			var py := maxf(0.0, ridge + clump)
			row.append([Vector3(px, py, pz), Vector2(lx * 0.7 + 0.5, lz * 1.1 + 0.5)])
		grid.append(row)
	for ir in range(rings):
		for iseg in range(segs):
			var a: Array = grid[ir][iseg]
			var b: Array = grid[ir + 1][iseg]
			var c: Array = grid[ir + 1][iseg + 1]
			var d: Array = grid[ir][iseg + 1]
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(b[1]); st.add_vertex(b[0])
			st.set_uv(c[1]); st.add_vertex(c[0])
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(c[1]); st.add_vertex(c[0])
			st.set_uv(d[1]); st.add_vertex(d[0])
	st.generate_normals()
	return st.commit()


static func _make_coopered_barrel_mesh(height: float = 0.84, r_bot: float = 0.34, r_mid: float = 0.41, r_top: float = 0.36) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	var profile := [
		Vector2(r_bot, 0.0),
		Vector2(r_bot * 1.06, height * 0.18),
		Vector2(r_mid, height * 0.50),
		Vector2(r_top * 1.05, height * 0.82),
		Vector2(r_top, height),
		# Borda superior grossa dobrando para dentro (barril oco de verdade!)
		Vector2(r_top - 0.045, height),
		Vector2(r_top - 0.055, height * 0.42),
	]
	for p_i in range(profile.size() - 1):
		var p0: Vector2 = profile[p_i]
		var p1: Vector2 = profile[p_i + 1]
		var v0 := float(p_i) / float(profile.size() - 1)
		var v1 := float(p_i + 1) / float(profile.size() - 1)
		for s in range(segs):
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var a0 := u0 * TAU
			var a1 := u1 * TAU
			var va := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var vb := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var vc := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			var vd := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			st.set_uv(Vector2(u0 * 3.0, v0)); st.add_vertex(va)
			st.set_uv(Vector2(u1 * 3.0, v0)); st.add_vertex(vb)
			st.set_uv(Vector2(u1 * 3.0, v1)); st.add_vertex(vc)
			st.set_uv(Vector2(u0 * 3.0, v0)); st.add_vertex(va)
			st.set_uv(Vector2(u1 * 3.0, v1)); st.add_vertex(vc)
			st.set_uv(Vector2(u0 * 3.0, v1)); st.add_vertex(vd)
	st.generate_normals()
	return st.commit()


static func _make_pleated_curtain_mesh(width: float, height: float, pleats: int = 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := pleats * 3
	var rows := 6
	var grid: Array[Array] = []
	for r in range(rows + 1):
		var vr := float(r) / float(rows)
		var row: Array = []
		for c in range(cols + 1):
			var uc := float(c) / float(cols)
			var x := (uc - 0.5) * width
			var y := (0.5 - vr) * height
			# Pregas sinusoidais mais suaves no topo (argolas) e mais amplas embaixo
			var wave_amp := lerpf(0.025, 0.055, vr)
			var z := sin(uc * float(pleats) * TAU) * wave_amp
			row.append([Vector3(x, y, z), Vector2(uc * 2.0, vr * 2.0)])
		grid.append(row)
	for r in range(rows):
		for c in range(cols):
			var a: Array = grid[r][c]
			var b: Array = grid[r][c + 1]
			var d: Array = grid[r + 1][c]
			var e: Array = grid[r + 1][c + 1]
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(b[1]); st.add_vertex(b[0])
			st.set_uv(e[1]); st.add_vertex(e[0])
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(e[1]); st.add_vertex(e[0])
			st.set_uv(d[1]); st.add_vertex(d[0])
	st.generate_normals()
	return st.commit()


static func _make_flame_cluster(scale_f: float, seed_phase: float) -> Node3D:
	var root := Node3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.76 * scale_f, 1.05 * scale_f)
	quad.subdivide_width = 3
	quad.subdivide_depth = 6

	for i in range(4):
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, 0.46 * scale_f, 0.0)
		mi.rotation_degrees.y = float(i) * 45.0
		mi.material_override = _make_flame_mat(seed_phase + float(i) * 2.35, 2.4 + float(i) * 0.25, 1.65)
		root.add_child(mi)

	# Língua interna incandescente mais rápida e compacta
	var inner_q := QuadMesh.new()
	inner_q.size = Vector2(0.46 * scale_f, 0.68 * scale_f)
	inner_q.subdivide_width = 2
	inner_q.subdivide_depth = 4
	for j in range(2):
		var im := MeshInstance3D.new()
		im.mesh = inner_q
		im.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		im.position = Vector3(0.0, 0.30 * scale_f, 0.0)
		im.rotation_degrees.y = 22.5 + float(j) * 90.0
		im.material_override = _make_flame_mat(seed_phase + 9.1 + float(j) * 3.1, 3.3, 2.0)
		root.add_child(im)

	return root


static func _make_fire_particles(scale_f: float, heavy_smoke: bool = false) -> Node3D:
	var p_root := Node3D.new()

	# 1) Fagulhas/Brasas arredondadas e brilhantes (ZERO quadrados!)
	var sparks := CPUParticles3D.new()
	sparks.name = "EmberSparks"
	sparks.amount = 18
	sparks.lifetime = 1.45
	sparks.preprocess = 0.6
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.22 * scale_f
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 28.0
	sparks.gravity = Vector3(0.18, 0.45, -0.10)
	sparks.initial_velocity_min = 0.55 * scale_f
	sparks.initial_velocity_max = 1.35 * scale_f
	sparks.scale_amount_min = 0.45
	sparks.scale_amount_max = 1.15
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.068, 0.068)
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = _make_soft_circle_tex(Color(1.0, 0.94, 0.55, 1.0), Color(1.0, 0.36, 0.02, 0.0), 24)
	smat.albedo_color = Color(1.0, 0.85, 0.35)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.54, 0.08)
	smat.emission_energy_multiplier = 2.8
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	spark_mesh.material = smat
	sparks.mesh = spark_mesh
	sparks.position = Vector3(0.0, 0.22 * scale_f, 0.0)
	p_root.add_child(sparks)

	# 2) Fumaça suave com textura circular difusa (ZERO quadrados!)
	var smoke := CPUParticles3D.new()
	smoke.name = "SmokePlume"
	smoke.amount = 14 if heavy_smoke else 10
	smoke.lifetime = 2.6
	smoke.preprocess = 1.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.18 * scale_f
	smoke.direction = Vector3(0.12, 1.0, -0.08)
	smoke.spread = 18.0
	smoke.gravity = Vector3(0.24, 0.18, -0.14)
	smoke.initial_velocity_min = 0.45
	smoke.initial_velocity_max = 0.90
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 2.3
	var smoke_grad := Gradient.new()
	smoke_grad.colors = PackedColorArray([
		Color(0.22, 0.21, 0.20, 0.0),
		Color(0.24, 0.23, 0.22, 0.38 if heavy_smoke else 0.26),
		Color(0.32, 0.32, 0.31, 0.0),
	])
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.30, 1.0])
	smoke.color_ramp = smoke_grad
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = Vector2(0.46 * scale_f, 0.46 * scale_f)
	var skmat := StandardMaterial3D.new()
	skmat.albedo_texture = _make_soft_circle_tex(Color(0.85, 0.84, 0.82, 0.85), Color(0.55, 0.55, 0.55, 0.0), 32)
	skmat.vertex_color_use_as_albedo = true
	skmat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	skmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mesh.material = skmat
	smoke.mesh = smoke_mesh
	smoke.position = Vector3(0.0, 0.72 * scale_f, 0.0)
	p_root.add_child(smoke)

	return p_root


# === 1. FOGUEIRA ARTÍSTICA COMPLETA (PEDRAS ESCULPIDAS + LENHA + CHAMA ANIMADA + FAGULHAS + TRIPÉ & PANELA) ===
static func create_campfire(pos: Vector3, with_tripod: bool = true) -> Dictionary:
	var root := Node3D.new()
	root.name = "ArtCampfire"
	root.position = Vector3(pos.x, 0.01, pos.z)

	# Mancha de fuligem e cinza no chão
	var scorch := MeshInstance3D.new()
	var sc_m := CylinderMesh.new()
	sc_m.top_radius = 0.62
	sc_m.bottom_radius = 0.66
	sc_m.height = 0.025
	sc_m.radial_segments = 16
	scorch.mesh = sc_m
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scorch.position = Vector3(0.0, 0.012, 0.0)
	scorch.material_override = _mat_charcoal()
	root.add_child(scorch)

	# Monte de cinzas + brasas incandescentes no centro
	var ash := MeshInstance3D.new()
	ash.mesh = _make_sculpted_mound(0.68, 0.11, 0.68)
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ash.material_override = PBRMaterials.make_solid(Color(0.16, 0.14, 0.13), 0.96)
	root.add_child(ash)

	var ember_mat := _mat_ember()
	for ei in range(8):
		var ang := float(ei) * 0.78 + 0.3
		var rad := 0.08 + float(ei % 3) * 0.09
		var coal := MeshInstance3D.new()
		coal.mesh = _make_sculpted_rock(0.065, 0.038, 0.055, ei * 17 + 3)
		coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coal.position = Vector3(cos(ang) * rad, 0.075, sin(ang) * rad)
		coal.material_override = ember_mat
		root.add_child(coal)

	# Anel de 11 pedras de campo esculpidas e variadas ao redor da fogueira
	var rock_count := 11
	for ri in range(rock_count):
		var ang := (float(ri) / float(rock_count)) * TAU + sin(float(ri) * 2.1) * 0.08
		var dist := 0.45 + (float((ri * 5) % 3) - 1.0) * 0.03
		var rock := MeshInstance3D.new()
		var rx := 0.12 + float(ri % 3) * 0.025
		var ry := 0.09 + float((ri + 1) % 3) * 0.02
		var rz := 0.11 + float((ri + 2) % 2) * 0.03
		rock.mesh = _make_sculpted_rock(rx, ry, rz, ri * 31 + 7)
		rock.position = Vector3(cos(ang) * dist, ry * 0.55, sin(ang) * dist)
		rock.rotation_degrees = Vector3(float((ri * 13) % 14) - 7.0, rad_to_deg(ang), float((ri * 9) % 12) - 6.0)
		var shade := 0.38 + float(ri % 4) * 0.05
		rock.material_override = _mat_stone(Color(shade, shade * 0.96, shade * 0.91))
		root.add_child(rock)

	# 5 toras de lenha cruzadas em cabana com pontas carbonizadas
	var bark_mat := _mat_wood_weathered(Color(0.46, 0.32, 0.20))
	for li in range(5):
		var lang := float(li) * (TAU / 5.0) + 0.25
		var log_root := Node3D.new()
		log_root.rotation.y = lang
		var log_mi := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.048
		lm.bottom_radius = 0.058
		lm.height = 0.72
		lm.radial_segments = 8
		log_mi.mesh = lm
		log_mi.position = Vector3(0.0, 0.18, 0.18)
		log_mi.rotation_degrees.x = -62.0
		log_mi.material_override = bark_mat
		log_root.add_child(log_mi)
		# Ponta queimada/brasa encostada no centro
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.044
		tm.bottom_radius = 0.050
		tm.height = 0.14
		tm.radial_segments = 7
		tip.mesh = tm
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tip.position = Vector3(0.0, 0.31, -0.06)
		tip.rotation_degrees.x = -62.0
		tip.material_override = ember_mat
		log_root.add_child(tip)
		root.add_child(log_root)

	# Tripé rústico de sobrevivência + panela de ferro fundido pendurada
	if with_tripod:
		var stick_mat := _mat_wood_weathered(Color(0.54, 0.42, 0.28))
		var iron_mat := _mat_iron(Color(0.12, 0.13, 0.14))
		for ti in range(3):
			var tang := float(ti) * (TAU / 3.0) + 0.4
			var pole := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.022
			pm.bottom_radius = 0.030
			pm.height = 1.28
			pm.radial_segments = 7
			pole.mesh = pm
			pole.position = Vector3(cos(tang) * 0.34, 0.56, sin(tang) * 0.34)
			pole.look_at_from_position(pole.position, Vector3(0.0, 1.12, 0.0), Vector3.UP)
			pole.rotate_object_local(Vector3.RIGHT, PI * 0.5)
			pole.material_override = stick_mat
			root.add_child(pole)
		# Corda no topo do tripé + corrente + caldeirão/panela
		var chain := MeshInstance3D.new()
		var chm := CylinderMesh.new()
		chm.top_radius = 0.012
		chm.bottom_radius = 0.012
		chm.height = 0.42
		chain.mesh = chm
		chain.position = Vector3(0.0, 0.88, 0.0)
		chain.material_override = iron_mat
		root.add_child(chain)

		var pot := MeshInstance3D.new()
		var potm := CylinderMesh.new()
		potm.top_radius = 0.16
		potm.bottom_radius = 0.13
		potm.height = 0.19
		potm.radial_segments = 12
		pot.mesh = potm
		pot.position = Vector3(0.0, 0.62, 0.0)
		pot.material_override = iron_mat
		root.add_child(pot)

		var rim := MeshInstance3D.new()
		var rimm := TorusMesh.new()
		rimm.inner_radius = 0.135
		rimm.outer_radius = 0.175
		rimm.rings = 12
		rimm.ring_segments = 6
		rim.mesh = rimm
		rim.position = Vector3(0.0, 0.71, 0.0)
		rim.material_override = iron_mat
		root.add_child(rim)

	# Chamas animadas (shader FBM multi-plano) + fagulhas + fumaça
	var flames := _make_flame_cluster(0.88, pos.x * 1.7 + pos.z * 2.3)
	flames.position = Vector3(0.0, 0.06, 0.0)
	root.add_child(flames)

	var fx := _make_fire_particles(0.95, false)
	root.add_child(fx)

	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.56, 0.18)
	fl.light_energy = 2.8
	fl.omni_range = 9.0
	fl.omni_attenuation = 1.25
	fl.position = Vector3(0.0, 0.62, 0.0)
	root.add_child(fl)

	return {"node": root, "light": fl}


# === 2. FOGO DE MOLOTOV (MANCHA QUEIMADA + CACOS DE GARRAFA + CHAMAS ESPALHADAS + FUMAÇA DENSA) ===
static func create_molotov_fire(pos: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.name = "ArtMolotovFire"
	root.position = Vector3(pos.x, 0.01, pos.z)

	var scorch := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 1.05
	sm.bottom_radius = 1.10
	sm.height = 0.018
	sm.radial_segments = 16
	scorch.mesh = sm
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scorch.material_override = _mat_charcoal()
	root.add_child(scorch)

	# Cacos de garrafa verde quebrada
	var glass_mat := PBRMaterials.make_solid(Color(0.24, 0.56, 0.22, 0.85), 0.14, 0.05, true)
	for gi in range(5):
		var sh := MeshInstance3D.new()
		var shm := PrismMesh.new()
		shm.size = Vector3(0.12, 0.04, 0.08)
		sh.mesh = shm
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := float(gi) * 1.25
		sh.position = Vector3(cos(a) * 0.42, 0.025, sin(a) * 0.42)
		sh.rotation_degrees = Vector3(72.0, rad_to_deg(a), 14.0)
		sh.material_override = glass_mat
		root.add_child(sh)

	# 3 focos de chamas vivas dançando
	for fi in range(3):
		var off := Vector3.ZERO if fi == 0 else Vector3(cos(float(fi) * 2.4) * 0.45, 0.0, sin(float(fi) * 2.4) * 0.45)
		var fc := _make_flame_cluster(1.05 if fi == 0 else 0.72, pos.x + float(fi) * 4.7)
		fc.position = off
		root.add_child(fc)

	root.add_child(_make_fire_particles(1.15, true))

	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.46, 0.12)
	fl.light_energy = 3.2
	fl.omni_range = 10.5
	fl.position = Vector3(0.0, 0.78, 0.0)
	root.add_child(fl)

	return {"node": root, "light": fl}


# === 3. BARRIL COLETOR DE CHUVA ARTESANAL (CAVALETE + ADUELAS CURVAS + AROS DE FERRO + TORNEIRA + ÁGUA ANIMADA) ===
static func create_rain_barrel(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "ArtRainBarrel"
	root.position = Vector3(pos.x, 0.0, pos.z)

	var stand_mat := _mat_wood_weathered(Color(0.56, 0.44, 0.30))
	var barrel_mat := _mat_plank(Color(0.72, 0.56, 0.38))
	var iron_mat := _mat_iron(Color(0.18, 0.19, 0.21))
	var brass_mat := _mat_brass()

	# Base / cavalete elevado de madeira (4 pés + travessas)
	var base_h := 0.20
	for lx in [-0.26, 0.26]:
		for lz in [-0.26, 0.26]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.08, base_h, 0.08)
			leg.mesh = lm
			leg.position = Vector3(lx, base_h * 0.5, lz)
			leg.material_override = stand_mat
			root.add_child(leg)
	for sx in [-0.26, 0.26]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.06, 0.62)
		beam.mesh = bm
		beam.position = Vector3(sx, base_h - 0.03, 0.0)
		beam.material_override = stand_mat
		root.add_child(beam)

	# Corpo do barril tanoeiro esculpido (oco no topo!)
	var body := MeshInstance3D.new()
	body.mesh = _make_coopered_barrel_mesh(0.84, 0.34, 0.41, 0.36)
	body.position = Vector3(0.0, base_h, 0.0)
	body.material_override = barrel_mat
	root.add_child(body)

	# 3 aros de ferro forjado com rebites
	for hspec in [[0.14, 0.365], [0.42, 0.415], [0.70, 0.385]]:
		var hoop := MeshInstance3D.new()
		var hm := TorusMesh.new()
		hm.inner_radius = float(hspec[1]) - 0.018
		hm.outer_radius = float(hspec[1]) + 0.014
		hm.rings = 18
		hm.ring_segments = 6
		hoop.mesh = hm
		hoop.scale = Vector3(1.0, 1.8, 1.0)
		hoop.position = Vector3(0.0, base_h + float(hspec[0]), 0.0)
		hoop.material_override = iron_mat
		root.add_child(hoop)

	# Torneira de latão na base do barril
	var tap_pipe := MeshInstance3D.new()
	var tpm := CylinderMesh.new()
	tpm.top_radius = 0.024
	tpm.bottom_radius = 0.024
	tpm.height = 0.14
	tap_pipe.mesh = tpm
	tap_pipe.position = Vector3(0.0, base_h + 0.14, 0.40)
	tap_pipe.rotation_degrees.x = 90.0
	tap_pipe.material_override = brass_mat
	root.add_child(tap_pipe)

	var tap_nozzle := MeshInstance3D.new()
	var tnm := CylinderMesh.new()
	tnm.top_radius = 0.020
	tnm.bottom_radius = 0.018
	tnm.height = 0.09
	tap_nozzle.mesh = tnm
	tap_nozzle.position = Vector3(0.0, base_h + 0.10, 0.46)
	tap_nozzle.material_override = brass_mat
	root.add_child(tap_nozzle)

	var valve := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.09, 0.022, 0.026)
	valve.mesh = vm
	valve.position = Vector3(0.0, base_h + 0.19, 0.43)
	valve.material_override = PBRMaterials.make_solid(Color(0.72, 0.14, 0.12), 0.45, 0.25)
	root.add_child(valve)

	# Superfície de água animada (shader de ondulação de chuva!)
	var water := MeshInstance3D.new()
	water.name = "WaterSurface"
	var wm := CylinderMesh.new()
	wm.top_radius = 0.315
	wm.bottom_radius = 0.315
	wm.height = 0.02
	wm.radial_segments = 16
	water.mesh = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(0.0, base_h + 0.56, 0.0)
	var wmat := ShaderMaterial.new()
	wmat.shader = _get_water_shader()
	water.material_override = wmat
	root.add_child(water)
	root.set_meta("water_mesh", water)
	root.set_meta("base_h", base_h)

	return root


# === 4. BARRICADA DE PORTA REALISTA (TÁBUA DESGASTADA + PREGOS ENFERRUJADOS + INCLINAÇÃO NATURAL) ===
static func create_barricade_plank(door_pos: Vector3, slot: int) -> Node3D:
	var root := Node3D.new()
	root.name = "ArtBarricade_%d" % slot
	var y_off := 0.58 + float((slot - 1) % 4) * 0.36
	var x_layer := 0.08 + float(int((slot - 1) / 4)) * 0.075
	root.position = Vector3(door_pos.x + x_layer, y_off, door_pos.z)
	var tilts := [-4.5, 3.8, -2.6, 5.2]
	root.rotation_degrees.x = tilts[(slot - 1) % tilts.size()]

	# Tábua principal com madeira PBR levemente envelhecida
	var shade := 0.78 + float((slot * 7) % 3) * 0.07
	var plank := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.21, 1.56)
	plank.mesh = bm
	plank.material_override = _mat_plank(Color(shade, shade * 0.84, shade * 0.58))
	root.add_child(plank)

	# Borda chanfrada / lasca lateral para quebrar silhueta retangular
	var strip := MeshInstance3D.new()
	var stm := BoxMesh.new()
	stm.size = Vector3(0.025, 0.045, 1.48)
	strip.mesh = stm
	strip.position = Vector3(0.024, 0.075, 0.02)
	strip.material_override = _mat_wood_weathered(Color(0.56, 0.44, 0.30))
	root.add_child(strip)

	# 4 cabeças de pregos de ferro enferrujado nas duas pontas
	var nail_mat := _mat_iron(Color(0.24, 0.17, 0.14))
	for nz in [-0.64, 0.64]:
		for ny in [-0.055, 0.055]:
			var nail := MeshInstance3D.new()
			var nm := CylinderMesh.new()
			nm.top_radius = 0.018
			nm.bottom_radius = 0.014
			nm.height = 0.028
			nm.radial_segments = 6
			nail.mesh = nm
			nail.position = Vector3(0.032, ny, nz)
			nail.rotation_degrees.z = 90.0
			nail.material_override = nail_mat
			root.add_child(nail)

	return root


# === 5. COVA ESCULPIDA (MONTE ORGÂNICO DE TERRA + PEDRINHAS + CRUZ AMARRADA COM CORDA) ===
static func create_grave_mound(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "ArtGraveMound"
	root.position = Vector3(pos.x, 0.0, pos.z)

	# Monte de terra esculpido em cúpula irregular (NÃO é um bloco retangular!)
	var mound := MeshInstance3D.new()
	mound.mesh = _make_sculpted_mound(0.96, 0.24, 1.82)
	mound.material_override = _mat_soil(Color(0.58, 0.45, 0.32))
	root.add_child(mound)

	# 6 pedrinhas / torrões espalhados na borda da cova
	for pi in range(6):
		var a := float(pi) * 1.05 + 0.4
		var peb := MeshInstance3D.new()
		peb.mesh = _make_sculpted_rock(0.08, 0.05, 0.07, pi * 23 + 11)
		peb.position = Vector3(cos(a) * 0.46, 0.035, sin(a) * 0.82)
		peb.material_override = _mat_stone(Color(0.44, 0.41, 0.38))
		root.add_child(peb)

	# Cruz artesanal inclinada levemente + amarração de corda no centro
	var cross := Node3D.new()
	cross.position = Vector3(0.0, 0.0, -0.78)
	cross.rotation_degrees = Vector3(4.0, 6.0, -3.5)
	var wood_m := _mat_wood_weathered(Color(0.50, 0.38, 0.25))

	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.085, 0.92, 0.065)
	post.mesh = pm
	post.position = Vector3(0.0, 0.46, 0.0)
	post.material_override = wood_m
	cross.add_child(post)

	var bar := MeshInstance3D.new()
	var brm := BoxMesh.new()
	brm.size = Vector3(0.52, 0.078, 0.058)
	bar.mesh = brm
	bar.position = Vector3(0.0, 0.66, 0.035)
	bar.rotation_degrees.z = -2.5
	bar.material_override = wood_m
	cross.add_child(bar)

	# Amarração de corda rústica cruzando no encontro das madeiras
	var rope_mat := _mat_cloth(Color(0.68, 0.60, 0.44))
	for rot_z in [42.0, -42.0]:
		var lash := MeshInstance3D.new()
		var lm := TorusMesh.new()
		lm.inner_radius = 0.052
		lm.outer_radius = 0.072
		lm.rings = 10
		lm.ring_segments = 6
		lash.mesh = lm
		lash.position = Vector3(0.0, 0.66, 0.018)
		lash.rotation_degrees = Vector3(90.0, 0.0, rot_z)
		lash.material_override = rope_mat
		cross.add_child(lash)

	# Pedra chata de apoio na base da cruz
	var stone_base := MeshInstance3D.new()
	stone_base.mesh = _make_sculpted_rock(0.18, 0.10, 0.14, 99)
	stone_base.position = Vector3(0.0, 0.06, 0.09)
	stone_base.material_override = _mat_stone(Color(0.48, 0.47, 0.44))
	cross.add_child(stone_base)

	root.add_child(cross)
	return root


# === 6. CORDA DE LENÇOL COM NÓS E TECIDO (PRONTO PARA BALANÇO NO VENTO) ===
static func create_sheet_rope(anchor_pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "ArtSheetRope"
	root.position = anchor_pos

	var cloth_mat := _mat_cloth(Color(0.88, 0.85, 0.78))
	var cloth_alt := _mat_cloth(Color(0.76, 0.80, 0.84))

	# Laço preso no peitoril da janela
	var anchor_loop := MeshInstance3D.new()
	var alm := TorusMesh.new()
	alm.inner_radius = 0.05
	alm.outer_radius = 0.085
	alm.rings = 10
	alm.ring_segments = 6
	anchor_loop.mesh = alm
	anchor_loop.material_override = cloth_mat
	root.add_child(anchor_loop)

	# 6 segmentos torcidos + 5 nós volumosos ao longo da queda
	for i in range(6):
		var seg := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.042
		sm.bottom_radius = 0.036
		sm.height = 0.42
		sm.radial_segments = 8
		seg.mesh = sm
		seg.position = Vector3(0.0, -0.22 - float(i) * 0.39, 0.02 * sin(float(i) * 1.4))
		seg.rotation_degrees.z = -4.0 if (i % 2 == 0) else 4.0
		seg.material_override = cloth_mat if (i % 2 == 0) else cloth_alt
		root.add_child(seg)

		if i < 5:
			var knot := MeshInstance3D.new()
			knot.mesh = _make_sculpted_rock(0.072, 0.065, 0.068, i * 19 + 5)
			knot.position = Vector3(0.0, -0.41 - float(i) * 0.39, 0.02)
			knot.material_override = cloth_mat
			root.add_child(knot)

	return root


# === 7. CORTINAS PLISSADAS COM VARÃO E ARGOLAS ===
static func create_pleated_curtain(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "ArtPleatedCurtain"
	root.position = pos

	var rod := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.022
	rm.bottom_radius = 0.022
	rm.height = 1.56
	rm.radial_segments = 8
	rod.mesh = rm
	rod.rotation_degrees.z = 90.0
	rod.position = Vector3(0.0, 0.72, 0.02)
	rod.material_override = _mat_wood_weathered(Color(0.32, 0.22, 0.14))
	root.add_child(rod)

	var brass := _mat_brass()
	for rx in [-0.78, 0.78]:
		var fin := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.042
		fm.height = 0.084
		fin.mesh = fm
		fin.position = Vector3(rx, 0.72, 0.02)
		fin.material_override = brass
		root.add_child(fin)

	var drape := MeshInstance3D.new()
	drape.mesh = _make_pleated_curtain_mesh(1.42, 1.42, 9)
	drape.material_override = _mat_cloth(Color(0.80, 0.73, 0.62))
	root.add_child(drape)

	return root


# === 8. PLANTIO VIVO EM 3D NA HORTA (ESTÁGIOS 0→3 COM ESTACA, FOLHAS E TOMATES MADUROS) ===
static func create_crop_cluster(pos: Vector3, stage: int) -> Node3D:
	var root := Node3D.new()
	root.name = "ArtCropStage_%d" % stage
	root.position = pos

	var leaf_mat := PBRMaterials.make_pbr("hedge_leaves", Vector3(1.5, 1.5, 1.5), 0.7, 0.0, Color(0.56, 0.76, 0.36))
	var stake_mat := _mat_wood_weathered(Color(0.58, 0.46, 0.30))
	var fruit_mat := PBRMaterials.make_solid(Color(0.86, 0.14, 0.10), 0.28)

	for idx in range(4):
		var off := Vector3(-0.75 + float(idx) * 0.50, 0.0, -0.18 if (idx % 2 == 0) else 0.18)
		var mound := MeshInstance3D.new()
		mound.mesh = _make_sculpted_mound(0.36, 0.08, 0.36)
		mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mound.position = off
		mound.material_override = _mat_soil(Color(0.42, 0.32, 0.22))
		root.add_child(mound)

		if stage >= 1:
			var sc := 0.35 if stage == 1 else (0.72 if stage == 2 else 1.05)
			var bush := MeshInstance3D.new()
			bush.mesh = _make_sculpted_rock(0.18 * sc, 0.24 * sc, 0.18 * sc, idx * 13 + stage * 5)
			bush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bush.position = off + Vector3(0.0, 0.16 * sc, 0.0)
			bush.material_override = leaf_mat
			root.add_child(bush)

		if stage >= 2:
			var stake := MeshInstance3D.new()
			var stm := CylinderMesh.new()
			stm.top_radius = 0.015
			stm.bottom_radius = 0.018
			stm.height = 0.55
			stake.mesh = stm
			stake.position = off + Vector3(0.06, 0.28, 0.0)
			stake.material_override = stake_mat
			root.add_child(stake)

		if stage >= 3:
			for fi in range(3):
				var fr := MeshInstance3D.new()
				var fm := SphereMesh.new()
				fm.radius = 0.042
				fm.height = 0.082
				fr.mesh = fm
				fr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var a := float(fi) * 2.1 + float(idx)
				fr.position = off + Vector3(cos(a) * 0.13, 0.24 + float(fi) * 0.05, sin(a) * 0.13)
				fr.material_override = fruit_mat
				root.add_child(fr)

	return root


# === 9. RESPINGO DE SANGUE ORGÂNICO NO CHÃO ===
static func create_blood_splatter(pos: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes := 12
	var center := Vector3.ZERO
	var seed_b := pos.x * 13.7 + pos.z * 9.3
	var pts: Array[Vector3] = []
	for i in range(lobes):
		var a := (float(i) / float(lobes)) * TAU
		var r := 0.24 + sin(a * 3.0 + seed_b) * 0.09 + cos(a * 5.0 - seed_b) * 0.06
		pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	for i in range(lobes):
		var p1 := pts[i]
		var p2 := pts[(i + 1) % lobes]
		st.set_normal(Vector3.UP)
		st.add_vertex(center)
		st.set_normal(Vector3.UP)
		st.add_vertex(p2)
		st.set_normal(Vector3.UP)
		st.add_vertex(p1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, 0.028, pos.z)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.36, 0.025, 0.025, 0.88)
	bm.roughness = 0.26
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = bm
	return mi
