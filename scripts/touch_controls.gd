class_name TouchControls
extends CanvasLayer

const CAMERA_CFG_PATH: String = "user://camera.cfg"
const MAIN_MENU_SCENE: String = "res://scenes/MainMenu.tscn"

@export_group("Joystick")
@export var stick_zone_ratio_x: float = 0.45
@export var stick_radius_ratio_h: float = 0.14
@export var stick_deadzone: float = 0.12

@export_group("Camera Swipe")
@export var swipe_yaw_deg_per_h: float = 170.0
@export var swipe_pitch_deg_per_h: float = 110.0

@export_group("Button Appearance")
@export var btn_alpha_idle: float = 0.35
@export var btn_alpha_pressed: float = 0.70
@export var haptic_ms: int = 15

@export_group("Context Visibility")
@export var show_jump: bool = false
@export var show_crouch: bool = false
@export var show_attack: bool = false
@export var show_action: bool = false

var player: Player = null
var camera_rig: CameraRig = null

var _draw_layer: Control
var _safe_rect: Rect2 = Rect2()
var _vp_size: Vector2 = Vector2(1560.0, 720.0)

# Мультитач-привязки (каждый event.index принадлежит одному элементу)
var _stick_touch_id: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_pos: Vector2 = Vector2.ZERO
var _stick_vec: Vector2 = Vector2.ZERO

var _look_touch_id: int = -1
var _look_last_pos: Vector2 = Vector2.ZERO

var _active_btn_touches: Dictionary = {} # touch_index -> button_id
var _buttons: Array[Dictionary] = []

# DEV-панель отладки
var _dev_open: bool = false
var _dev_toggle_btn: Button
var _dev_panel: PanelContainer
var _dev_status_lbl: Label
var _dev_sliders: Dictionary = {}
var _dev_toggles: Dictionary = {}

func setup(p: Player, rig: CameraRig) -> void:
	player = p
	camera_rig = rig
	_load_camera_cfg()
	_sync_dev_panel_from_values()

func _ready() -> void:
	layer = 10
	_draw_layer = Control.new()
	_draw_layer.name = "ControlsDrawLayer"
	_draw_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_draw_controls)
	add_child(_draw_layer)

	_recompute_layout()
	_build_dev_ui()
	get_viewport().size_changed.connect(_on_viewport_resized)

func _on_viewport_resized() -> void:
	_recompute_layout()
	_reposition_dev_button()
	_draw_layer.queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_all_touches()

func _reset_all_touches() -> void:
	_stick_touch_id = -1
	_stick_vec = Vector2.ZERO
	_look_touch_id = -1
	_active_btn_touches.clear()
	if player != null:
		player.set_stick_input(Vector2.ZERO)
	_draw_layer.queue_redraw()

func _compute_safe_rect_in_viewport() -> Rect2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_px: Rect2i = DisplayServer.get_display_safe_area()
	if win_size.x <= 0 or win_size.y <= 0 or safe_px.size.x <= 0 or safe_px.size.y <= 0:
		return Rect2(Vector2.ZERO, vp)
	var sx: float = vp.x / float(win_size.x)
	var sy: float = vp.y / float(win_size.y)
	var r: Rect2 = Rect2(
		Vector2(float(safe_px.position.x) * sx, float(safe_px.position.y) * sy),
		Vector2(float(safe_px.size.x) * sx, float(safe_px.size.y) * sy)
	)
	return r.intersection(Rect2(Vector2.ZERO, vp))

func _recompute_layout() -> void:
	_vp_size = get_viewport().get_visible_rect().size
	_safe_rect = _compute_safe_rect_in_viewport()
	var h: float = _safe_rect.size.y
	var r_edge: float = _safe_rect.end.x
	var b_edge: float = _safe_rect.end.y
	var t_edge: float = _safe_rect.position.y

	_buttons.clear()
	# Бег: 0.20H / 0.20H, диаметр 0.19H
	_buttons.append({
		"id": "sprint",
		"label": "БЕГ",
		"center": Vector2(r_edge - 0.20 * h, b_edge - 0.20 * h),
		"radius": 0.095 * h,
		"visible": true
	})
	# Прыжок (пока скрыт): 0.20H / 0.45H, диаметр 0.15H
	_buttons.append({
		"id": "jump",
		"label": "ПРЫЖОК",
		"center": Vector2(r_edge - 0.20 * h, b_edge - 0.45 * h),
		"radius": 0.075 * h,
		"visible": show_jump
	})
	# Присед (пока скрыт): 0.07H / 0.40H, диаметр 0.12H
	_buttons.append({
		"id": "crouch",
		"label": "ПРИСЕД",
		"center": Vector2(r_edge - 0.07 * h, b_edge - 0.40 * h),
		"radius": 0.060 * h,
		"visible": show_crouch
	})
	# Удар (пока скрыт): 0.43H / 0.20H, диаметр 0.14H
	_buttons.append({
		"id": "attack",
		"label": "УДАР",
		"center": Vector2(r_edge - 0.43 * h, b_edge - 0.20 * h),
		"radius": 0.070 * h,
		"visible": show_attack
	})
	# Действие (пока скрыто): 0.40H / 0.42H, диаметр 0.13H
	_buttons.append({
		"id": "action",
		"label": "ДЕЙСТВИЕ",
		"center": Vector2(r_edge - 0.40 * h, b_edge - 0.42 * h),
		"radius": 0.065 * h,
		"visible": show_action
	})
	# Камера: 0.10H справа, 0.10H сверху, диаметр 0.12H
	_buttons.append({
		"id": "camera",
		"label": "CAM",
		"center": Vector2(r_edge - 0.10 * h, t_edge + 0.10 * h),
		"radius": 0.060 * h,
		"visible": true
	})

func _input(event: InputEvent) -> void:
	if _dev_open:
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed and not st.canceled:
			_handle_touch_down(st.index, st.position)
		else:
			_handle_touch_up(st.index)
		_draw_layer.queue_redraw()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_touch_drag(sd.index, sd.position)
		_draw_layer.queue_redraw()

func _handle_touch_down(idx: int, pos: Vector2) -> void:
	# 1. Проверяем попадание в видимую кнопку
	var hit_btn: String = _hit_test_button(pos)
	if hit_btn != "":
		_active_btn_touches[idx] = hit_btn
		Input.vibrate_handheld(haptic_ms)
		_trigger_button(hit_btn)
		return

	# 2. Левые 45% экрана -> плавающий стик
	if pos.x <= _vp_size.x * stick_zone_ratio_x and _stick_touch_id == -1:
		_stick_touch_id = idx
		_stick_origin = pos
		_stick_pos = pos
		_stick_vec = Vector2.ZERO
		if player != null:
			player.set_stick_input(Vector2.ZERO)
		return

	# 3. Остальная область -> свайп камеры
	if _look_touch_id == -1:
		_look_touch_id = idx
		_look_last_pos = pos

func _handle_touch_drag(idx: int, pos: Vector2) -> void:
	if idx == _stick_touch_id:
		var radius: float = _safe_rect.size.y * stick_radius_ratio_h
		var delta: Vector2 = pos - _stick_origin
		var dist: float = delta.length()
		if dist > radius:
			delta = delta.normalized() * radius
		_stick_pos = _stick_origin + delta

		var norm_mag: float = dist / maxf(radius, 1.0)
		if norm_mag < stick_deadzone:
			_stick_vec = Vector2.ZERO
		else:
			var remapped: float = clampf((norm_mag - stick_deadzone) / (1.0 - stick_deadzone), 0.0, 1.0)
			_stick_vec = delta.normalized() * remapped
		if player != null:
			player.set_stick_input(_stick_vec)

	elif idx == _look_touch_id:
		var d: Vector2 = pos - _look_last_pos
		_look_last_pos = pos
		var h: float = maxf(_safe_rect.size.y, 1.0)
		var deg_x: float = (d.x / h) * swipe_yaw_deg_per_h
		var deg_y: float = (d.y / h) * swipe_pitch_deg_per_h
		if camera_rig != null:
			camera_rig.queue_look_delta_deg(Vector2(deg_x, deg_y))

func _handle_touch_up(idx: int) -> void:
	if _active_btn_touches.has(idx):
		_active_btn_touches.erase(idx)
	elif idx == _stick_touch_id:
		_stick_touch_id = -1
		_stick_vec = Vector2.ZERO
		if player != null:
			player.set_stick_input(Vector2.ZERO)
	elif idx == _look_touch_id:
		_look_touch_id = -1

func _hit_test_button(pos: Vector2) -> String:
	for btn in _buttons:
		if not bool(btn["visible"]):
			continue
		var c: Vector2 = btn["center"]
		var r: float = float(btn["radius"])
		if pos.distance_to(c) <= r * 1.12:
			return String(btn["id"])
	return ""

func _trigger_button(btn_id: String) -> void:
	match btn_id:
		"sprint":
			if player != null:
				player.cycle_gait_on_tap()
		"camera":
			AudioManager.play_ui_apply(-5.0, 1.15)
			if camera_rig != null:
				camera_rig.cycle_preset()
				_sync_dev_panel_from_values()
		"crouch":
			if player != null:
				player.play_crouch_sfx()

func _is_button_pressed(btn_id: String) -> bool:
	for k in _active_btn_touches.keys():
		if String(_active_btn_touches[k]) == btn_id:
			return true
	return false

# ==================== ОТРИСОВКА ЧЕРЕЗ _draw() ====================
func _on_draw_controls() -> void:
	var font: Font = ThemeDB.fallback_font
	var h: float = _safe_rect.size.y

	# Плавающий стик (появляется под пальцем в левых 45%)
	if _stick_touch_id != -1:
		var radius: float = h * stick_radius_ratio_h
		_draw_layer.draw_circle(_stick_origin, radius, Color(0.08, 0.09, 0.14, 0.30))
		_draw_layer.draw_arc(_stick_origin, radius, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.45), 2.5, true)
		_draw_layer.draw_arc(_stick_origin, radius * stick_deadzone, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.20), 1.2, true)
		_draw_layer.draw_circle(_stick_pos, radius * 0.36, Color(1.0, 1.0, 1.0, 0.48))
		_draw_layer.draw_arc(_stick_pos, radius * 0.36, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.78), 2.0, true)

	# Кнопки
	for btn in _buttons:
		if not bool(btn["visible"]):
			continue
		var btn_id: String = String(btn["id"])
		var c: Vector2 = btn["center"]
		var r: float = float(btn["radius"])
		var pressed: bool = _is_button_pressed(btn_id)
		var alpha: float = btn_alpha_pressed if pressed else btn_alpha_idle

		var fill_col: Color = Color(0.10, 0.12, 0.18, alpha)
		var rim_col: Color = Color(1.0, 1.0, 1.0, minf(alpha + 0.28, 0.96))

		var label_text: String = String(btn["label"])
		if btn_id == "sprint" and player != null:
			label_text = player.get_gait_label()
			if player.gait_mode == Player.GaitMode.JOG:
				rim_col = Color(0.24, 0.90, 0.96, minf(alpha + 0.35, 1.0))
			elif player.gait_mode == Player.GaitMode.SPRINT:
				rim_col = Color(1.0, 0.56, 0.30, minf(alpha + 0.40, 1.0))
		elif btn_id == "camera" and camera_rig != null:
			label_text = "CAM %d" % camera_rig.get_preset_number()

		_draw_layer.draw_circle(c, r, fill_col)
		_draw_layer.draw_arc(c, r, 0.0, TAU, 44, rim_col, 2.5, true)

		if font != null:
			var fs: int = maxi(12, int(r * 0.34))
			var tw: float = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			_draw_layer.draw_string(
				font,
				Vector2(c.x - tw * 0.5, c.y + float(fs) * 0.35),
				label_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				fs,
				Color(1.0, 1.0, 1.0, minf(alpha + 0.55, 1.0))
			)

# ==================== DEV ОТЛАДОЧНАЯ ПАНЕЛЬ ====================
func _build_dev_ui() -> void:
	_dev_toggle_btn = Button.new()
	_dev_toggle_btn.text = "DEV"
	_dev_toggle_btn.focus_mode = Control.FOCUS_NONE
	_dev_toggle_btn.custom_minimum_size = Vector2(72, 40)
	_dev_toggle_btn.add_theme_font_size_override("font_size", 15)
	_dev_toggle_btn.add_theme_stylebox_override("normal", _flat_style(Color(0.10, 0.12, 0.18, 0.58), Color(1, 1, 1, 0.35), 8))
	_dev_toggle_btn.pressed.connect(_toggle_dev_panel)
	add_child(_dev_toggle_btn)
	_reposition_dev_button()

	_dev_panel = PanelContainer.new()
	_dev_panel.visible = false
	_dev_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_dev_panel.offset_left = 18
	_dev_panel.offset_top = 66
	_dev_panel.offset_right = 430
	_dev_panel.offset_bottom = -18
	_dev_panel.add_theme_stylebox_override("panel", _flat_style(Color(0.08, 0.09, 0.14, 0.92), Color(0.95, 0.42, 0.74, 0.65), 12))
	add_child(_dev_panel)

	var scroll: ScrollContainer = ScrollContainer.new()
	_dev_panel.add_child(scroll)

	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	scroll.add_child(col)

	var title: Label = Label.new()
	title.text = "DEV: Камера и движение"
	title.add_theme_font_size_override("font_size", 17)
	col.add_child(title)

	_add_slider(col, "distance", "Дистанция (м)", 1.0, 7.0, 0.05, func(v: float) -> void:
		if camera_rig != null: camera_rig.override_distance = v
	)
	_add_slider(col, "shoulder", "Плечо X (м)", -0.8, 1.0, 0.02, func(v: float) -> void:
		if camera_rig != null: camera_rig.override_shoulder = v
	)
	_add_slider(col, "height", "Высота точки (м)", 0.8, 2.4, 0.02, func(v: float) -> void:
		if camera_rig != null: camera_rig.override_height = v
	)
	_add_slider(col, "pitch", "Наклон (°)", -60.0, 40.0, 1.0, func(v: float) -> void:
		if camera_rig != null: camera_rig.pitch_rad = deg_to_rad(v)
	)
	_add_slider(col, "fov", "FOV (°)", 30.0, 85.0, 0.5, func(v: float) -> void:
		if camera_rig != null: camera_rig.override_fov = v
	)
	_add_slider(col, "sens_x", "Чувств. X", 0.2, 3.0, 0.05, func(v: float) -> void:
		if camera_rig != null: camera_rig.sensitivity_x = v
	)
	_add_slider(col, "sens_y", "Чувств. Y", 0.2, 3.0, 0.05, func(v: float) -> void:
		if camera_rig != null: camera_rig.sensitivity_y = v
	)
	_add_slider(col, "follow_speed", "Follow Speed", 1.0, 10.0, 0.1, func(v: float) -> void:
		if camera_rig != null: camera_rig.follow_speed = v
	)
	_add_slider(col, "return_delay", "Задержка возврата (с)", 0.2, 4.0, 0.1, func(v: float) -> void:
		if camera_rig != null: camera_rig.auto_return_delay = v
	)
	_add_slider(col, "walk_spd", "Скорость шага", 0.5, 3.0, 0.05, func(v: float) -> void:
		if player != null: player.walk_speed = v
	)
	_add_slider(col, "jog_spd", "Скорость бега", 2.0, 5.5, 0.05, func(v: float) -> void:
		if player != null: player.jog_speed = v
	)
	_add_slider(col, "sprint_spd", "Скорость спринта", 4.0, 9.0, 0.05, func(v: float) -> void:
		if player != null: player.sprint_speed = v
	)

	_add_toggle(col, "bobbing", "Покачивание камеры", func(on: bool) -> void:
		if camera_rig != null: camera_rig.enable_bobbing = on
	)
	_add_toggle(col, "invert_y", "Инверсия Y", func(on: bool) -> void:
		if camera_rig != null: camera_rig.invert_y = on
	)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	col.add_child(btn_row)

	var save_btn: Button = Button.new()
	save_btn.text = "Сохранить"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_save_camera_cfg)
	btn_row.add_child(save_btn)

	var copy_btn: Button = Button.new()
	copy_btn.text = "Копировать значения"
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.pressed.connect(_copy_values_to_clipboard)
	btn_row.add_child(copy_btn)

	var menu_btn: Button = Button.new()
	menu_btn.text = "В главное меню"
	menu_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_back()
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	)
	col.add_child(menu_btn)

	_dev_status_lbl = Label.new()
	_dev_status_lbl.add_theme_font_size_override("font_size", 12)
	_dev_status_lbl.add_theme_color_override("font_color", Color(0.32, 0.92, 0.96, 0.95))
	col.add_child(_dev_status_lbl)

func _reposition_dev_button() -> void:
	if _dev_toggle_btn != null:
		_dev_toggle_btn.position = Vector2(_safe_rect.position.x + 16.0, _safe_rect.position.y + 16.0)

func _toggle_dev_panel() -> void:
	AudioManager.play_ui_back(-5.0, 1.12)
	_dev_open = not _dev_open
	_dev_panel.visible = _dev_open
	if _dev_open:
		_reset_all_touches()
		_sync_dev_panel_from_values()

func _add_slider(parent: VBoxContainer, key: String, title: String, min_v: float, max_v: float, step_v: float, on_change: Callable) -> void:
	var row: VBoxContainer = VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	parent.add_child(row)

	var top: HBoxContainer = HBoxContainer.new()
	row.add_child(top)
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	top.add_child(lbl)

	var val_lbl: Label = Label.new()
	val_lbl.add_theme_font_size_override("font_size", 13)
	top.add_child(val_lbl)

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		on_change.call(v)
	)
	row.add_child(sl)
	_dev_sliders[key] = {"slider": sl, "label": val_lbl}

func _add_toggle(parent: VBoxContainer, key: String, title: String, on_change: Callable) -> void:
	var cb: CheckBox = CheckBox.new()
	cb.text = title
	cb.toggled.connect(on_change)
	parent.add_child(cb)
	_dev_toggles[key] = cb

func _sync_dev_panel_from_values() -> void:
	if camera_rig == null or player == null or _dev_sliders.is_empty():
		return
	_set_slider_val("distance", camera_rig.get_active_distance())
	_set_slider_val("shoulder", camera_rig.get_active_shoulder())
	_set_slider_val("height", camera_rig.get_active_height())
	_set_slider_val("pitch", rad_to_deg(camera_rig.pitch_rad))
	_set_slider_val("fov", camera_rig.override_fov if camera_rig.override_fov > 0.0 else camera_rig.camera.fov)
	_set_slider_val("sens_x", camera_rig.sensitivity_x)
	_set_slider_val("sens_y", camera_rig.sensitivity_y)
	_set_slider_val("follow_speed", camera_rig.follow_speed)
	_set_slider_val("return_delay", camera_rig.auto_return_delay)
	_set_slider_val("walk_spd", player.walk_speed)
	_set_slider_val("jog_spd", player.jog_speed)
	_set_slider_val("sprint_spd", player.sprint_speed)
	(_dev_toggles["bobbing"] as CheckBox).set_pressed_no_signal(camera_rig.enable_bobbing)
	(_dev_toggles["invert_y"] as CheckBox).set_pressed_no_signal(camera_rig.invert_y)

func _set_slider_val(key: String, v: float) -> void:
	if not _dev_sliders.has(key):
		return
	var entry: Dictionary = _dev_sliders[key]
	(entry["slider"] as HSlider).set_value_no_signal(v)
	(entry["label"] as Label).text = "%.2f" % v

func _save_camera_cfg() -> void:
	if camera_rig == null or player == null:
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("camera", "distance", camera_rig.get_active_distance())
	cfg.set_value("camera", "shoulder", camera_rig.get_active_shoulder())
	cfg.set_value("camera", "height", camera_rig.get_active_height())
	cfg.set_value("camera", "pitch_deg", rad_to_deg(camera_rig.pitch_rad))
	cfg.set_value("camera", "fov", camera_rig.override_fov if camera_rig.override_fov > 0.0 else camera_rig.camera.fov)
	cfg.set_value("camera", "sens_x", camera_rig.sensitivity_x)
	cfg.set_value("camera", "sens_y", camera_rig.sensitivity_y)
	cfg.set_value("camera", "follow_speed", camera_rig.follow_speed)
	cfg.set_value("camera", "return_delay", camera_rig.auto_return_delay)
	cfg.set_value("camera", "bobbing", camera_rig.enable_bobbing)
	cfg.set_value("camera", "invert_y", camera_rig.invert_y)
	cfg.set_value("player", "walk_speed", player.walk_speed)
	cfg.set_value("player", "jog_speed", player.jog_speed)
	cfg.set_value("player", "sprint_speed", player.sprint_speed)
	cfg.save(CAMERA_CFG_PATH)
	AudioManager.play_ui_apply()
	_dev_status_lbl.text = "Сохранено в user://camera.cfg"

func _load_camera_cfg() -> void:
	if camera_rig == null or player == null:
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(CAMERA_CFG_PATH) != OK:
		return
	camera_rig.override_distance = float(cfg.get_value("camera", "distance", -1.0))
	camera_rig.override_shoulder = float(cfg.get_value("camera", "shoulder", -999.0))
	camera_rig.override_height = float(cfg.get_value("camera", "height", -1.0))
	camera_rig.pitch_rad = deg_to_rad(float(cfg.get_value("camera", "pitch_deg", -10.0)))
	camera_rig.override_fov = float(cfg.get_value("camera", "fov", -1.0))
	camera_rig.sensitivity_x = float(cfg.get_value("camera", "sens_x", 1.0))
	camera_rig.sensitivity_y = float(cfg.get_value("camera", "sens_y", 1.0))
	camera_rig.follow_speed = float(cfg.get_value("camera", "follow_speed", 10.0))
	camera_rig.auto_return_delay = float(cfg.get_value("camera", "return_delay", 1.2))
	camera_rig.enable_bobbing = bool(cfg.get_value("camera", "bobbing", true))
	camera_rig.invert_y = bool(cfg.get_value("camera", "invert_y", false))
	player.walk_speed = float(cfg.get_value("player", "walk_speed", 1.5))
	player.jog_speed = float(cfg.get_value("player", "jog_speed", 3.5))
	player.sprint_speed = float(cfg.get_value("player", "sprint_speed", 6.0))

func _copy_values_to_clipboard() -> void:
	if camera_rig == null or player == null:
		return
	var text: String = "distance=%.2f, shoulder=%.2f, height=%.2f, pitch=%.1f, fov=%.1f, sens_x=%.2f, sens_y=%.2f, follow_speed=%.1f, return_delay=%.2f, bobbing=%s, invert_y=%s, walk=%.2f, jog=%.2f, sprint=%.2f" % [
		camera_rig.get_active_distance(),
		camera_rig.get_active_shoulder(),
		camera_rig.get_active_height(),
		rad_to_deg(camera_rig.pitch_rad),
		camera_rig.override_fov if camera_rig.override_fov > 0.0 else camera_rig.camera.fov,
		camera_rig.sensitivity_x,
		camera_rig.sensitivity_y,
		camera_rig.follow_speed,
		camera_rig.auto_return_delay,
		str(camera_rig.enable_bobbing),
		str(camera_rig.invert_y),
		player.walk_speed,
		player.jog_speed,
		player.sprint_speed
	]
	DisplayServer.clipboard_set(text)
	_dev_status_lbl.text = "Значения скопированы в буфер обмена"

func _flat_style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb
