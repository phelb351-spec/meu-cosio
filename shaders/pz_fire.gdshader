shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, blend_mix;

uniform float flame_speed : hint_range(0.5, 6.0) = 2.6;
uniform float flame_intensity : hint_range(0.5, 3.0) = 1.65;
uniform float phase_offset : hint_range(0.0, 20.0) = 0.0;
uniform float sway_amount : hint_range(0.0, 0.4) = 0.11;
uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.72);
uniform vec3 mid_color : source_color = vec3(1.0, 0.48, 0.06);
uniform vec3 tip_color : source_color = vec3(0.72, 0.09, 0.02);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p = p * 2.07 + vec2(13.1, 7.7);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * flame_speed + phase_offset;
	float sway_x = sin(t * 2.3 + h * 4.5) * sway_amount * h * h;
	float sway_z = cos(t * 1.9 + h * 3.8 + phase_offset) * sway_amount * h * h;
	float breathe = 1.0 + sin(t * 3.7 + h * 2.2) * 0.08 * h;
	VERTEX.x = VERTEX.x * breathe + sway_x;
	VERTEX.z = VERTEX.z * breathe + sway_z;
	VERTEX.y *= 1.0 + sin(t * 4.1) * 0.06 * h;
}

void fragment() {
	// UV.y = 1 na base, 0 no topo (padrão QuadMesh Godot)
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float x_centered = (UV.x - 0.5) * 2.0;
	float t = TIME * flame_speed + phase_offset;

	// Distorção orgânica ascendente das línguas de fogo
	vec2 n_uv1 = vec2(UV.x * 3.4, h * 3.0 - t * 1.35);
	vec2 n_uv2 = vec2(UV.x * 6.2 + 4.1, h * 5.2 - t * 2.15);
	float n1 = fbm(n_uv1);
	float n2 = vnoise(n_uv2);
	float n = n1 * 0.70 + n2 * 0.30;

	// Silhueta afunilada em gota/chama com línguas quebradas no topo
	float width_at_h = mix(0.88, 0.14, pow(h, 0.82));
	float horiz_dist = abs(x_centered + (n - 0.5) * 0.58 * h) / max(width_at_h, 0.05);
	float base_round = smoothstep(0.0, 0.14, h);
	float shape = (1.0 - horiz_dist * horiz_dist) * (1.0 - pow(h, 1.35)) * base_round;
	float heat = clamp(shape * 1.35 + (n - 0.42) * 0.85 * (1.0 - h * 0.35), 0.0, 1.0);

	float alpha = smoothstep(0.16, 0.46, heat) * smoothstep(1.0, 0.82, h);
	if (alpha < 0.03) {
		discard;
	}

	// Gradiente térmico real (preto/carmesim -> laranja vivo -> núcleo incandescente branco-amarelo)
	vec3 col = mix(tip_color, mid_color, smoothstep(0.20, 0.58, heat));
	col = mix(col, core_color, smoothstep(0.62, 0.90, heat) * (1.0 - h * 0.55));
	ALBEDO = col * flame_intensity;
	ALPHA = clamp(alpha * 0.94, 0.0, 1.0);
}
