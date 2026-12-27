extends CanvasLayer
## Красная виньетка и расслоение цвета при получении урона (как в референсе).

var power: float = 0.0
var _rect: ColorRect = null
var _mat: ShaderMaterial = null

func _ready() -> void:
	layer = 0
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float power = 0.0;
void fragment() {
	vec2 d = SCREEN_UV - vec2(0.5);
	float edge = smoothstep(0.2, 0.72, length(d));
	vec2 off = d * 0.022 * power * edge;
	vec3 col;
	col.r = texture(screen_tex, SCREEN_UV + off).r;
	col.g = texture(screen_tex, SCREEN_UV).g;
	col.b = texture(screen_tex, SCREEN_UV - off).b;
	col = mix(col, vec3(0.42, 0.0, 0.02), edge * power * 0.7);
	COLOR = vec4(col, 1.0);
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	add_child(_rect)

func hurt(amount: float) -> void:
	power = clampf(power + amount, 0.0, 1.0)

func _process(delta: float) -> void:
	if _rect == null:
		return
	power = maxf(0.0, power - delta * 1.1)
	_rect.visible = power > 0.01
	if _rect.visible:
		_mat.set_shader_parameter("power", power)
