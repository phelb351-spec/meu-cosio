shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D foliage_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_cutoff : hint_range(0.1, 0.9) = 0.45;
uniform float wind_strength = 0.10;
uniform float wind_speed = 1.75;
uniform vec3 player_world_pos = vec3(0.0, -50.0, 0.0);
uniform float player_bend_radius = 1.05;
uniform float player_bend_strength = 0.42;
uniform bool is_canopy = false;
uniform vec3 backlight_tint : source_color = vec3(0.24, 0.30, 0.12);

varying vec4 v_inst_color;

void vertex() {
	v_inst_color = COLOR;

	// UV.y = 0 no topo da folha/grama, 1 na base -> flexibilidade máxima no topo
	float sway_mask = is_canopy ? 0.55 : clamp(1.0 - UV.y, 0.0, 1.0);
	sway_mask *= sway_mask;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = TIME * wind_speed + world_pos.x * 0.45 + world_pos.z * 0.38;
	float gust = sin(phase) * 0.65 + cos(phase * 1.73 + 1.1) * 0.35;

	VERTEX.x += gust * wind_strength * sway_mask;
	VERTEX.z += cos(phase * 0.85) * wind_strength * 0.6 * sway_mask;

	// Afastamento interativo da grama quando o sobrevivente passa por cima
	if (!is_canopy && player_bend_strength > 0.001) {
		vec2 diff = world_pos.xz - player_world_pos.xz;
		float dist = length(diff);
		if (dist < player_bend_radius && dist > 0.001) {
			float push = (1.0 - dist / player_bend_radius);
			push = push * push * player_bend_strength * sway_mask;
			vec2 dir = diff / dist;
			// Converte direção mundial aproximada para espaço local da instância
			vec3 world_push = vec3(dir.x * push, -push * 0.35, dir.y * push);
			vec3 local_push = (inverse(MODEL_MATRIX) * vec4(world_push, 0.0)).xyz;
			VERTEX += local_push;
		}
	}

	// Normal suavemente voltada para cima para iluminação orgânica homogênea no estilo Project Zomboid
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), is_canopy ? 0.45 : 0.72));
}

void fragment() {
	vec4 tex = texture(foliage_tex, UV);
	if (tex.a < alpha_cutoff) {
		discard;
	}
	vec3 tint = v_inst_color.rgb;
	// Escurecimento suave na base da grama (ambient occlusion falso no pé dos tufos)
	float root_ao = is_canopy ? 1.0 : mix(1.06, 0.62, UV.y);
	ALBEDO = tex.rgb * tint * root_ao;
	ROUGHNESS = 0.88;
	SPECULAR = 0.18;
	BACKLIGHT = backlight_tint * tex.rgb;
}
