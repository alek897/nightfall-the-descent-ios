extends Control

@onready var bg_rect: TextureRect = $Background
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var percent_label: Label = $BottomBar/PercentLabel
@onready var time_label: Label = $BottomBar/TimeLabel
@onready var progress_bar: ProgressBar = $BottomBar/ProgressTrack
@onready var shimmer: ColorRect = $BottomBar/ProgressTrack/Shimmer
@onready var ring_control: Control = $HelmetRing
@onready var helmet_icon: TextureRect = $HelmetRing/HelmetIcon

var _elapsed: float = 0.0
var _progress: float = 0.0
var _done: bool = false
var _ring_angle: float = 0.0
const TOTAL_DURATION: float = 4.4

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	time_label.text = GameState.get_utc_timestamp()
	percent_label.text = "0%"
	progress_bar.value = 0.0

	bg_rect.pivot_offset = Vector2(960.0, 444.5)
	bg_rect.scale = Vector2(1.0, 1.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.42).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(bg_rect, "scale", Vector2(1.055, 1.055), TOTAL_DURATION + 0.5).set_trans(Tween.TRANS_SINE)

	ring_control.draw.connect(_on_draw_ring)

func _process(delta: float) -> void:
	_ring_angle += delta * 2.9
	ring_control.queue_redraw()

	var pulse: float = 1.0 + sin(_ring_angle * 1.5) * 0.045
	helmet_icon.pivot_offset = helmet_icon.size * 0.5
	helmet_icon.scale = Vector2(pulse, pulse)

	if _done:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / TOTAL_DURATION, 0.0, 1.0)
	# Realistic step cadence matching the video: 19% -> 43% -> 71% -> 100%
	var eased: float = t
	if t < 0.25:
		eased = t * 0.80
	elif t < 0.55:
		eased = 0.20 + (t - 0.25) * 1.08
	elif t < 0.80:
		eased = 0.524 + (t - 0.55) * 1.08
	else:
		eased = 0.794 + (t - 0.80) * 1.03
	_progress = clampf(eased * 100.0, 0.0, 100.0)
	if _elapsed >= TOTAL_DURATION:
		_progress = 100.0

	progress_bar.value = _progress
	percent_label.text = "%d%%" % int(round(_progress))

	var bar_w: float = progress_bar.size.x
	if bar_w > 1.0:
		var st := fmod(_elapsed * 1.0, 1.35)
		shimmer.position.x = (st - 0.25) * bar_w

	if _elapsed >= TOTAL_DURATION:
		_done = true
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(fade_rect, "color:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(_go_next)

func _on_draw_ring() -> void:
	var c := ring_control.size * 0.5
	var r: float = 54.0
	ring_control.draw_arc(c, r, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.2), 3.0, true)
	ring_control.draw_arc(c, r, _ring_angle, _ring_angle + 1.85, 32, Color(1.0, 1.0, 1.0, 0.96), 4.0, true)
	var prog_end: float = -PI * 0.5 + TAU * (_progress / 100.0)
	ring_control.draw_arc(c, r + 9.0, -PI * 0.5, prog_end, 48, Color(0.98, 0.82, 0.25, 0.88), 2.5, true)

func _go_next() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
