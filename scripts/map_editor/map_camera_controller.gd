extends Node
class_name MapCameraController

## Touch-first orbital/free 3D camera for iPhone Map Editor.
## 1 finger drag = orbit (or drag selected object when requested), 2 fingers = pan & pinch zoom.

var camera: Camera3D = null
var target: Vector3 = Vector3.ZERO
var yaw: float = -0.65
var pitch: float = 0.52
var distance: float = 18.0
var min_dist: float = 3.0
var max_dist: float = 120.0
var active: bool = true

var _touches: Dictionary = {}
var _prev_pinch: float = 0.0

func setup(p_cam: Camera3D) -> void:
	camera = p_cam
	_update_cam()

func focus_on(pos: Vector3) -> void:
	target = pos
	_update_cam()

func handle_input(event: InputEvent) -> void:
	if not active or camera == null:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
			_prev_pinch = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 1:
			yaw -= sd.relative.x * 0.008
			pitch = clampf(pitch + sd.relative.y * 0.007, 0.12, 1.42)
			_update_cam()
		elif _touches.size() >= 2:
			var keys := _touches.keys()
			var p0: Vector2 = _touches[keys[0]]
			var p1: Vector2 = _touches[keys[1]]
			var pinch := p0.distance_to(p1)
			if _prev_pinch > 0.0:
				distance = clampf(distance - (pinch - _prev_pinch) * 0.06, min_dist, max_dist)
			_prev_pinch = pinch
			var right := camera.global_transform.basis.x
			var fwd := -camera.global_transform.basis.z
			fwd.y = 0.0
			right.y = 0.0
			if fwd.length() > 0.01: fwd = fwd.normalized()
			if right.length() > 0.01: right = right.normalized()
			target += (-right * sd.relative.x + fwd * sd.relative.y) * (distance * 0.0018)
			_update_cam()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			distance = clampf(distance - 1.6, min_dist, max_dist)
			_update_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			distance = clampf(distance + 1.6, min_dist, max_dist)
			_update_cam()

func _update_cam() -> void:
	if camera == null:
		return
	var off := Vector3(
		cos(pitch) * sin(yaw) * distance,
		sin(pitch) * distance,
		cos(pitch) * cos(yaw) * distance
	)
	camera.global_position = target + off
	camera.look_at(target, Vector3.UP)
