shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// Shader de terreno otimizado para OpenGL ES 3.0 Mobile (apenas 6 samplers <= limite 16 do Android!)
uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap, repeat_enable;

uniform float world_size = 96.0;
uniform float uv_tiling = 48.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_world_xz;

void vertex() {
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = world_v.xz;
}

void fragment() {
	vec2 splat_uv = clamp((v_world_xz / world_size) + vec2(0.5), vec2(0.002), vec2(0.998));

	// Distorção orgânica barata (sem FBM pesado) para bordas naturais entre grama e terra
	float w_sin = sin(v_world_xz.x * 1.3 + v_world_xz.y * 0.9) * 0.0038;
	float w_cos = cos(v_world_xz.x * 0.85 - v_world_xz.y * 1.45) * 0.0038;
	vec4 sp_raw = texture(splat_map, splat_uv);
	vec4 sp_org = texture(splat_map, clamp(splat_uv + vec2(w_sin, w_cos), vec2(0.002), vec2(0.998)));

	float w_asphalt = sp_raw.b;
	float w_soil = sp_raw.a;
	float hard_mask = step(0.5, w_asphalt + w_soil);
	float w_dirt = mix(sp_org.r, sp_raw.r, hard_mask);
	float w_gravel = mix(sp_org.g, sp_raw.g, hard_mask);
	float w_grass = clamp(1.0 - (w_dirt + w_gravel + w_asphalt + w_soil), 0.0, 1.0);

	vec2 uv_a = v_world_xz * (uv_tiling / world_size);

	vec3 final_albedo = vec3(0.0);
	float final_rough = 0.90;

	if (w_grass > 0.005) {
		vec3 c_grass = texture(grass_albedo, uv_a * 0.90).rgb;
		// Variação macro leve estilo prado de Kentucky (oliva-cáqui dessaturado PZ)
		float patch_v = 0.5 + 0.28 * sin(v_world_xz.x * 0.19 + v_world_xz.y * 0.13) + 0.22 * cos(v_world_xz.x * 0.41 - v_world_xz.y * 0.37);
		vec3 meadow_tint = mix(vec3(0.88, 0.82, 0.64), vec3(1.14, 0.98, 0.68), clamp(patch_v, 0.0, 1.0));
		final_albedo += (c_grass * meadow_tint) * w_grass;
		final_rough = mix(final_rough, 0.92, w_grass);
	}
	if (w_dirt > 0.005) {
		vec3 c_dirt = texture(dirt_albedo, uv_a * 0.85).rgb;
		final_albedo += c_dirt * w_dirt;
		final_rough = mix(final_rough, 0.94, w_dirt);
	}
	if (w_gravel > 0.005) {
		vec3 c_gravel = texture(gravel_albedo, uv_a * 0.95).rgb * vec3(0.76, 0.75, 0.71);
		final_albedo += c_gravel * w_gravel;
		final_rough = mix(final_rough, 0.88, w_gravel);
	}
	if (w_asphalt > 0.005) {
		vec3 c_asphalt = texture(asphalt_albedo, uv_a * 0.72).rgb;
		float wear = 0.94 + 0.06 * sin(v_world_xz.y * 1.15 + v_world_xz.x * 0.35);
		final_albedo += (c_asphalt * wear) * w_asphalt;
		final_rough = mix(final_rough, 0.84, w_asphalt);
	}
	if (w_soil > 0.005) {
		vec3 c_soil = texture(soil_albedo, uv_a * 0.78).rgb;
		final_albedo += c_soil * w_soil;
		final_rough = mix(final_rough, 0.95, w_soil);
	}

	// Efeito de chuva / piso molhado leve
	if (wetness > 0.01) {
		float puddle = smoothstep(0.35, 0.85, sin(v_world_xz.x * 0.55) * cos(v_world_xz.y * 0.55) * 0.5 + 0.5) * wetness * (w_asphalt * 0.85 + w_dirt * 0.55 + w_gravel * 0.40);
		final_albedo *= mix(1.0, 0.68, wetness * 0.38 + puddle * 0.28);
		final_rough = mix(final_rough, 0.18, puddle);
		SPECULAR = mix(0.08, 0.55, puddle);
	} else {
		SPECULAR = 0.08;
	}

	ALBEDO = final_albedo;
	ROUGHNESS = clamp(final_rough, 0.18, 0.98);
}
