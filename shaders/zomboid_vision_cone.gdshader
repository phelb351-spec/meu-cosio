shader_type canvas_item;

// Cone de visão + névoa de guerra suave estilo Project Zomboid (Fotos 1, 4 e 5)
uniform vec2 player_uv = vec2(0.5, 0.5);
uniform vec2 facing_dir = vec2(0.707, 0.707);
uniform float aspect = 1.7777;
uniform float vision_strength : hint_range(0.0, 0.85) = 0.34;
uniform float cone_half_angle : hint_range(0.4, 2.2) = 1.12;
uniform float hearing_radius : hint_range(0.05, 0.35) = 0.14;
uniform float view_distance : hint_range(0.25, 1.4) = 0.72;
uniform vec4 fog_color : source_color = vec4(0.03, 0.04, 0.05, 1.0);

void fragment() {
	vec2 delta = SCREEN_UV - player_uv;
	delta.x *= aspect;
	float dist = length(delta);

	vec2 dir = dist > 0.0001 ? delta / dist : facing_dir;
	vec2 fwd = normalize(vec2(facing_dir.x * aspect, facing_dir.y));

	// Percepção imediata ao redor do sobrevivente (audição/visão periférica próxima)
	float near_vis = 1.0 - smoothstep(hearing_radius * 0.65, hearing_radius * 1.45, dist);

	// Cone de visão frontal suave
	float cos_ang = dot(dir, fwd);
	float angle = acos(clamp(cos_ang, -1.0, 1.0));
	float cone_vis = 1.0 - smoothstep(cone_half_angle * 0.72, cone_half_angle * 1.18, angle);
	float range_fade = 1.0 - smoothstep(view_distance * 0.62, view_distance * 1.15, dist);

	float visibility = clamp(max(near_vis, cone_vis * range_fade), 0.0, 1.0);

	// Vinheta bem sutil nas bordas extremas da tela
	vec2 vig_d = (SCREEN_UV - vec2(0.5)) * vec2(aspect * 0.6, 1.0);
	float vignette = smoothstep(0.55, 1.08, length(vig_d)) * 0.24;

	float darkness = clamp((1.0 - visibility) * vision_strength + vignette * vision_strength, 0.0, 0.86);
	COLOR = vec4(fog_color.rgb, darkness);
}
