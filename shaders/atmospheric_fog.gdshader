shader_type canvas_item;

uniform float speed : hint_range(0.01, 0.3) = 0.055;
uniform float intensity : hint_range(0.0, 0.6) = 0.22;
uniform vec4 fog_color : source_color = vec4(0.28, 0.42, 0.44, 1.0);

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(41.7, 289.3))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

void fragment() {
    vec2 uv1 = UV * vec2(3.2, 2.0) + vec2(TIME * speed, -TIME * speed * 0.15);
    vec2 uv2 = UV * vec2(5.4, 3.1) - vec2(TIME * speed * 0.65, TIME * speed * 0.08);
    float n = noise(uv1) * 0.6 + noise(uv2) * 0.4;
    float vertical = smoothstep(0.1, 0.9, UV.y) * smoothstep(1.0, 0.45, UV.y);
    float alpha = n * intensity * (0.45 + 0.55 * vertical);
    COLOR = vec4(fog_color.rgb, alpha);
}
