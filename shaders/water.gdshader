shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Реалистичная отражающая вода с Fresnel, двухслойной рябью и мягкой пеной.
uniform vec4 shallow_color : source_color = vec4(0.14, 0.44, 0.48, 0.74);
uniform vec4 deep_color : source_color = vec4(0.05, 0.20, 0.34, 0.90);
uniform vec4 sky_reflect : source_color = vec4(0.58, 0.72, 0.84, 1.0);
uniform vec4 foam_color : source_color = vec4(0.88, 0.92, 0.93, 0.82);
uniform float wave_speed : hint_range(0.1, 3.0) = 0.95;
uniform float wave_height : hint_range(0.01, 0.25) = 0.055;

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(wp.x * 1.1 + TIME * wave_speed) * cos(wp.z * 0.9 + TIME * wave_speed * 0.82);
	float w2 = sin((wp.x + wp.z) * 2.1 - TIME * wave_speed * 1.4) * 0.42;
	VERTEX.y += (w1 + w2) * wave_height;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	float nx = cos(v_world_pos.x * 2.8 + t * 1.35) * 0.14 + sin((v_world_pos.x - v_world_pos.z) * 4.2 + t * 1.8) * 0.08;
	float nz = sin(v_world_pos.z * 2.4 - t * 1.15) * 0.14 + cos((v_world_pos.x + v_world_pos.z) * 3.9 - t * 1.6) * 0.08;
	NORMAL = normalize(vec3(nx, 1.0, nz));

	float ripple1 = sin(v_world_pos.x * 2.4 + t * 1.2) * cos(v_world_pos.z * 2.0 - t * 1.0);
	float ripple2 = sin((v_world_pos.x - v_world_pos.z) * 3.8 + t * 1.6);
	float foam = smoothstep(0.76, 0.98, (ripple1 * 0.6 + ripple2 * 0.4) * 0.5 + 0.5);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 3.4);
	vec3 water_col = mix(deep_color.rgb, shallow_color.rgb, clamp(0.35 + ripple1 * 0.16, 0.0, 1.0));
	water_col = mix(water_col, sky_reflect.rgb, fresnel * 0.55);
	ALBEDO = mix(water_col, foam_color.rgb, foam * 0.30);
	ALPHA = clamp(mix(shallow_color.a, deep_color.a, fresnel * 0.4) + foam * 0.10, 0.62, 0.96);
	ROUGHNESS = 0.05 + foam * 0.16;
	METALLIC = 0.18;
	SPECULAR = 0.92;
}
