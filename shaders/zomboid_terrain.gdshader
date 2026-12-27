shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat_map : filter_linear, repeat_disable;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_rough : filter_linear_mipmap, repeat_enable;

uniform float world_size = 96.0;
uniform float uv_tiling = 52.0;
uniform float displacement_strength = 0.055;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_world_xz;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_world(vec2 p) {
	float v = 0.0;
	v += value_noise(p) * 0.55;
	v += value_noise(p * 2.13 + vec2(13.7, 5.2)) * 0.30;
	v += value_noise(p * 4.71 + vec2(3.1, 19.4)) * 0.15;
	return v;
}

vec2 rot_uv(vec2 uv, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	return mat2(vec2(c, -s), vec2(s, c)) * uv;
}

void vertex() {
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = world_v.xz;

	vec2 splat_uv = (world_v.xz / world_size) + vec2(0.5);
	vec4 sp = texture(splat_map, splat_uv);
	float w_dirt = sp.r;
	float w_gravel = sp.g;
	float w_asphalt = sp.b;
	float w_soil = sp.a;
	float w_grass = clamp(1.0 - (w_dirt + w_gravel + w_asphalt + w_soil), 0.0, 1.0);

	vec2 tile_uv = UV * uv_tiling;
	float h_grass = texture(grass_height, tile_uv).r;
	float h_dirt = texture(dirt_height, tile_uv * 0.85).r;
	float h_gravel = texture(gravel_height, tile_uv * 0.95).r;
	float h_soil = texture(soil_height, tile_uv * 0.80).r;

	float disp = 0.0;
	disp += w_grass * (h_grass - 0.5) * displacement_strength * 0.45;
	disp += w_dirt * ((h_dirt - 0.5) * displacement_strength * 0.85 - 0.012);
	disp += w_gravel * (h_gravel - 0.5) * displacement_strength * 0.25;
	disp += w_asphalt * (-0.010);
	disp += w_soil * (h_soil * displacement_strength * 1.40 + 0.015);
	VERTEX.y += disp;
}

void fragment() {
	vec2 splat_uv = (v_world_xz / world_size) + vec2(0.5);
	vec4 sp_raw = texture(splat_map, splat_uv);

	// Distorção orgânica multi-escala nas bordas entre grama, terra e estrada rural (ZERO recorte geométrico duro de Lego!)
	float warp_x = (fbm_world(v_world_xz * 1.45 + vec2(2.3, 7.1)) - 0.5) * 0.0085 + (fbm_world(v_world_xz * 4.2) - 0.5) * 0.0032;
	float warp_z = (fbm_world(v_world_xz * 1.45 + vec2(17.9, 4.4)) - 0.5) * 0.0085 + (fbm_world(v_world_xz * 4.2 + vec2(8.1, 3.3)) - 0.5) * 0.0032;
	vec4 sp_org = texture(splat_map, clamp(splat_uv + vec2(warp_x, warp_z), vec2(0.002), vec2(0.998)));

	// Mantém asfalto urbano + horta nítidos, mas mistura terra/cascalho/grama com borda orgânica mastigada pela relva!
	float w_asphalt = sp_raw.b;
	float w_soil = sp_raw.a;
	float w_dirt = mix(sp_org.r, sp_raw.r, step(0.5, w_asphalt + w_soil));
	float w_gravel = mix(sp_org.g, sp_raw.g, step(0.5, w_asphalt + w_soil));
	float w_grass = clamp(1.0 - (w_dirt + w_gravel + w_asphalt + w_soil), 0.0, 1.0);

	// UVs em escala mundial nítida + segunda camada rotacionada para ZERO repetição visível!
	vec2 uv_a = v_world_xz * (uv_tiling / world_size);
	vec2 uv_b = rot_uv(uv_a * 0.73 + vec2(3.7, 8.1), 0.85);
	float anti_tile = smoothstep(0.22, 0.78, fbm_world(v_world_xz * 0.16));

	float h_grass = texture(grass_height, uv_a).r;
	float h_dirt = mix(texture(dirt_height, uv_a * 0.85).r, texture(dirt_height, uv_b * 0.85).r, anti_tile);
	float h_gravel = mix(texture(gravel_height, uv_a * 0.95).r, texture(gravel_height, uv_b * 0.95).r, anti_tile);
	float h_asphalt = mix(texture(asphalt_height, uv_a * 0.80).r, texture(asphalt_height, uv_b * 0.80).r, anti_tile);
	float h_soil = texture(soil_height, uv_a * 0.78).r;

	// Height-Blend suave nas transições orgânicas (lâminas de grama avançam sobre a terra e estrada!)
	float edge_jitter = (fbm_world(v_world_xz * 3.6) - 0.5) * 0.20;
	float depth = 0.24;
	float m_grass = w_grass > 0.005 ? w_grass + h_grass * 0.42 + edge_jitter : -1.0;
	float m_dirt = w_dirt > 0.005 ? w_dirt + h_dirt * 0.30 : -1.0;
	float m_gravel = w_gravel > 0.005 ? w_gravel + h_gravel * 0.22 : -1.0;
	float m_asphalt = w_asphalt > 0.005 ? w_asphalt + h_asphalt * 0.16 : -1.0;
	float m_soil = w_soil > 0.005 ? w_soil + h_soil * 0.34 : -1.0;

	float ma = max(max(max(m_grass, m_dirt), max(m_gravel, m_asphalt)), m_soil) - depth;
	float b_grass = max(m_grass - ma, 0.0) * step(0.005, w_grass);
	float b_dirt = max(m_dirt - ma, 0.0) * step(0.005, w_dirt);
	float b_gravel = max(m_gravel - ma, 0.0) * step(0.005, w_gravel);
	float b_asphalt = max(m_asphalt - ma, 0.0) * step(0.005, w_asphalt);
	float b_soil = max(m_soil - ma, 0.0) * step(0.005, w_soil);
	float b_sum = max(b_grass + b_dirt + b_gravel + b_asphalt + b_soil, 0.0001);

	b_grass /= b_sum;
	b_dirt /= b_sum;
	b_gravel /= b_sum;
	b_asphalt /= b_sum;
	b_soil /= b_sum;

	// Grama mantém orientação vertical das lâminas (misturando escalas diferentes para visual orgânico de PZ!)
	vec3 c_grass = mix(texture(grass_albedo, uv_a * 0.92).rgb, texture(grass_albedo, uv_a * 0.58 + vec2(4.1, 2.3)).rgb, anti_tile * 0.52);
	vec3 c_dirt = mix(texture(dirt_albedo, uv_a * 0.85).rgb, texture(dirt_albedo, uv_b * 0.85).rgb, anti_tile);
	vec3 c_gravel = mix(texture(gravel_albedo, uv_a * 0.95).rgb, texture(gravel_albedo, uv_b * 0.95).rgb, anti_tile) * vec3(0.75, 0.74, 0.70);
	vec3 c_asphalt = mix(texture(asphalt_albedo, uv_a * 0.72).rgb, texture(asphalt_albedo, uv_b * 0.72).rgb, anti_tile);
	vec3 c_soil = texture(soil_albedo, uv_a * 0.78).rgb;

	vec3 n_grass = texture(grass_normal, uv_a * 0.92).rgb;
	vec3 n_dirt = texture(dirt_normal, uv_a * 0.85).rgb;
	vec3 n_gravel = texture(gravel_normal, uv_a * 0.95).rgb;
	vec3 n_asphalt = texture(asphalt_normal, uv_a * 0.72).rgb;
	vec3 n_soil = texture(soil_normal, uv_a * 0.78).rgb;

	float r_grass = texture(grass_rough, uv_a * 0.92).r;
	float r_dirt = texture(dirt_rough, uv_a * 0.85).r;
	float r_gravel = texture(gravel_rough, uv_a * 0.95).r;
	float r_asphalt = texture(asphalt_rough, uv_a * 0.72).r;
	float r_soil = texture(soil_rough, uv_a * 0.78).r;

	vec3 final_albedo = c_grass * b_grass + c_dirt * b_dirt + c_gravel * b_gravel + c_asphalt * b_asphalt + c_soil * b_soil;
	vec3 final_normal = n_grass * b_grass + n_dirt * b_dirt + n_gravel * b_gravel + n_asphalt * b_asphalt + n_soil * b_soil;
	float final_rough = r_grass * b_grass + r_dirt * b_dirt + r_gravel * b_gravel + r_asphalt * b_asphalt + r_soil * b_soil;
	float final_height = h_grass * b_grass + h_dirt * b_dirt + h_gravel * b_gravel + h_asphalt * b_asphalt + h_soil * b_soil;

	// Variação macro rica de prado de Kentucky (oliva-cáqui dessaturado, palha seca, solo escuro — EXATO ndfhdb.jpg!)
	float macro_patch = fbm_world(v_world_xz * 0.14);
	float mid_patch = fbm_world(v_world_xz * 0.55 + vec2(5.2, 13.7));
	float fine_stain = fbm_world(v_world_xz * 0.42 + vec2(9.4, 21.7));

	vec3 meadow_tint = mix(vec3(0.90, 0.81, 0.64), vec3(1.18, 0.98, 0.66), smoothstep(0.24, 0.78, macro_patch));
	meadow_tint *= mix(0.84, 1.12, smoothstep(0.25, 0.75, mid_patch));
	// Manchas sutis de terra/palha aparecendo no meio do gramado
	float dry_soil = smoothstep(0.65, 0.83, fbm_world(v_world_xz * 0.34 + vec2(31.0, 14.0))) * b_grass * 0.44;
	final_albedo *= mix(vec3(1.0), meadow_tint, b_grass);
	final_albedo = mix(final_albedo, c_dirt * 0.86, dry_soil);

	// Rastos sutis de pneu e desgaste mineral no asfalto e na estrada rural!
	float tire_lane = sin(v_world_xz.y * 1.15) * 0.5 + 0.5;
	float asphalt_wear = (fbm_world(v_world_xz * 0.28 + vec2(3.0, 11.0)) - 0.5) * 0.14 + (tire_lane - 0.5) * 0.04;
	final_albedo *= (1.0 - asphalt_wear * b_asphalt);
	float grime_spot = smoothstep(0.60, 0.84, fine_stain) * (b_gravel * 0.18 + b_asphalt * 0.22 + b_dirt * 0.24);
	final_albedo *= (1.0 - grime_spot);

	// Efeito de chuva / poças noturnas
	float puddle_mask = smoothstep(0.45, 0.20, final_height) * wetness * (b_asphalt * 0.88 + b_dirt * 0.65 + b_gravel * 0.45 + b_grass * 0.18);
	final_albedo *= mix(1.0, 0.68, wetness * 0.42 + puddle_mask * 0.34);
	final_rough = mix(final_rough, 0.14, puddle_mask);
	final_normal = mix(final_normal, vec3(0.5, 0.5, 1.0), puddle_mask * 0.85);

	ALBEDO = final_albedo;
	NORMAL_MAP = final_normal;
	NORMAL_MAP_DEPTH = 0.95;
	ROUGHNESS = clamp(final_rough, 0.18, 0.98);
	SPECULAR = mix(0.08, 0.62, puddle_mask);
}
