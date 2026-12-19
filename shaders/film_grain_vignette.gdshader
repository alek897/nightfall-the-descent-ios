shader_type canvas_item;

uniform float grain_amount : hint_range(0.0, 0.15) = 0.04;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.62;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
    float g = (hash(UV * 1280.0 + fract(TIME * 37.0)) - 0.5) * grain_amount;
    vec2 c = UV - vec2(0.5);
    float v = smoothstep(0.32, 0.88, length(c * vec2(1.25, 1.1))) * vignette_strength;
    float alpha = clamp(v + abs(g) * 1.4, 0.0, 0.82);
    COLOR = vec4(vec3(0.01 + g, 0.012 + g, 0.016 + g), alpha);
}
