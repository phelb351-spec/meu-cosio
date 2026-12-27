shader_type canvas_item;

// Cone de visão + névoa atmosférica + escuridão real "Sem Luz / Apagão" estilo Project Zomboid!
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

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	vec2 delta = SCREEN_UV - player_uv;
	delta.x *= aspect;
	float dist = length(delta);

	vec2 dir = dist > 0.0001 ? delta / dist : facing_dir;
	vec2 fwd = normalize(vec2(facing_dir.x * aspect, facing_dir.y));

	// Percepção imediata ao redor do sobrevivente (audição/visão periférica próxima)
	float near_vis = 1.0 - smoothstep(hearing_radius * 0.55, hearing_radius * 1.35, dist);

	// Cone de visão frontal padrão
	float cos_ang = dot(dir, fwd);
	float angle = acos(clamp(cos_ang, -1.0, 1.0));
	float cone_vis = 1.0 - smoothstep(cone_half_angle * 0.68, cone_half_angle * 1.15, angle);
	float range_fade = 1.0 - smoothstep(view_distance * 0.58, view_distance * 1.12, dist);

	// Facho nítido e alongado da Lanterna cortando o breu total do Apagão!
	float flash_cone = 1.0 - smoothstep(0.22, 0.44, angle);
	float flash_range = 1.0 - smoothstep(0.45, 0.92, dist);
	float flash_vis = flash_cone * flash_range * flashlight_boost;

	float visibility = clamp(max(max(near_vis, cone_vis * range_fade), flash_vis), 0.0, 1.0);

	// Vinheta atmosférica sutil nas bordas
	vec2 vig_d = (SCREEN_UV - vec2(0.5)) * vec2(aspect * 0.6, 1.0);
	float vignette = smoothstep(0.52, 1.08, length(vig_d)) * 0.28;

	float darkness = clamp((1.0 - visibility) * vision_strength + vignette * min(vision_strength, 0.65), 0.0, 0.94);

	// Névoa/neblina flutuante suave (clima Neblina/Tempestade do Project Zomboid!)
	vec4 out_col = vec4(fog_color.rgb, darkness);
	if (mist_density > 0.005) {
		vec2 m_uv = SCREEN_UV * vec2(aspect * 2.4, 2.4) + vec2(TIME * 0.025, TIME * 0.012);
		float n1 = vnoise(m_uv);
		float n2 = vnoise(m_uv * 2.3 - vec2(TIME * 0.018, -TIME * 0.015));
		float mist_wisp = smoothstep(0.28, 0.82, n1 * 0.6 + n2 * 0.4);
		float mist_edge = smoothstep(0.12, 0.65, dist);
		float mist_a = mist_density * mist_wisp * (0.45 + 0.55 * mist_edge) * (1.0 - darkness * 0.55);
		out_col.rgb = mix(out_col.rgb, mist_color.rgb, clamp(mist_a / max(out_col.a + mist_a, 0.001), 0.0, 1.0));
		out_col.a = clamp(out_col.a + mist_a * 0.72, 0.0, 0.95);
	}

	COLOR = out_col;
}
