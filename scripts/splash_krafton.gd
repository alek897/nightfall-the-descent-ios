extends Control

@onready var title_label: Label = $CenterBox/KraftonLabel
@onready var glint_rect: ColorRect = $CenterBox/GlintClip/Glint
@onready var fade_rect: ColorRect = $FadeOverlay

var _elapsed: float = 0.0

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	title_label.pivot_offset = title_label.size * 0.5
	title_label.scale = Vector2(0.92, 0.92)
	title_label.modulate.a = 0.0
	glint_rect.position.x = -220.0

	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.25)
	tw.parallel().tween_property(title_label, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(title_label, "scale", Vector2(1.04, 1.04), 1.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(glint_rect, "position:x", 980.0, 0.95).set_delay(0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.15)
	tw.tween_property(fade_rect, "color:a", 1.0, 0.42).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_go_next)

func _process(delta: float) -> void:
	_elapsed += delta

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/loading_keyart.tscn")
