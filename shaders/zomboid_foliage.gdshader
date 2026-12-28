shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cutoff : hint_range(0.1, 0.9) = 0.45;
uniform float wind_strength = 0.032;
uniform float wind_speed = 1.05;
uniform vec3 player_world_pos = vec3(0.0, -50.0, 0.0);
uniform float player_bend_radius = 1.05;
uniform float player_bend_strength = 0.36;
uniform bool is_canopy = false;
uniform vec3 backlight_tint : source_color = vec3(0.24, 0.30, 0.12);

varying vec4 v_inst_color;

void vertex() {
	v_inst_color = COLOR;

	float sway_mask = is_canopy ? 0.45 : clamp(1.0 - UV.y, 0.0, 1.0);
	sway_mask *= sway_mask;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = TIME * wind_speed + world_pos.x * 0.42 + world_pos.z * 0.36;
	float gust = sin(phase);

	VERTEX.x += gust * wind_strength * sway_mask;
	VERTEX.z += cos(phase * 0.85) * wind_strength * 0.55 * sway_mask;

	// Afastamento leve sem inverse(MODEL_MATRIX) (muito mais rápido em GPU mobile!)
	if (!is_canopy && player_bend_strength > 0.001) {
		vec2 diff = world_pos.xz - player_world_pos.xz;
		float dist_sq = dot(diff, diff);
		float r_sq = player_bend_radius * player_bend_radius;
		if (dist_sq < r_sq && dist_sq > 0.0004) {
			float push = (1.0 - sqrt(dist_sq) / player_bend_radius);
			push = push * push * player_bend_strength * sway_mask;
			VERTEX.y -= push * 0.45;
		}
	}

	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 tex = texture(foliage_tex, UV);
	if (tex.a < alpha_cutoff) {
		discard;
	}
	float root_ao = is_canopy ? 1.0 : mix(1.05, 0.65, UV.y);
	ALBEDO = tex.rgb * v_inst_color.rgb * root_ao;
	ROUGHNESS = 0.90;
	SPECULAR = 0.12;
	BACKLIGHT = backlight_tint * tex.rgb;
}
