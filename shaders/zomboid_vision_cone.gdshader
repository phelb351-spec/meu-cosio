shader_type canvas_item;

// Cone de visão + névoa atmosférica + escuridão real "Sem Luz / Apagão" otimizado para Android!
uniform vec2 player_uv = vec2(0.5, 0.5);
uniform vec2 facing_dir = vec2(0.707, 0.707);
uniform float aspect = 1.7777;
uniform float vision_strength : hint_range(0.0, 0.96) = 0.24;
uniform float cone_half_angle : hint_range(0.3, 2.2) = 1.15;
uniform float hearing_radius : hint_range(0.05, 0.40) = 0.16;
uniform float view_distance : hint_range(0.20, 1.50) = 0.78;
uniform float flashlight_boost : hint_range(0.0, 1.0) = 0.0;
uniform float mist_density : hint_range(0.0, 0.65) = 0.0;
uniform vec4 fog_color : source_color = vec4(0.02, 0.03, 0.04, 1.0);
uniform vec4 mist_color : source_color = vec4(0.68, 0.74, 0.78, 1.0);

void fragment() {
	vec2 delta = SCREEN_UV - player_uv;
	delta.x *= aspect;
	float dist = length(delta);

	vec2 dir = dist > 0.0001 ? delta / dist : facing_dir;
	vec2 fwd = normalize(vec2(facing_dir.x * aspect, facing_dir.y));

	float near_vis = 1.0 - smoothstep(hearing_radius * 0.55, hearing_radius * 1.35, dist);

	// Sem acos() (usa cosseno direto — muito mais leve por pixel no celular!)
	float cos_ang = dot(dir, fwd);
	float c_inner = cos(cone_half_angle * 0.68);
	float c_outer = cos(min(cone_half_angle * 1.15, 3.12));
	float cone_vis = smoothstep(c_outer, c_inner, cos_ang);
	float range_fade = 1.0 - smoothstep(view_distance * 0.58, view_distance * 1.12, dist);

	float flash_vis = 0.0;
	if (flashlight_boost > 0.01) {
		float flash_cone = smoothstep(0.904, 0.976, cos_ang);
		float flash_range = 1.0 - smoothstep(0.45, 0.92, dist);
		flash_vis = flash_cone * flash_range * flashlight_boost;
	}

	float visibility = clamp(max(max(near_vis, cone_vis * range_fade), flash_vis), 0.0, 1.0);

	vec2 vig_d = (SCREEN_UV - vec2(0.5)) * vec2(aspect * 0.6, 1.0);
	float vignette = smoothstep(0.52, 1.08, length(vig_d)) * 0.24;

	float darkness = clamp((1.0 - visibility) * vision_strength + vignette * min(vision_strength, 0.65), 0.0, 0.94);

	vec4 out_col = vec4(fog_color.rgb, darkness);
	if (mist_density > 0.005) {
		vec2 m_uv = SCREEN_UV * vec2(aspect * 4.5, 4.5);
		float n1 = 0.5 + 0.25 * sin(m_uv.x + TIME * 0.16) * cos(m_uv.y - TIME * 0.10) + 0.25 * sin(m_uv.x * 1.9 - m_uv.y * 1.4 + TIME * 0.12);
		float mist_edge = smoothstep(0.12, 0.65, dist);
		float mist_a = mist_density * smoothstep(0.25, 0.85, n1) * (0.45 + 0.55 * mist_edge) * (1.0 - darkness * 0.55);
		out_col.rgb = mix(out_col.rgb, mist_color.rgb, clamp(mist_a / max(out_col.a + mist_a, 0.001), 0.0, 1.0));
		out_col.a = clamp(out_col.a + mist_a * 0.70, 0.0, 0.95);
	}

	COLOR = out_col;
}
