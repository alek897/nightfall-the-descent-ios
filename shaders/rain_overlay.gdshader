shader_type canvas_item;

uniform float speed : hint_range(0.5, 4.0) = 1.9;
uniform float density : hint_range(0.0, 1.0) = 0.65;
uniform float slant : hint_range(-0.4, 0.4) = 0.16;
uniform vec4 rain_color : source_color = vec4(0.76, 0.88, 0.92, 0.34);

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float rain_layer(vec2 uv, float scale_x, float scale_y, float spd, float seed) {
    vec2 g = vec2(uv.x * scale_x + uv.y * slant * scale_x, uv.y * scale_y - TIME * spd);
    vec2 cell = floor(g);
    vec2 f = fract(g);
    float h = hash(cell + seed);
    float streak = smoothstep(0.06, 0.0, abs(f.x - 0.5)) * smoothstep(0.0, 0.85, f.y) * smoothstep(1.0, 0.65, f.y);
    float active = step(1.0 - density * 0.42, h);
    return streak * active * (0.4 + 0.6 * hash(cell + 13.7));
}

void fragment() {
    float r1 = rain_layer(UV, 72.0, 6.5, speed * 2.2, 1.1);
    float r2 = rain_layer(UV, 118.0, 10.5, speed * 1.65, 4.3) * 0.65;
    float alpha = clamp((r1 + r2) * rain_color.a, 0.0, 1.0);
    COLOR = vec4(rain_color.rgb, alpha);
}
