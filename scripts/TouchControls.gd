class_name TouchControls
extends Control

## Мультитач-контроллер с отслеживанием каждого пальца по index.
## Слева: плавающий джойстик с мёртвой зоной.
## Справа: свайп-камера, короткий тап = поставить блок, удержание = ломать блок.

signal place_requested()
signal break_state_changed(is_breaking: bool, progress: float)

const JOY_RADIUS: float = 72.0
const JOY_DEADZONE: float = 0.12
const TAP_MAX_MOVE: float = 18.0
const TAP_MAX_TIME: float = 0.26
const HOLD_START_TIME: float = 0.16

@export var look_sensitivity: float = 1.0
@export var look_smoothing: float = 16.0

var move_input: Vector2 = Vector2.ZERO
var look_delta_smoothed: Vector2 = Vector2.ZERO
var is_holding_break: bool = false

var _joy_finger: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_knob: Vector2 = Vector2.ZERO

var _right_finger: int = -1
var _right_start_pos: Vector2 = Vector2.ZERO
var _right_last_pos: Vector2 = Vector2.ZERO
var _right_press_time: float = 0.0
var _right_moved_dist: float = 0.0
var _right_is_camera: bool = false

var _look_accum: Vector2 = Vector2.ZERO
var _break_elapsed: float = 0.0
var _current_break_duration: float = 0.5
var _safe_insets: Rect2 = Rect2()

var _excluded_rects: Array[Callable] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_update_safe_area()


func register_excluded_rect_provider(cb: Callable) -> void:
	_excluded_rects.append(cb)


func set_current_break_duration(dur: float) -> void:
	_current_break_duration = maxf(0.15, dur)


func consume_look_delta() -> Vector2:
	var out: Vector2 = look_delta_smoothed
	look_delta_smoothed = Vector2.ZERO
	return out


func _is_point_excluded(pos: Vector2) -> bool:
	for cb in _excluded_rects:
		if cb.is_valid():
			var r: Rect2 = cb.call()
			if r.size.x > 4.0 and r.size.y > 4.0 and r.has_point(pos):
				return true
	return false


func _update_safe_area() -> void:
	var sa: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return
	var vp: Vector2 = get_viewport_rect().size
	var sx: float = vp.x / float(win.x)
	var sy: float = vp.y / float(win.y)
	_safe_insets = Rect2(
		float(sa.position.x) * sx,
		float(sa.position.y) * sy,
		float(maxi(0, win.x - (sa.position.x + sa.size.x))) * sx,
		float(maxi(0, win.y - (sa.position.y + sa.size.y))) * sy
	)


func _process(delta: float) -> void:
	# Плавное сглаживание поворота камеры
	var target: Vector2 = _look_accum * (0.0055 * look_sensitivity)
	_look_accum = Vector2.ZERO
	look_delta_smoothed = look_delta_smoothed.lerp(target, clampf(delta * look_smoothing, 0.0, 1.0))
	if look_delta_smoothed.length_squared() < 1e-10:
		look_delta_smoothed = Vector2.ZERO

	# Удержание для разрушения блока
	if _right_finger != -1 and not _right_is_camera:
		_right_press_time += delta
		if _right_press_time >= HOLD_START_TIME and _right_moved_dist < TAP_MAX_MOVE:
			if not is_holding_break:
				is_holding_break = true
				_break_elapsed = 0.0
			_break_elapsed += delta
			var prog: float = clampf(_break_elapsed / _current_break_duration, 0.0, 1.0)
			emit_signal("break_state_changed", true, prog)
			if prog >= 1.0:
				# Циклически сбрасываем для плавного следующего удара при удержании
				_break_elapsed = 0.0
	else:
		if is_holding_break:
			is_holding_break = false
			_break_elapsed = 0.0
			emit_signal("break_state_changed", false, 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event
		if te.pressed:
			_handle_touch_down(te.index, te.position)
		else:
			_handle_touch_up(te.index)
	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event
		_handle_touch_drag(de.index, de.position, de.relative)


func _handle_touch_down(index: int, pos: Vector2) -> void:
	if _is_point_excluded(pos):
		return
	var half_x: float = get_viewport_rect().size.x * 0.45
	if pos.x <= half_x and _joy_finger == -1:
		_joy_finger = index
		_joy_origin = pos
		_joy_knob = pos
		move_input = Vector2.ZERO
		queue_redraw()
	elif pos.x > half_x and _right_finger == -1:
		_right_finger = index
		_right_start_pos = pos
		_right_last_pos = pos
		_right_press_time = 0.0
		_right_moved_dist = 0.0
		_right_is_camera = false
		_break_elapsed = 0.0


func _handle_touch_drag(index: int, pos: Vector2, relative: Vector2) -> void:
	if index == _joy_finger:
		var offset: Vector2 = pos - _joy_origin
		var dist: float = offset.length()
		if dist > JOY_RADIUS:
			offset = offset * (JOY_RADIUS / dist)
		_joy_knob = _joy_origin + offset
		var norm: Vector2 = offset / JOY_RADIUS
		var mag: float = norm.length()
		if mag < JOY_DEADZONE:
			move_input = Vector2.ZERO
		else:
			var scaled: float = (mag - JOY_DEADZONE) / (1.0 - JOY_DEADZONE)
			# Плавная кривая разгона
			scaled = scaled * (0.45 + 0.55 * scaled)
			move_input = norm.normalized() * clampf(scaled, 0.0, 1.0)
		queue_redraw()
	elif index == _right_finger:
		var step: Vector2 = pos - _right_last_pos
		_right_last_pos = pos
		_right_moved_dist = maxf(_right_moved_dist, pos.distance_to(_right_start_pos))
		if _right_moved_dist >= TAP_MAX_MOVE:
			_right_is_camera = true
			if is_holding_break:
				is_holding_break = false
				_break_elapsed = 0.0
				emit_signal("break_state_changed", false, 0.0)
		if _right_is_camera:
			_look_accum += step if step.length_squared() > 0.0 else relative


func _handle_touch_up(index: int) -> void:
	if index == _joy_finger:
		_joy_finger = -1
		move_input = Vector2.ZERO
		queue_redraw()
	elif index == _right_finger:
		if not _right_is_camera and not is_holding_break and _right_press_time <= TAP_MAX_TIME and _right_moved_dist < TAP_MAX_MOVE:
			emit_signal("place_requested")
		_right_finger = -1
		_right_is_camera = false
		if is_holding_break:
			is_holding_break = false
			_break_elapsed = 0.0
			emit_signal("break_state_changed", false, 0.0)


func _draw() -> void:
	if _joy_finger != -1:
		draw_circle(_joy_origin, JOY_RADIUS, Color(1.0, 0.98, 0.94, 0.16))
		draw_arc(_joy_origin, JOY_RADIUS, 0.0, TAU, 36, Color(1.0, 0.98, 0.94, 0.42), 2.0, true)
		draw_circle(_joy_knob, 28.0, Color(1.0, 0.97, 0.92, 0.48))
		draw_arc(_joy_knob, 28.0, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.72), 2.0, true)
	else:
		var vp: Vector2 = get_viewport_rect().size
		if vp.x > 100.0 and vp.y > 100.0:
			var hint: Vector2 = Vector2(96.0, vp.y - 96.0)
			draw_circle(hint, 48.0, Color(1.0, 1.0, 1.0, 0.08))
			draw_arc(hint, 48.0, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.22), 1.5, true)
			draw_circle(hint, 18.0, Color(1.0, 1.0, 1.0, 0.18))
