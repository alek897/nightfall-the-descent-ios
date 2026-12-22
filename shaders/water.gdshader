shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.24, 0.76, 0.79, 0.72);
uniform vec4 deep_color : source_color = vec4(0.10, 0.40, 0.62, 0.88);
uniform vec4 foam_color : source_color = vec4(0.96, 0.98, 0.96, 0.85);
uniform float wave_speed : hint_range(0.1, 3.0) = 1.1;
uniform float wave_height : hint_range(0.01, 0.25) = 0.065;

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(wp.x * 1.15 + TIME * wave_speed) * cos(wp.z * 0.95 + TIME * wave_speed * 0.8);
	float w2 = sin((wp.x + wp.z) * 1.9 - TIME * wave_speed * 1.35) * 0.45;
	VERTEX.y += (w1 + w2) * wave_height;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	float ripple1 = sin(v_world_pos.x * 2.6 + t * 1.3) * cos(v_world_pos.z * 2.2 - t * 1.1);
	float ripple2 = sin((v_world_pos.x - v_world_pos.z) * 3.8 + t * 1.7);
	float foam = smoothstep(0.68, 0.98, (ripple1 * 0.6 + ripple2 * 0.4) * 0.5 + 0.5);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.8);
	vec3 base = mix(deep_color.rgb, shallow_color.rgb, clamp(0.45 + ripple1 * 0.2 + fresnel * 0.35, 0.0, 1.0));
	ALBEDO = mix(base, foam_color.rgb, foam * 0.38 + fresnel * 0.16);
	ALPHA = clamp(mix(shallow_color.a, deep_color.a, fresnel * 0.45) + foam * 0.12, 0.55, 0.95);
	ROUGHNESS = 0.10 + foam * 0.18;
	METALLIC = 0.08;
	SPECULAR = 0.82;
}
