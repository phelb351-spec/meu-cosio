class_name PBRMaterials
extends RefCounted

const TEX_DIR := "res://assets/textures/"


static func load_tex(filename: String) -> Texture2D:
	var path := TEX_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func make_pbr(
	prefix: String,
	uv_scale: Vector3 = Vector3.ONE,
	normal_scale: float = 1.25,
	height_scale: float = 0.04,
	albedo_tint: Color = Color.WHITE,
	transparent: bool = false,
	triplanar: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo_tint
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY

	var albedo := load_tex(prefix + "_albedo.png")
	if albedo:
		mat.albedo_texture = albedo

	var normal := load_tex(prefix + "_normal.png")
	if normal:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = normal_scale

	var rough := load_tex(prefix + "_roughness.png")
	if rough:
		mat.roughness_texture = rough
		mat.roughness = 1.0
	else:
		mat.roughness = 0.88

	var height := load_tex(prefix + "_height.png")
	if height and height_scale > 0.0001:
		mat.heightmap_enabled = true
		mat.heightmap_texture = height
		mat.heightmap_scale = height_scale
		mat.heightmap_deep_parallax = true
		mat.heightmap_min_layers = 8
		mat.heightmap_max_layers = 24

	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY

	return mat


static func make_solid(
	color: Color,
	rough: float = 0.85,
	metal: float = 0.0,
	transparent: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat
