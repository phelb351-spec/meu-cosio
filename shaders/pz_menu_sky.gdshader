shader_type canvas_item;

uniform float lightning_flash : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.04 + vec2(9.2, 5.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * 0.045;
	float fl = lightning_flash;

	// Gradiente de céu tempestuoso suave (zero faixas duras!)
	vec3 sky_top = vec3(0.028, 0.044, 0.062) + vec3(0.18, 0.24, 0.34) * fl;
	vec3 sky_mid = vec3(0.072, 0.104, 0.118) + vec3(0.16, 0.20, 0.26) * fl;
	vec3 sky_hor = vec3(0.145, 0.148, 0.125) + vec3(0.10, 0.12, 0.14) * fl;

	vec3 col = mix(sky_top, sky_mid, smoothstep(0.0, 0.38, uv.y));
	col = mix(col, sky_hor, smoothstep(0.32, 0.62, uv.y));

	// Nuvens FBM suaves rolando no céu noturno
	float c1 = fbm(vec2(uv.x * 3.8 + t, uv.y * 2.6));
	float c2 = fbm(vec2(uv.x * 7.2 - t * 1.4, uv.y * 4.2 + 2.1));
	float cloud = smoothstep(0.36, 0.78, c1 * 0.68 + c2 * 0.32) * (1.0 - smoothstep(0.45, 0.72, uv.y));
	vec3 cloud_col = vec3(0.16, 0.21, 0.24) + vec3(0.28, 0.34, 0.42) * fl;
	col = mix(col, cloud_col, cloud * 0.58);

	// Lua suave e halo volumétrico no quadrante superior direito
	vec2 asp = vec2(1.777, 1.0);
	vec2 moon_uv = vec2(0.83, 0.14);
	float md = length((uv - moon_uv) * asp);
	float moon_halo = exp(-md * 4.8) * (0.42 + fl * 0.25);
	float moon_disc = smoothstep(0.052, 0.036, md) * (1.0 - cloud * 0.45);
	col += vec3(0.62, 0.74, 0.82) * moon_halo + vec3(0.92, 0.94, 0.88) * moon_disc * 0.75;

	// Brilho sutil avermelhado distante no horizonte de Louisville
	float city_glow = exp(-length((uv - vec2(0.62, 0.47)) * vec2(1.4, 3.2)) * 2.8);
	col += vec3(0.34, 0.10, 0.05) * city_glow * 0.55;

	// Vinheta lateral esquerda suave para leitura perfeita do menu
	float left_fade = smoothstep(0.56, 0.06, uv.x);
	col = mix(col, vec3(0.018, 0.023, 0.022), left_fade * 0.82);

	COLOR = vec4(col, 1.0);
}
