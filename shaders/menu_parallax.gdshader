shader_type canvas_item;

// Объёмный псевдо-3D параллакс с глубиной, дыханием камеры и мягким солнечным мерцанием.
uniform vec2 parallax_offset = vec2(0.0, 0.0);
uniform float zoom_amount : hint_range(1.0, 1.25) = 1.08;
uniform float depth_strength : hint_range(0.0, 0.06) = 0.022;
uniform float shimmer_strength : hint_range(0.0, 0.25) = 0.08;
uniform vec2 sun_pos = vec2(0.18, 0.28);
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.28;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	// Нижний план (ближе к камере) и верхнее небо смещаются по-разному для объёмного эффекта
	float depth = smoothstep(0.15, 1.0, UV.y);
	float horizon_curve = 1.0 - abs(UV.x - 0.5) * 0.45;
	vec2 shift = parallax_offset * depth_strength * (0.35 + depth * 0.95) * horizon_curve;

	vec2 uv = centered / zoom_amount + vec2(0.5) + shift;
	uv = clamp(uv, vec2(0.002), vec2(0.998));

	vec4 col = texture(TEXTURE, uv);

	// Мягкое пульсирующее свечение солнечных лучей
	float d_sun = distance(UV, sun_pos);
	float sun_glow = exp(-d_sun * 3.1) * (0.75 + 0.25 * sin(TIME * 1.15));
	col.rgb += vec3(1.0, 0.88, 0.62) * sun_glow * shimmer_strength;

	// Кинематографическая виньетка по краям
	float vig = smoothstep(0.38, 0.98, length(centered * vec2(1.15, 1.0)));
	col.rgb *= (1.0 - vig * vignette_strength);

	COLOR = col;
}
