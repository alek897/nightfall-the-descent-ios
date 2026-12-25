extends Control

@onready var logo_rect: TextureRect = $LogoRect
@onready var fade_rect: ColorRect = $FadeOverlay

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	logo_rect.pivot_offset = logo_rect.size * 0.5
	logo_rect.scale = Vector2(0.96, 0.96)

	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(logo_rect, "scale", Vector2(1.03, 1.03), 1.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(fade_rect, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_go_next)

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/loading_keyart.tscn")
