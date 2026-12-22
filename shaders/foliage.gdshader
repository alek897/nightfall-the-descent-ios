shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float sway_strength : hint_range(0.0, 0.2) = 0.055;
uniform float sway_speed : hint_range(0.2, 4.0) = 1.6;
uniform vec4 sunlit_tint : source_color = vec4(1.08, 1.04, 0.86, 1.0);

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = wp.x * 0.75 + wp.z * 0.65 + wp.y * 0.4;
	float gust = sin(TIME * sway_speed + phase) * 0.7 + cos(TIME * sway_speed * 0.63 + phase * 1.4) * 0.3;
	VERTEX.x += gust * sway_strength;
	VERTEX.z += gust * sway_strength * 0.6;
	VERTEX.y += abs(gust) * sway_strength * 0.22;
}

void fragment() {
	vec4 tex = texture(albedo_atlas, UV);
	ALBEDO = tex.rgb * COLOR.rgb * sunlit_tint.rgb;
	ROUGHNESS = 0.78;
	SPECULAR = 0.22;
}
