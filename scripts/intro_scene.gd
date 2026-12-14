extends Control

@onready var logo_rect: TextureRect = $LogoCenter/KingStarLogo
@onready var title_lbl: Label = $LogoCenter/StudioLabel
@onready var loading_box: Control = $LoadingPanel
@onready var progress_bar: ProgressBar = $LoadingPanel/VBox/ProgressBar

func _ready() -> void:
	loading_box.visible = false
	logo_rect.modulate.a = 0.0
	title_lbl.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(logo_rect, "modulate:a", 1.0, 0.9)
	tw.parallel().tween_property(title_lbl, "modulate:a", 1.0, 1.0)
	tw.tween_interval(1.2)
	tw.tween_property(logo_rect, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(title_lbl, "modulate:a", 0.0, 0.6)
	tw.tween_callback(_start_loading)

func _start_loading() -> void:
	loading_box.visible = true
	var tw := create_tween()
	tw.tween_property(progress_bar, "value", 100.0, 1.8).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/MainMenu.tscn"))
