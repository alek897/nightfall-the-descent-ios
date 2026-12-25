extends Control

@onready var left_logo: Control = $LogosRow/LevelInfinite
@onready var right_logo: Control = $LogosRow/Lightspeed
@onready var launch_label: Label = $BottomCenter/LaunchLabel
@onready var unreal_box: Control = $UnrealCorner
@onready var copy_box: Control = $BottomCenter/Copyright
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var ls_emblem: TextureRect = $LogosRow/Lightspeed/Emblem

var _elapsed: float = 0.0

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	left_logo.modulate.a = 0.0
	right_logo.modulate.a = 0.0
	launch_label.modulate.a = 0.0
	unreal_box.modulate.a = 0.0
	copy_box.modulate.a = 0.0

	left_logo.position.y += 22.0
	right_logo.position.y += 22.0
	ls_emblem.pivot_offset = ls_emblem.size * 0.5
	ls_emblem.scale = Vector2(0.86, 0.86)

	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(left_logo, "modulate:a", 1.0, 0.55).set_delay(0.15)
	tw.parallel().tween_property(left_logo, "position:y", left_logo.position.y - 22.0, 0.55).set_delay(0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(right_logo, "modulate:a", 1.0, 0.55).set_delay(0.32)
	tw.parallel().tween_property(right_logo, "position:y", right_logo.position.y - 22.0, 0.55).set_delay(0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ls_emblem, "scale", Vector2(1.0, 1.0), 0.65).set_delay(0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(launch_label, "modulate:a", 1.0, 0.5).set_delay(0.55)
	tw.parallel().tween_property(unreal_box, "modulate:a", 0.9, 0.5).set_delay(0.55)
	tw.parallel().tween_property(copy_box, "modulate:a", 0.72, 0.5).set_delay(0.65)
	tw.tween_interval(1.6)
	tw.tween_property(fade_rect, "color:a", 1.0, 0.42).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_go_next)

func _process(delta: float) -> void:
	_elapsed += delta
	# Subtle dot animation like real unpacking
	var dots := int(floor(_elapsed * 3.0)) % 4
	launch_label.text = "PUBG MOBILE is launching. Unpacking game resources" + ".".repeat(dots)

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/splash_krafton.tscn")
