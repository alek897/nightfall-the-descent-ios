extends Control

@onready var flicker_light: OmniLight3D = $SubViewportContainer/SubViewport/MenuCorridor/FlickerLight
@onready var cam: Camera3D = $SubViewportContainer/SubViewport/MenuCorridor/Camera3D
@onready var settings_panel: PanelContainer = $SettingsPanel
@onready var sens_slider: HSlider = $SettingsPanel/VBox/SensSlider
@onready var audio_check: CheckButton = $SettingsPanel/VBox/AudioCheck

var _t := 0.0

func _ready() -> void:
	settings_panel.visible = false
	sens_slider.value = GameManager.cam_sensitivity
	audio_check.button_pressed = GameManager.audio_enabled

func _process(delta: float) -> void:
	_t += delta
	if flicker_light:
		var f := sin(_t * 9.0) * sin(_t * 2.7)
		flicker_light.light_energy = 0.25 if f > 0.72 else 1.45
	if cam:
		cam.position.x = sin(_t * 0.35) * 0.14
		cam.position.y = 1.48 + sin(_t * 0.55) * 0.04

func _on_start_prologue_pressed() -> void:
	GameManager.play_sfx("pickup.wav", -5.0)
	GameManager.reset_run(0)
	get_tree().change_scene_to_file("res://scenes/PrologueRoom.tscn")

func _on_start_forest_pressed() -> void:
	GameManager.play_sfx("pickup.wav", -5.0)
	GameManager.reset_run(1)
	get_tree().change_scene_to_file("res://scenes/ForestLevel.tscn")

func _on_settings_pressed() -> void:
	GameManager.play_sfx("mag_out.wav", -6.0)
	settings_panel.visible = not settings_panel.visible

func _on_sens_changed(val: float) -> void:
	GameManager.cam_sensitivity = val

func _on_audio_toggled(on: bool) -> void:
	GameManager.audio_enabled = on
