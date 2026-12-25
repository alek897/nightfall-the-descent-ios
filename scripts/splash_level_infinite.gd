extends Control

@onready var logo_rect: TextureRect = $LogoRect
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var hint_label: Label = $HintLabel

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	logo_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	hint_label.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(hint_label, "modulate:a", 0.85, 0.6).set_delay(0.35)
	tween.tween_interval(1.35)
	tween.tween_property(fade_rect, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_go_next)

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/splash_krafton.tscn")
