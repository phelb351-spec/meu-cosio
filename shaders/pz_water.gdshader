shader_type spatial;
render_mode cull_back, depth_draw_opaque, blend_mix;

uniform vec3 shallow_color : source_color = vec3(0.14, 0.30, 0.34);
uniform vec3 deep_color : source_color = vec3(0.06, 0.13, 0.17);
uniform float ripple_speed : hint_range(0.2, 4.0) = 1.6;
uniform float water_alpha : hint_range(0.5, 1.0) = 0.88;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float t = TIME * ripple_speed;

	float rip1 = sin(r * 18.0 - t * 3.2) * exp(-r * 1.4);
	float rip2 = sin(length(p - vec2(0.28, -0.22)) * 22.0 - t * 2.7 + 1.4) * 0.55;
	float rip3 = sin(length(p - vec2(-0.31, 0.19)) * 20.0 - t * 2.3 + 3.1) * 0.45;
	float wave = (rip1 + rip2 + rip3) * 0.5 + 0.5;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 col = mix(deep_color, shallow_color, clamp(wave * 0.72 + (1.0 - r) * 0.35, 0.0, 1.0));
	col += vec3(0.22, 0.30, 0.34) * (fresnel * 0.65 + pow(wave, 5.0) * 0.25);

	ALBEDO = col;
	ROUGHNESS = 0.14;
	METALLIC = 0.12;
	ALPHA = water_alpha;
}
