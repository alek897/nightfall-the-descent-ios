extends Control

@onready var bg_rect: TextureRect = $Background
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var status_label: Label = $BottomBar/StatusLabel
@onready var progress_bar: ProgressBar = $BottomBar/ProgressTrack
@onready var version_label: Label = $VersionLabel
@onready var notif_btn: Button = $TopRightActions/NotifBtn
@onready var audio_btn: Button = $TopRightActions/AudioBtn
@onready var shimmer: ColorRect = $BottomBar/ProgressTrack/Shimmer

var _progress: float = 0.0
var _loading_done: bool = false
var _elapsed: float = 0.0
const TOTAL_DURATION: float = 4.6

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	version_label.text = "Версия %s" % GameState.version_text
	status_label.text = "Проверка обновлений..."
	progress_bar.value = 0.0

	notif_btn.pressed.connect(_on_notif_pressed)
	audio_btn.pressed.connect(_on_audio_pressed)
	_update_button_labels()

	# Fade in and gentle Ken Burns zoom
	bg_rect.pivot_offset = Vector2(960.0, 444.5)
	bg_rect.scale = Vector2(1.0, 1.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(bg_rect, "scale", Vector2(1.045, 1.045), TOTAL_DURATION + 0.6).set_trans(Tween.TRANS_SINE)

func _process(delta: float) -> void:
	if _loading_done:
		return
	_elapsed += delta
	_progress = clampf((_elapsed / TOTAL_DURATION) * 100.0, 0.0, 100.0)
	progress_bar.value = _progress

	if _progress < 35.0:
		status_label.text = "Проверка обновлений..."
	elif _progress < 68.0:
		status_label.text = "Подготовка ресурсов..."
	elif _progress < 98.0:
		status_label.text = "Проверка ресурсов..."
	else:
		status_label.text = "Загрузка завершена..."

	# Smooth shimmer sweep across progress bar
	var bar_w: float = progress_bar.size.x
	if bar_w > 1.0:
		var t: float = fmod(_elapsed * 0.9, 1.35)
		shimmer.position.x = (t - 0.25) * bar_w

	if _elapsed >= TOTAL_DURATION:
		_loading_done = true
		var tw := create_tween()
		tw.tween_property(fade_rect, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(_go_next)

func _on_notif_pressed() -> void:
	GameState.toggle_notifications()
	_update_button_labels()

func _on_audio_pressed() -> void:
	GameState.toggle_audio()
	_update_button_labels()

func _update_button_labels() -> void:
	notif_btn.text = "Уведомления вкл" if GameState.notifications_enabled else "Включить уведомления"
	audio_btn.text = "Аудио" if GameState.audio_enabled else "Без звука"

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/loading_erangel.tscn")
