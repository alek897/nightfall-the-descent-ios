shader_type canvas_item;

uniform vec4 color_left : source_color = vec4(0.18, 0.90, 0.92, 0.95);
uniform vec4 color_mid : source_color = vec4(0.95, 0.34, 0.68, 0.95);
uniform vec4 color_right : source_color = vec4(1.00, 0.68, 0.36, 0.95);
uniform float border_width : hint_range(0.0, 0.15) = 0.045;
uniform float corner_radius : hint_range(0.0, 0.5) = 0.16;
uniform vec4 fill_left : source_color = vec4(0.16, 0.42, 0.48, 0.58);
uniform vec4 fill_right : source_color = vec4(0.45, 0.24, 0.30, 0.48);

float sd_round_rect(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 uv = UV;
	vec2 size_ratio = vec2(1.0, 0.22); // Adjusted for wide buttons
	vec2 p = (uv - 0.5) * size_ratio;
	vec2 b = size_ratio * 0.5;
	float r = min(b.x, b.y) * corner_radius * 2.0;

	float d = sd_round_rect(p, b, r);
	if (d > 0.0) {
		discard;
	}

	float bw = min(b.x, b.y) * border_width * 2.5;
	float border_mask = smoothstep(-bw - 0.004, -bw + 0.002, d);

	// 3-stop horizontal gradient
	vec3 grad_rgb = uv.x < 0.5
		? mix(color_left.rgb, color_mid.rgb, uv.x * 2.0)
		: mix(color_mid.rgb, color_right.rgb, (uv.x - 0.5) * 2.0);

	vec4 fill_col = mix(fill_left, fill_right, uv.x);
	vec3 final_rgb = mix(fill_col.rgb, grad_rgb, border_mask);
	float final_a = mix(fill_col.a, 0.98, border_mask);

	// Subtle inner top highlight
	float top_glow = (1.0 - smoothstep(0.0, 0.22, uv.y)) * 0.14;
	final_rgb += vec3(top_glow);

	COLOR = vec4(final_rgb, final_a);
}
