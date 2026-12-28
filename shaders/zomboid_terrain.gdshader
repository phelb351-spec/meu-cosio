shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// Shader de terreno estável para Android GLES3 (6 samplers, mipmaps obrigatórios, zero shimmer/crawling!)
uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap, repeat_enable;

uniform float world_size = 96.0;
uniform float uv_tiling = 24.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_world_xz;

void vertex() {
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = world_v.xz;
}

void fragment() {
	vec2 splat_uv = clamp((v_world_xz / world_size) + vec2(0.5), vec2(0.002), vec2(0.998));

	vec4 sp = texture(splat_map, splat_uv);
	float w_dirt = sp.r;
	float w_gravel = sp.g;
	float w_asphalt = sp.b;
	float w_soil = sp.a;
	float w_grass = clamp(1.0 - (w_dirt + w_gravel + w_asphalt + w_soil), 0.0, 1.0);

	// Escala limpa e estável (sem warping trigonométrico que causa tremor em GPU mobile!)
	vec2 uv_a = v_world_xz * (uv_tiling / world_size);

	vec3 final_albedo = vec3(0.0);
	float final_rough = 0.92;

	if (w_grass > 0.004) {
		// Blend suave em 2 escalas para remover repetição de grade igual Project Zomboid
		vec3 g1 = texture(grass_albedo, uv_a).rgb;
		vec3 g2 = texture(grass_albedo, uv_a * 0.37 + vec2(0.41, 0.73)).rgb;
		vec3 c_grass = mix(g1, g2, 0.38);
		float macro_p = 0.5 + 0.30 * sin(v_world_xz.x * 0.14 + v_world_xz.y * 0.09) + 0.20 * cos(v_world_xz.x * 0.27 - v_world_xz.y * 0.23);
		vec3 meadow_tint = mix(vec3(0.88, 0.86, 0.72), vec3(1.10, 1.05, 0.82), clamp(macro_p, 0.0, 1.0));
		final_albedo += (c_grass * meadow_tint) * w_grass;
		final_rough = mix(final_rough, 0.94, w_grass);
	}
	if (w_dirt > 0.004) {
		vec3 c_dirt = texture(dirt_albedo, uv_a * 0.75).rgb;
		final_albedo += c_dirt * w_dirt;
		final_rough = mix(final_rough, 0.95, w_dirt);
	}
	if (w_gravel > 0.004) {
		vec3 c_gravel = texture(gravel_albedo, uv_a * 0.65).rgb;
		final_albedo += c_gravel * w_gravel;
		final_rough = mix(final_rough, 0.90, w_gravel);
	}
	if (w_asphalt > 0.004) {
		vec3 a1 = texture(asphalt_albedo, uv_a * 0.55).rgb;
		vec3 a2 = texture(asphalt_albedo, uv_a * 0.21 + vec2(0.19, 0.57)).rgb;
		vec3 c_asphalt = mix(a1, a2, 0.45);
		final_albedo += c_asphalt * w_asphalt;
		final_rough = mix(final_rough, 0.88, w_asphalt);
	}
	if (w_soil > 0.004) {
		vec3 c_soil = texture(soil_albedo, uv_a * 0.75).rgb;
		final_albedo += c_soil * w_soil;
		final_rough = mix(final_rough, 0.96, w_soil);
	}

	if (wetness > 0.01) {
		float puddle = smoothstep(0.40, 0.85, sin(v_world_xz.x * 0.45) * cos(v_world_xz.y * 0.45) * 0.5 + 0.5) * wetness * (w_asphalt * 0.85 + w_dirt * 0.50 + w_gravel * 0.35);
		final_albedo *= mix(1.0, 0.70, wetness * 0.36 + puddle * 0.26);
		final_rough = mix(final_rough, 0.18, puddle);
		SPECULAR = mix(0.05, 0.50, puddle);
	} else {
		SPECULAR = 0.05;
	}

	ALBEDO = final_albedo;
	ROUGHNESS = clamp(final_rough, 0.18, 0.98);
}
