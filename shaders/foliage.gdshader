shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_nearest_mipmap;
uniform float sway_strength : hint_range(0.0, 0.2) = 0.048;
uniform float sway_speed : hint_range(0.2, 4.0) = 1.45;
uniform vec4 sunlit_tint : source_color = vec4(1.04, 1.00, 0.88, 1.0);

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = wp.x * 0.72 + wp.z * 0.62 + wp.y * 0.38;
	float gust = sin(TIME * sway_speed + phase) * 0.7 + cos(TIME * sway_speed * 0.62 + phase * 1.4) * 0.3;
	VERTEX.x += gust * sway_strength;
	VERTEX.z += gust * sway_strength * 0.55;
	VERTEX.y += abs(gust) * sway_strength * 0.18;
}

void fragment() {
	vec4 tex = texture(albedo_atlas, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = tex.rgb * COLOR.rgb * sunlit_tint.rgb;
	ROUGHNESS = 0.72;
	SPECULAR = 0.28;
	BACKLIGHT = tex.rgb * vec3(0.22, 0.26, 0.12);
}
