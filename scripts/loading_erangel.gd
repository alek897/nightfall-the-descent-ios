extends Control

@onready var bg_rect: TextureRect = $Background
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var percent_label: Label = $BottomBar/PercentLabel
@onready var time_label: Label = $BottomBar/TimeLabel
@onready var progress_bar: ProgressBar = $BottomBar/ProgressTrack
@onready var ring_control: Control = $HelmetRing
@onready var helmet_icon: TextureRect = $HelmetRing/HelmetIcon

var _elapsed: float = 0.0
var _progress: float = 0.0
var _done: bool = false
var _ring_angle: float = 0.0
const TOTAL_DURATION: float = 4.2

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	time_label.text = GameState.get_utc_timestamp()
	percent_label.text = "0%"
	progress_bar.value = 0.0

	bg_rect.pivot_offset = Vector2(960.0, 444.5)
	bg_rect.scale = Vector2(1.0, 1.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(bg_rect, "scale", Vector2(1.05, 1.05), TOTAL_DURATION + 0.5).set_trans(Tween.TRANS_SINE)

	ring_control.draw.connect(_on_draw_ring)

func _process(delta: float) -> void:
	_ring_angle += delta * 2.8
	ring_control.queue_redraw()

	# Subtle helmet pulse
	var pulse: float = 1.0 + sin(_ring_angle * 1.6) * 0.04
	helmet_icon.pivot_offset = helmet_icon.size * 0.5
	helmet_icon.scale = Vector2(pulse, pulse)

	if _done:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / TOTAL_DURATION, 0.0, 1.0)
	# Ease progress smoothly with brief realistic pauses like the video (19% -> 43% -> 71% -> 100%)
	var eased: float = t
	if t < 0.25:
		eased = t * 0.85
	elif t < 0.55:
		eased = 0.2125 + (t - 0.25) * 1.1
	elif t < 0.8:
		eased = 0.5425 + (t - 0.55) * 1.05
	else:
		eased = 0.805 + (t - 0.8) * 0.975
	_progress = clampf(eased * 100.0, 0.0, 100.0)
	if _elapsed >= TOTAL_DURATION:
		_progress = 100.0

	progress_bar.value = _progress
	percent_label.text = "%d%%" % int(round(_progress))

	if _elapsed >= TOTAL_DURATION:
		_done = true
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(fade_rect, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(_go_next)

func _on_draw_ring() -> void:
	var c := ring_control.size * 0.5
	var r: float = 54.0
	ring_control.draw_arc(c, r, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.22), 3.0, true)
	ring_control.draw_arc(c, r, _ring_angle, _ring_angle + 1.85, 32, Color(1.0, 1.0, 1.0, 0.95), 4.0, true)
	# Progress outer arc
	var prog_end: float = -PI * 0.5 + TAU * (_progress / 100.0)
	ring_control.draw_arc(c, r + 9.0, -PI * 0.5, prog_end, 48, Color(0.98, 0.82, 0.25, 0.85), 2.5, true)

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
