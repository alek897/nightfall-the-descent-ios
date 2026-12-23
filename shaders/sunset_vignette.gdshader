shader_type canvas_item;

uniform float vignette_strength : hint_range(0.0, 1.0) = 0.42;
uniform float left_scrim : hint_range(0.0, 1.0) = 0.36;
uniform float global_dim : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_color : source_color = vec4(0.08, 0.06, 0.14, 1.0);

void fragment() {
	vec2 uv = UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered * vec2(1.15, 1.35));
	float vig = smoothstep(0.35, 0.98, dist) * vignette_strength;

	// Subtle left-side scrim so the logo and menu buttons pop cleanly over the skyline
	float scrim = (1.0 - smoothstep(0.0, 0.52, uv.x)) * left_scrim;

	// Subtle top/bottom cinematic fade
	float top_fade = (1.0 - smoothstep(0.0, 0.18, uv.y)) * 0.22;
	float bot_fade = smoothstep(0.84, 1.0, uv.y) * 0.28;

	float alpha = clamp(vig + scrim + top_fade + bot_fade + global_dim, 0.0, 0.85);
	COLOR = vec4(tint_color.rgb, alpha);
}
