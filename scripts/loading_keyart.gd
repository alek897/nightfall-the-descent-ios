extends Control

@onready var bg_rect: TextureRect = $Background
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var status_label: Label = $BottomBar/StatusLabel
@onready var progress_bar: ProgressBar = $BottomBar/ProgressTrack
@onready var shimmer: ColorRect = $BottomBar/ProgressTrack/Shimmer
@onready var version_label: Label = $VersionLabel
@onready var notif_btn: Button = $TopRightActions/NotifBtn
@onready var audio_btn: Button = $TopRightActions/AudioBtn
@onready var center_loading: Control = $CenterLoading
@onready var center_ring: Control = $CenterLoading/SpinnerRing
@onready var brand_badge: Control = $BrandBadge

var _progress: float = 0.0
var _loading_done: bool = false
var _elapsed: float = 0.0
var _spin_angle: float = 0.0
const TOTAL_DURATION: float = 5.2

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	version_label.text = "Версия %s" % GameState.version_text
	status_label.text = "Проверка обновлений..."
	progress_bar.value = 0.0
	brand_badge.modulate.a = 0.0
	center_loading.modulate.a = 0.0

	notif_btn.pressed.connect(_on_notif_pressed)
	audio_btn.pressed.connect(_on_audio_pressed)
	center_ring.draw.connect(_on_draw_spinner)
	_update_button_labels()

	bg_rect.pivot_offset = Vector2(960.0, 444.5)
	bg_rect.scale = Vector2(1.0, 1.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(bg_rect, "scale", Vector2(1.05, 1.05), TOTAL_DURATION + 0.6).set_trans(Tween.TRANS_SINE)
	# Show centered "Loading / Идет загрузка" mid-loading like the video (00:05-00:08)
	tw.parallel().tween_property(center_loading, "modulate:a", 1.0, 0.35).set_delay(0.85)
	tw.parallel().tween_property(center_loading, "modulate:a", 0.0, 0.35).set_delay(3.1)
	# Reveal crisp PUBG MOBILE logo badge after resource check like frame 00:10
	tw.parallel().tween_property(brand_badge, "modulate:a", 1.0, 0.45).set_delay(3.4)

func _process(delta: float) -> void:
	_spin_angle += delta * 4.2
	center_ring.queue_redraw()

	if _loading_done:
		return
	_elapsed += delta
	_progress = clampf((_elapsed / TOTAL_DURATION) * 100.0, 0.0, 100.0)
	progress_bar.value = _progress

	if _progress < 34.0:
		status_label.text = "Проверка обновлений..."
	elif _progress < 66.0:
		status_label.text = "Подготовка ресурсов..."
	elif _progress < 96.0:
		status_label.text = "Проверка ресурсов..."
	else:
		status_label.text = "Загрузка завершена..."

	var bar_w: float = progress_bar.size.x
	if bar_w > 1.0:
		var t: float = fmod(_elapsed * 0.95, 1.4)
		shimmer.position.x = (t - 0.25) * bar_w

	if _elapsed >= TOTAL_DURATION:
		_loading_done = true
		var tw := create_tween()
		tw.tween_interval(0.35)
		tw.tween_property(fade_rect, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(_go_next)

func _on_draw_spinner() -> void:
	var c := center_ring.size * 0.5
	var r: float = 28.0
	center_ring.draw_arc(c, r, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.22), 3.0, true)
	center_ring.draw_arc(c, r, _spin_angle, _spin_angle + 1.65, 24, Color(1.0, 0.86, 0.34, 0.98), 4.0, true)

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
