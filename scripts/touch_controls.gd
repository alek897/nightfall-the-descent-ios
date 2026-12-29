class_name TouchControls
extends CanvasLayer

const CAMERA_CFG_PATH: String = "user://camera.cfg"
const MAIN_MENU_SCENE: String = "res://scenes/MainMenu.tscn"
const SETTINGS_SCENE: String = "res://scenes/Settings.tscn"

# 8 слотов кругового меню оружия 1в1 как на фото (по часовой стрелке от верха)
var WHEEL_SLOTS: Array[Dictionary] = [
	{
		"id": "ak74", "slot_label": "АВТОМАТ", "title": "AK-74M", "subtitle": "АВТОМАТ",
		"unlocked": true, "dmg": 4.2, "rof": 4.6, "acc": 3.0
	},
	{
		"id": "", "slot_label": "ВИНТОВКА", "title": "ПУСТОЙ СЛОТ", "subtitle": "ВИНТОВКА",
		"unlocked": false, "dmg": 0.0, "rof": 0.0, "acc": 0.0
	},
	{
		"id": "", "slot_label": "МЕТАТЕЛЬНОЕ", "title": "ПУСТОЙ СЛОТ", "subtitle": "МЕТАТЕЛЬНОЕ",
		"unlocked": false, "dmg": 0.0, "rof": 0.0, "acc": 0.0
	},
	{
		"id": "", "slot_label": "ДРОБОВИК", "title": "ПУСТОЙ СЛОТ", "subtitle": "ДРОБОВИК",
		"unlocked": false, "dmg": 0.0, "rof": 0.0, "acc": 0.0
	},
	{
		"id": "fist", "slot_label": "КУЛАК", "title": "КУЛАК", "subtitle": "БЛИЖНИЙ БОЙ",
		"unlocked": true, "dmg": 1.5, "rof": 3.0, "acc": 5.0
	},
	{
		"id": "", "slot_label": "БИТА / ЛОМ", "title": "ПУСТОЙ СЛОТ", "subtitle": "БИТА / ЛОМ",
		"unlocked": false, "dmg": 0.0, "rof": 0.0, "acc": 0.0
	},
	{
		"id": "", "slot_label": "ПИСТОЛЕТ", "title": "ПУСТОЙ СЛОТ", "subtitle": "ПИСТОЛЕТ",
		"unlocked": false, "dmg": 0.0, "rof": 0.0, "acc": 0.0
	},
	{
		"id": "", "slot_label": "ПП", "title": "ПУСТОЙ СЛОТ", "subtitle": "ПИСТОЛЕТ-ПУЛЕМЁТ",
		"unlocked": false, "dmg": 0.0, "rof": 0.0, "acc": 0.0
	},
]

@export_group("Joystick")
@export var stick_zone_ratio_x: float = 0.36
@export var stick_deadzone: float = 0.12

@export_group("Camera Swipe")
@export var swipe_yaw_deg_per_h: float = 195.0
@export var swipe_pitch_deg_per_h: float = 120.0

@export_group("Haptics")
@export var haptic_ms: int = 12

var player: Player = null
var camera_rig: CameraRig = null

var _draw_layer: Control
var _safe_rect: Rect2 = Rect2()
var _vp_size: Vector2 = Vector2(1560.0, 720.0)

# Мультитач
var _stick_touch_id: int = -1
var _stick_center: Vector2 = Vector2.ZERO
var _stick_radius: float = 90.0
var _stick_pos: Vector2 = Vector2.ZERO
var _stick_vec: Vector2 = Vector2.ZERO

var _look_touch_id: int = -1
var _look_last_pos: Vector2 = Vector2.ZERO

var _active_btn_touches: Dictionary = {} # touch_index -> button_id
var _buttons: Array[Dictionary] = []

# Уведомления (тосты)
var _toast_text: String = ""
var _toast_timer: float = 0.0

# Меню паузы
var district: Node
var _pause_open: bool = false
var _pause_overlay: ColorRect

# Круговое меню выбора оружия (GTA 6 стиль 1в1)
var _wheel_open: bool = false
var _wheel_selected_idx: int = 0
var _wheel_center: Vector2 = Vector2.ZERO
var _wheel_r_inner: float = 100.0
var _wheel_r_outer: float = 230.0
var _wheel_card_rect: Rect2 = Rect2()
var _wheel_select_btn_rect: Rect2 = Rect2()
var _wheel_drag_touch_id: int = -1

# Вспышка выстрела / обратной связи
var _fire_flash: float = 0.0
var _ak74_icon_tex: Texture2D = null
var _door_active: bool = false
var _door_pos: Vector3 = Vector3.ZERO
var _door_label: String = ""
var _door_scene: String = ""
var _minimap_is_city: bool = false
var _minimap_city_checked: bool = false
var _minimap_buildings: Array[Rect2] = []
var _ctx_btn_rect: Rect2 = Rect2()
var _ctx_mode: String = "" # "door" или "loot"
var _loot_modal: LootModal = null
var _ctx_cop: Node3D = null

func setup(p: Player, rig: CameraRig) -> void:
	player = p
	camera_rig = rig
	_load_camera_cfg()

func set_door_zone(pos: Vector3, label: String, scene_path: String) -> void:
	_door_active = true
	_door_pos = pos
	_door_label = label
	_door_scene = scene_path

func _ensure_loot_modal() -> void:
	if _loot_modal == null:
		_loot_modal = LootModal.new()
		add_child(_loot_modal)

func _open_corpse_loot_ui(cop: Node3D) -> void:
	_ensure_loot_modal()
	if cop == null or player == null:
		return
	if bool(cop.get("is_looted")):
		return
	cop.set("is_looted", true)
	var is_omon: bool = cop.is_in_group("omon")
	var items: Array[Dictionary] = []
	if is_omon:
		items = [
			{"id": "ak74", "name": "АК-74", "qty_text": "x1", "tex": LootModal.TEX_AK74, "money": 0, "ammo": 0},
			{"id": "ammo", "name": "Патроны к АК-74", "qty_text": "x30", "tex": LootModal.TEX_AMMO, "money": 0, "ammo": 30},
			{"id": "money", "name": "Деньги", "qty_text": "x25 000 ₽", "tex": LootModal.TEX_MONEY, "money": 25000, "ammo": 0},
			{"id": "chain", "name": "Золотая цепочка", "qty_text": "x1", "tex": LootModal.TEX_BAG, "money": 5000, "ammo": 0},
			{"id": "phone", "name": "Смартфон 15", "qty_text": "x1", "tex": LootModal.TEX_BAG, "money": 8000, "ammo": 0},
		]
	else:
		items = [
			{"id": "pm", "name": "Пистолет Макарова (ПМ)", "qty_text": "x1", "tex": LootModal.TEX_PM, "money": 0, "ammo": 0},
			{"id": "money", "name": "Деньги", "qty_text": "x5 000 ₽", "tex": LootModal.TEX_MONEY, "money": 5000, "ammo": 0},
			{"id": "chain", "name": "Золотая цепочка", "qty_text": "x1", "tex": LootModal.TEX_BAG, "money": 3500, "ammo": 0},
			{"id": "phone", "name": "Смартфон 15", "qty_text": "x1", "tex": LootModal.TEX_BAG, "money": 4000, "ammo": 0},
			{"id": "ammo", "name": "Патроны к АК-74", "qty_text": "x30", "tex": LootModal.TEX_AMMO, "money": 0, "ammo": 30},
		]
	var apply_item := func(it: Dictionary):
		var add_m: int = int(it.get("money", 0))
		var add_a: int = int(it.get("ammo", 0))
		if add_m > 0:
			player.money += add_m
		if add_a > 0:
			player.ammo_reserve += add_a
		if String(it.get("id", "")) == "ak74":
			player.armor = minf(player.max_armor, player.armor + 25.0)
	var take_all := func(all_items: Array[Dictionary]):
		for it in all_items:
			apply_item.call(it)
	_loot_modal.open_corpse_loot(items, apply_item, take_all)

func _ready() -> void:
	layer = 10
	_draw_layer = Control.new()
	_draw_layer.name = "RussiaX_HUD"
	_draw_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_draw_hud)
	add_child(_draw_layer)

	if ResourceLoader.exists("res://assets/textures/ak74_icon.png"):
		_ak74_icon_tex = load("res://assets/textures/ak74_icon.png") as Texture2D
	_recompute_layout()
	_build_pause_menu()
	get_viewport().size_changed.connect(_on_viewport_resized)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _process(delta: float) -> void:
	# Компенсируем замедление времени для плавности интерфейса
	var raw_dt: float = delta / maxf(Engine.time_scale, 0.05)
	if _toast_timer > 0.0:
		_toast_timer -= raw_dt
	if _fire_flash > 0.0:
		_fire_flash = maxf(0.0, _fire_flash - raw_dt * 6.0)
	if player != null and player.is_fire_held and not player.has_shotgun and player.equipped_weapon == "ak74" and not player.is_reloading and player.ammo_mag > 0:
		_fire_flash = maxf(_fire_flash, 0.55)
	_ctx_mode = ""
	_ctx_cop = null
	if player != null and not player.is_dead and not _wheel_open and not _pause_open:
		for cop in get_tree().get_nodes_in_group("police"):
			if cop != null and cop.get("hp") != null and float(cop.get("hp")) <= 0.0 and not bool(cop.get("is_looted")):
				if player.global_position.distance_to(cop.global_position) <= 2.3:
					_ctx_mode = "loot"
					_ctx_cop = cop as Node3D
					break
		if _ctx_mode == "" and district != null and district._active >= 0 and player.vehicle == null:
			_ctx_mode = "shop"
		if _ctx_mode == "" and _door_active and player.global_position.distance_to(_door_pos) <= 1.8:
			_ctx_mode = "door"
	if _draw_layer != null:
		_draw_layer.queue_redraw()

func _on_viewport_resized() -> void:
	_recompute_layout()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_all_touches()
		if _wheel_open:
			_toggle_weapon_wheel(false)

func _reset_all_touches() -> void:
	_stick_touch_id = -1
	_stick_vec = Vector2.ZERO
	_stick_pos = _stick_center
	_look_touch_id = -1
	_wheel_drag_touch_id = -1
	_active_btn_touches.clear()
	if player != null:
		player.set_stick_input(Vector2.ZERO)
		player.is_fire_held = false

func _show_toast(msg: String, duration: float = 1.8) -> void:
	_toast_text = msg
	_toast_timer = duration

func _compute_safe_rect_in_viewport() -> Rect2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_px: Rect2i = DisplayServer.get_display_safe_area()
	if win_size.x <= 0 or win_size.y <= 0 or safe_px.size.x <= 0 or safe_px.size.y <= 0:
		return Rect2(Vector2.ZERO, vp)
	var sx: float = vp.x / float(win_size.x)
	var sy: float = vp.y / float(win_size.y)
	var r := Rect2(
		Vector2(float(safe_px.position.x) * sx, float(safe_px.position.y) * sy),
		Vector2(float(safe_px.size.x) * sx, float(safe_px.size.y) * sy)
	)
	return r.intersection(Rect2(Vector2.ZERO, vp))

func _recompute_layout() -> void:
	_vp_size = get_viewport().get_visible_rect().size
	_safe_rect = _compute_safe_rect_in_viewport()
	var h: float = _safe_rect.size.y
	var lx: float = _safe_rect.position.x
	var rx: float = _safe_rect.end.x
	var ty: float = _safe_rect.position.y
	var by: float = _safe_rect.end.y
	var cx: float = _safe_rect.position.x + _safe_rect.size.x * 0.5
	var cy: float = _safe_rect.position.y + _safe_rect.size.y * 0.5

	# Геометрия кругового меню оружия 1в1 как на фото
	_wheel_center = Vector2(cx - h * 0.04, cy + h * 0.03)
	_wheel_r_outer = h * 0.395
	_wheel_r_inner = h * 0.168
	var card_w: float = h * 0.355
	var card_h: float = h * 0.455
	var card_x: float = minf(rx - card_w - h * 0.035, _wheel_center.x + _wheel_r_outer + h * 0.075)
	var card_y: float = cy - card_h * 0.46
	_wheel_card_rect = Rect2(card_x, card_y, card_w, card_h)
	_wheel_select_btn_rect = Rect2(
		card_x + card_w * 0.08,
		card_y + card_h - h * 0.095,
		card_w * 0.84,
		h * 0.072
	)

	# Левый джойстик (1в1 как на фото)
	_stick_radius = h * 0.132
	_stick_center = Vector2(lx + h * 0.195, by - h * 0.215)
	if _stick_touch_id == -1:
		_stick_pos = _stick_center

	_buttons.clear()

	# Верхние правые кнопки: Телефон и Пауза
	_buttons.append({
		"id": "top_phone", "shape": "rect",
		"rect": Rect2(rx - h * 0.205, ty + h * 0.032, h * 0.068, h * 0.068)
	})
	_buttons.append({
		"id": "pause", "shape": "rect",
		"rect": Rect2(rx - h * 0.118, ty + h * 0.032, h * 0.068, h * 0.068)
	})
	# Карточка оружия справа сверху — открывает круговое меню выбора оружия
	_buttons.append({
		"id": "weapon_card", "shape": "rect",
		"rect": Rect2(rx - h * 0.335, ty + h * 0.125, h * 0.285, h * 0.115)
	})

	# Нижние левые кнопки рядом со стиком
	_buttons.append({
		"id": "crouch", "shape": "circle", "label": "ПРИСЕД",
		"center": Vector2(lx + h * 0.430, by - h * 0.245), "radius": h * 0.056
	})
	_buttons.append({
		"id": "walk", "shape": "circle", "label": "ШАГ",
		"center": Vector2(lx + h * 0.395, by - h * 0.095), "radius": h * 0.056
	})
	_buttons.append({
		"id": "medkit", "shape": "rect", "label": "",
		"rect": Rect2(lx + h * 0.482, by - h * 0.128, h * 0.068, h * 0.064)
	})
	_buttons.append({
		"id": "armor", "shape": "rect", "label": "",
		"rect": Rect2(lx + h * 0.574, by - h * 0.128, h * 0.068, h * 0.064)
	})

	_ctx_btn_rect = Rect2(cx - h * 0.165, by - h * 0.205, h * 0.330, h * 0.072)

	# Нижняя центральная кнопка: ОСМОТРЕТЬСЯ
	_buttons.append({
		"id": "freelook", "shape": "rect", "label": "ОСМОТРЕТЬСЯ",
		"rect": Rect2(cx - h * 0.145, by - h * 0.105, h * 0.290, h * 0.068)
	})

	# Нижний правый блок кнопок (1в1 дуга как на фото)
	_buttons.append({
		"id": "fire", "shape": "circle", "label": "ОГОНЬ",
		"center": Vector2(rx - h * 0.315, by - h * 0.228), "radius": h * 0.098
	})
	_buttons.append({
		"id": "sprint", "shape": "circle", "label": "БЕГ",
		"center": Vector2(rx - h * 0.095, by - h * 0.470), "radius": h * 0.055
	})
	_buttons.append({
		"id": "jump", "shape": "circle", "label": "ПРЫЖОК",
		"center": Vector2(rx - h * 0.095, by - h * 0.305), "radius": h * 0.055
	})
	_buttons.append({
		"id": "melee", "shape": "circle", "label": "УДАР",
		"center": Vector2(rx - h * 0.125, by - h * 0.125), "radius": h * 0.060
	})
	_buttons.append({
		"id": "aim", "shape": "circle", "label": "ПРИЦЕЛ",
		"center": Vector2(rx - h * 0.295, by - h * 0.435), "radius": h * 0.056
	})
	_buttons.append({
		"id": "reload", "shape": "circle", "label": "ПЕРЕЗАРЯДКА",
		"center": Vector2(rx - h * 0.455, by - h * 0.375), "radius": h * 0.056
	})
	_buttons.append({
		"id": "car", "shape": "circle", "label": "В АВТО",
		"center": Vector2(rx - h * 0.505, by - h * 0.225), "radius": h * 0.056
	})
	_buttons.append({
		"id": "cover", "shape": "circle", "label": "УКРЫТИЕ",
		"center": Vector2(rx - h * 0.425, by - h * 0.098), "radius": h * 0.052
	})
	_buttons.append({
		"id": "phone", "shape": "circle", "label": "ТЕЛЕФОН",
		"center": Vector2(rx - h * 0.655, by - h * 0.098), "radius": h * 0.052
	})

# ==================== КРУГОВОЕ МЕНЮ ВЫБОРА ОРУЖИЯ ====================
func _toggle_weapon_wheel(open: bool) -> void:
	if _wheel_open == open:
		return
	_wheel_open = open
	_reset_all_touches()
	if open:
		Engine.time_scale = 0.25
		_sync_wheel()
		_wheel_selected_idx = 0
		if player != null and player.equipped_weapon == "fist":
			_wheel_selected_idx = 4
		AudioManager.play_ui_apply(-3.0, 1.12)
		Input.vibrate_handheld(haptic_ms)
	else:
		Engine.time_scale = 1.0
		AudioManager.play_ui_back(-4.0, 1.04)

func _wheel_hit_sector(pos: Vector2) -> int:
	var v: Vector2 = pos - _wheel_center
	var dist: float = v.length()
	if dist < _wheel_r_inner * 0.85 or dist > _wheel_r_outer * 1.12:
		return -1
	# Угол от верха (-PI/2) по часовой стрелке [0..TAU)
	var ang: float = atan2(v.y, v.x) + PI * 0.5 + (TAU / 16.0)
	ang = fposmod(ang, TAU)
	return clampi(int(floor(ang / (TAU / 8.0))), 0, 7)

func _handle_wheel_touch_down(idx: int, pos: Vector2) -> void:
	# Кнопка ВЫБРАТЬ на карточке справа
	if _wheel_select_btn_rect.grow(8.0).has_point(pos):
		_confirm_wheel_selection()
		return

	# Сектор на круговом меню
	var sec: int = _wheel_hit_sector(pos)
	if sec != -1:
		if _wheel_selected_idx != sec:
			_wheel_selected_idx = sec
			Input.vibrate_handheld(8)
			AudioManager.play_ui_apply(-9.0, 1.25 if bool(WHEEL_SLOTS[sec]["unlocked"]) else 0.78)
		_wheel_drag_touch_id = idx
		return

	# Нажатие внутри карточки характеристик справа — ничего не закрываем
	if _wheel_card_rect.has_point(pos):
		return

	# Нажатие по центру «АРСЕНАЛ» или вне колеса — закрываем меню
	_toggle_weapon_wheel(false)

func _handle_wheel_touch_drag(idx: int, pos: Vector2) -> void:
	if idx != _wheel_drag_touch_id:
		return
	var sec: int = _wheel_hit_sector(pos)
	if sec != -1 and sec != _wheel_selected_idx:
		_wheel_selected_idx = sec
		Input.vibrate_handheld(6)
		AudioManager.play_ui_apply(-10.0, 1.22 if bool(WHEEL_SLOTS[sec]["unlocked"]) else 0.80)

func _confirm_wheel_selection() -> void:
	var slot: Dictionary = WHEEL_SLOTS[_wheel_selected_idx]
	if not bool(slot["unlocked"]):
		AudioManager.play_ui_back(-4.0, 0.82)
		_show_toast("СЛОТ ПУСТ", 1.2)
		return
	var wid: String = String(slot["id"])
	if player != null:
		player.equip_weapon(wid)
	Input.vibrate_handheld(haptic_ms)
	_show_toast("ВЫБРАНО: " + String(slot["title"]), 1.4)
	_toggle_weapon_wheel(false)

# ==================== МУЛЬТИТАЧ ВВОД ====================
func _input(event: InputEvent) -> void:
	if _pause_open:
		return
	if player != null and player.vehicle != null:
		if event is InputEventScreenTouch and event.pressed:
			var id := _hit_test_button(event.position)
			if id == "pause" or id == "top_phone":
				_handle_touch_down(event.index, event.position)
		elif event is InputEventScreenTouch:
			_handle_touch_up(event.index)
		return
	if not visible:
		_reset_all_touches()
		return
	if _pause_open:
		return
	if player != null and player.is_dead:
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed and _death_t > 2.0:
			_fade_t = 1.0
			player.respawn()
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.canceled:
			if _wheel_open:
				_handle_wheel_touch_down(st.index, st.position)
			else:
				_handle_touch_down(st.index, st.position)
		else:
			if _wheel_open:
				if st.index == _wheel_drag_touch_id:
					_wheel_drag_touch_id = -1
			else:
				_handle_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _wheel_open:
			_handle_wheel_touch_drag(sd.index, sd.position)
		else:
			_handle_touch_drag(sd.index, sd.position)

func _handle_touch_down(idx: int, pos: Vector2) -> void:
	if _ctx_mode != "" and _ctx_btn_rect.grow(8.0).has_point(pos):
		Input.vibrate_handheld(haptic_ms)
		if _ctx_mode == "shop" and district != null:
			district.buy()
		elif _ctx_mode == "loot" and _ctx_cop != null and player != null:
			_open_corpse_loot_ui(_ctx_cop)
		elif _ctx_mode == "door" and _door_scene != "":
			Engine.time_scale = 1.0
			AudioManager.play_ui_apply(-2.0, 1.05)
			get_tree().change_scene_to_file(_door_scene)
		return
	var hit_btn: String = _hit_test_button(pos)
	if hit_btn != "":
		_active_btn_touches[idx] = hit_btn
		Input.vibrate_handheld(haptic_ms)
		_trigger_button(hit_btn)
		return

	if pos.distance_to(_stick_center) <= _stick_radius * 1.45 and _stick_touch_id == -1:
		_stick_touch_id = idx
		_update_stick(pos)
		return

	if pos.x <= _vp_size.x * stick_zone_ratio_x and pos.y >= _vp_size.y * 0.42 and _stick_touch_id == -1:
		_stick_touch_id = idx
		_update_stick(pos)
		return

	if _look_touch_id == -1:
		_look_touch_id = idx
		_look_last_pos = pos

var _btn_last: Dictionary = {}

func _handle_touch_drag(idx: int, pos: Vector2) -> void:
	if _active_btn_touches.has(idx) and String(_active_btn_touches[idx]) in ["fire", "aim"]:
		if _btn_last.has(idx) and camera_rig != null:
			var bd: Vector2 = (pos - _btn_last[idx]) / maxf(_safe_rect.size.y, 1.0)
			camera_rig.queue_look_delta_deg(Vector2(bd.x * swipe_yaw_deg_per_h, bd.y * swipe_pitch_deg_per_h))
		_btn_last[idx] = pos
	elif idx == _stick_touch_id:
		_update_stick(pos)
	elif idx == _look_touch_id:
		var d: Vector2 = pos - _look_last_pos
		_look_last_pos = pos
		var h: float = maxf(_safe_rect.size.y, 1.0)
		var deg_x: float = (d.x / h) * swipe_yaw_deg_per_h
		var deg_y: float = (d.y / h) * swipe_pitch_deg_per_h
		if camera_rig != null:
			camera_rig.queue_look_delta_deg(Vector2(deg_x, deg_y))

func _handle_touch_up(idx: int) -> void:
	_btn_last.erase(idx)
	if _active_btn_touches.has(idx):
		var bid: String = String(_active_btn_touches[idx])
		_active_btn_touches.erase(idx)
		if bid == "fire" and player != null and not _is_pressed("fire"):
			player.is_fire_held = false
	elif idx == _stick_touch_id:
		_stick_touch_id = -1
		_stick_vec = Vector2.ZERO
		_stick_pos = _stick_center
		if player != null:
			player.set_stick_input(Vector2.ZERO)
	elif idx == _look_touch_id:
		_look_touch_id = -1

func _update_stick(pos: Vector2) -> void:
	var delta: Vector2 = pos - _stick_center
	var dist: float = delta.length()
	if dist > _stick_radius:
		delta = delta.normalized() * _stick_radius
	_stick_pos = _stick_center + delta

	var norm_mag: float = dist / maxf(_stick_radius, 1.0)
	if norm_mag < stick_deadzone:
		_stick_vec = Vector2.ZERO
	else:
		var remapped: float = clampf((norm_mag - stick_deadzone) / (1.0 - stick_deadzone), 0.0, 1.0)
		_stick_vec = delta.normalized() * remapped
	if player != null:
		player.set_stick_input(_stick_vec)

func _hit_test_button(pos: Vector2) -> String:
	for btn in _buttons:
		if String(btn["shape"]) == "circle":
			var c: Vector2 = btn["center"]
			var r: float = float(btn["radius"])
			if pos.distance_to(c) <= r * 1.16:
				return String(btn["id"])
		else:
			var rc: Rect2 = btn["rect"]
			if rc.grow(8.0).has_point(pos):
				return String(btn["id"])
	return ""

func _is_pressed(btn_id: String) -> bool:
	for k in _active_btn_touches.keys():
		if String(_active_btn_touches[k]) == btn_id:
			return true
	return false

func _trigger_button(btn_id: String) -> void:
	match btn_id:
		"weapon_card":
			_toggle_weapon_wheel(true)
		"sprint":
			if player != null:
				player.cycle_gait_on_tap()
				AudioManager.play_ui_apply(-5.0, 1.18 if player.gait_mode == Player.GaitMode.SPRINT else 1.0)
				_show_toast(player.get_gait_label(), 1.0)
		"walk":
			if player != null:
				player.toggle_walk_mode()
				AudioManager.play_ui_apply(-5.0, 0.94)
				_show_toast("ШАГ ВКЛ" if player.walk_locked else "ОБЫЧНЫЙ БЕГ", 1.1)
		"crouch":
			if player != null:
				player.toggle_crouch()
		"jump":
			if player != null:
				player.jump()
		"cover":
			if player != null:
				player.toggle_cover()
				_show_toast("В УКРЫТИИ" if player.is_in_cover else "ВЫШЛИ ИЗ УКРЫТИЯ", 1.1)
		"aim":
			if player != null:
				player.toggle_aim()
		"fire":
			if player != null:
				player.is_fire_held = true
				if player.fire_weapon():
					_fire_flash = 1.0
		"reload":
			if player != null:
				if player.equipped_weapon == "fist":
					_show_toast("В РУКАХ КУЛАК", 1.0)
				elif player.reload_weapon():
					_show_toast("ПЕРЕЗАРЯДКА...", 1.0)
				elif player.has_shotgun and player.equipped_weapon == "ak74" and player.ammo_mag < player.ammo_mag_size:
					_show_toast("НЕТ ПАТРОНОВ" if player.ammo_reserve <= 0 else "ПЕРЕЗАРЯДКА...",0.5)
				else:
					_show_toast("МАГАЗИН ПОЛОН", 1.0)
		"car":
			var best: RaptorVehicle
			var distance := 5.5
			var busy := false
			for car in get_tree().get_nodes_in_group("enterable_vehicle"):
				if not car is RaptorVehicle or car.is_wrecked(): continue
				var d: float = car.global_position.distance_to(player.global_position)
				if d>distance: continue
				if car.drive_state != RaptorVehicle.DriveState.PARKED or car.speed_kmh>5.0 or (car.has_method("can_enter") and not car.can_enter(player)):
					busy = true
					continue
				distance = d
				best = car
			if best == null:
				_show_toast("МАШИНА ЗАНЯТА" if busy else "ПОДОЙДИТЕ К МАШИНЕ",1.45)
			else:
				_reset_all_touches()
				best.try_enter(player)
		"melee":
			if player != null:
				player.melee_attack()
			_show_toast("УДАР", 0.7)
		"medkit":
			if player != null and player.use_medkit():
				_show_toast("+30 ЗДОРОВЬЕ", 1.2)
			else:
				_show_toast("ЗДОРОВЬЕ ПОЛНОЕ", 1.0)
		"armor":
			if player != null and player.use_armor():
				_show_toast("+25 БРОНЯ", 1.2)
			else:
				_show_toast("БРОНЯ ПОЛНАЯ", 1.0)
		"phone", "top_phone":
			if player != null:
				player.toggle_phone()
				_show_toast("ТЕЛЕФОН" if player.is_on_phone else "ТЕЛЕФОН УБРАН", 1.8)
			else:
				AudioManager.play_notification()
		"freelook":
			if camera_rig != null:
				camera_rig.is_free_look = not camera_rig.is_free_look
				AudioManager.play_ui_apply(-5.0, 1.08)
				_show_toast("СВОБОДНЫЙ ОБЗОР" if camera_rig.is_free_look else "КАМЕРА ЗА ПЕРСОНАЖЕМ", 1.3)
		"pause":
			_toggle_pause(true)

# ==================== ОТРИСОВКА HUD 1в1 ====================
func _on_draw_hud() -> void:
	var font: Font = ThemeDB.fallback_font
	var h: float = _safe_rect.size.y
	if h < 10.0:
		return

	if _wheel_open:
		_draw_weapon_wheel(font, h)
		if _toast_timer > 0.0 and _toast_text != "":
			_draw_toast(font, h)
		return

	_draw_minimap_and_stats(font, h)
	_draw_top_right_hud(font, h)
	if player != null and player.vehicle != null:
		return # за рулём управление рисует RaptorTouchUI
	_draw_joystick(h)
	_draw_all_buttons(font, h)
	if player != null and not player.is_dead and (player.is_aiming or player.equipped_weapon != "fist"):
		_draw_crosshair()
	if player != null and player.is_dead:
		_draw_death(font)
	if player != null:
		_draw_hit_fx(font)
	if _ctx_mode != "":
		var lbl: String = "ОБЫСКАТЬ" if _ctx_mode == "loot" else _door_label
		if _ctx_mode == "shop": lbl = district._shop_label
		var rim := Color(1.0, 0.72, 0.34, 0.96) if _ctx_mode == "loot" else Color(0.32, 0.90, 1.0, 0.96)
		_draw_round_rect(_ctx_btn_rect, 11.0, Color(0.10, 0.11, 0.17, 0.88), rim, 2.0)
		_draw_centered_text(font, _ctx_btn_rect.get_center() + Vector2(0, 5.0), lbl, 14, Color(1, 1, 1, 0.98))
	if _toast_timer > 0.0 and _toast_text != "":
		_draw_toast(font, h)

func _draw_minimap_and_stats(font: Font, h: float) -> void:
	var lx: float = _safe_rect.position.x
	var ty: float = _safe_rect.position.y
	var r: float = h * 0.138
	var mc := Vector2(lx + h * 0.175, ty + h * 0.175)

	# Тень и тёмная основа миникарты
	_draw_layer.draw_circle(mc + Vector2(0, 3), r + 4.0, Color(0.0, 0.0, 0.0, 0.45))
	_draw_layer.draw_circle(mc, r, Color(0.11, 0.14, 0.18, 0.90))

	_ensure_minimap_scene_cache()
	var yaw: float = camera_rig.get_yaw_rad() if camera_rig != null else 0.0
	var ppos: Vector3 = player.global_position if player != null else Vector3.ZERO
	var scale_m: float = (r / 44.0) if _minimap_is_city else (r / 5.2)
	var target_wp: Vector3 = Vector3(0.12, 0.0, -4.15)

	if get_parent().has_meta("quarantine"):
		var level:=get_parent()
		scale_m=r/37.0
		for bounds in level.outlines:
			if bounds.get_center().distance_to(Vector2(ppos.x,ppos.z))<44:
				_draw_map_rect_world(mc,r,ppos,yaw,scale_m,bounds,Color("50595c"))
		for enemy in get_tree().get_nodes_in_group("infected"):
			var mark:=_world_to_minimap(enemy.position,ppos,yaw,scale_m,mc,r*.91)
			_draw_layer.draw_circle(mark,5.0 if enemy.brute else 3.5,Color("ff6649" if enemy.brute else "f8af63"))
		if level.beacon.visible:
			var goal:=_world_to_minimap(level.EXIT,ppos,yaw,scale_m,mc,r*.88)
			_draw_layer.draw_circle(goal,6,Color("4bf4cb"))
			_draw_layer.draw_line(mc,goal,Color("4bf4cb"),1.5)
	elif _minimap_is_city:
		# Настоящий план города: бульвар, тротуар, жёлтая осевая и реальные здания из city.glb
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(-140.0, -7.5, 280.0, 4.6), Color(0.28, 0.25, 0.32, 0.95))
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(-140.0, -2.9, 280.0, 17.5), Color(0.18, 0.20, 0.25, 0.96))
		var cl_a: Vector2 = _world_to_minimap(Vector3(-120.0, 0.0, 5.5), ppos, yaw, scale_m, mc, r * 0.94)
		var cl_b: Vector2 = _world_to_minimap(Vector3(120.0, 0.0, 5.5), ppos, yaw, scale_m, mc, r * 0.94)
		_draw_layer.draw_line(cl_a, cl_b, Color(0.96, 0.78, 0.26, 0.78), 1.8, true)

		# Подъездная дорога и зона военной базы на миникарте города
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(42.0, 14.0, 12.0, 24.5), Color(0.18, 0.20, 0.25, 0.96))
		var mb_a: Vector2 = _world_to_minimap(Vector3(48.0, 0.0, 14.5), ppos, yaw, scale_m, mc, r * 0.94)
		var mb_b: Vector2 = _world_to_minimap(Vector3(48.0, 0.0, 38.0), ppos, yaw, scale_m, mc, r * 0.94)
		_draw_layer.draw_line(mb_a, mb_b, Color(0.96, 0.78, 0.26, 0.70), 1.4, true)
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(21.5, 35.5, 53.1, 37.0), Color(0.32, 0.42, 0.26, 0.90))
		var base_pt: Vector2 = _world_to_minimap(Vector3(48.0, 0.0, 54.0), ppos, yaw, scale_m, mc, r * 0.88)
		var diamond := PackedVector2Array([base_pt + Vector2(0, -6.5), base_pt + Vector2(6.5, 0), base_pt + Vector2(0, 6.5), base_pt + Vector2(-6.5, 0)])
		_draw_layer.draw_colored_polygon(diamond, Color(0.98, 0.72, 0.24, 0.95))

		for brect in _minimap_buildings:
			var bc := Vector3(brect.get_center().x, 0.0, brect.get_center().y)
			if bc.distance_to(ppos) <= 78.0:
				_draw_map_rect_world(mc, r, ppos, yaw, scale_m, brect, Color(0.34, 0.31, 0.44, 0.92))

		# Метка входа домой на миникарте города
		target_wp = _door_pos if _door_active else Vector3(0.0, 0.0, -4.5)
		var door_pt: Vector2 = _world_to_minimap(target_wp, ppos, yaw, scale_m, mc, r * 0.88)
		_draw_layer.draw_line(mc, door_pt, Color(0.24, 0.88, 1.0, 0.80), 2.5, true)
		_draw_layer.draw_circle(door_pt, 5.2, Color(0.22, 0.90, 1.0, 1.0))
		_draw_layer.draw_arc(door_pt, 5.2, 0.0, TAU, 16, Color(1, 1, 1, 0.92), 1.3, true)
	else:
		# План комнаты Living Room (мировые координаты: x in [-2.70, 2.93], z in [-4.83, 4.39])
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(-2.70, -4.83, 5.63, 9.22), Color(0.20, 0.25, 0.30, 0.95))
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(-1.45, -3.45, 2.90, 3.15), Color(0.29, 0.26, 0.38, 0.90))
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(-0.60, -3.09, 1.09, 2.08), Color(0.13, 0.15, 0.19, 1.0))
		_draw_map_rect_world(mc, r, ppos, yaw, scale_m, Rect2(-0.55, -4.83, 1.37, 0.38), Color(0.76, 0.38, 0.98, 1.0))

		var fire_pt: Vector2 = _world_to_minimap(target_wp, ppos, yaw, scale_m, mc, r * 0.88)
		var mid_pt: Vector2 = _world_to_minimap(Vector3(ppos.x, 0.0, -2.0), ppos, yaw, scale_m, mc, r * 0.88)
		_draw_layer.draw_line(mc, mid_pt, Color(0.70, 0.38, 0.96, 0.95), 4.0, true)
		_draw_layer.draw_line(mid_pt, fire_pt, Color(0.70, 0.38, 0.96, 0.95), 4.0, true)
		_draw_layer.draw_circle(fire_pt, 4.5, Color(1.0, 0.56, 0.30, 1.0))
		if _door_active:
			var d_pt: Vector2 = _world_to_minimap(_door_pos, ppos, yaw, scale_m, mc, r * 0.88)
			_draw_layer.draw_circle(d_pt, 4.5, Color(0.22, 0.90, 1.0, 1.0))

	# Метка полицейского на миникарте (синяя при патруле, мигает красно-синим при погоне)
	for cop in get_tree().get_nodes_in_group("police"):
		if cop != null and cop is Node3D and (cop as Node3D).visible:
			var st = cop.get("state")
			var is_omon: bool = cop.is_in_group("omon")
			var defeated: bool = (st != null and ((is_omon and int(st) == 5) or (not is_omon and int(st) == 4)))
			if not defeated:
				var cop_pt: Vector2 = _world_to_minimap((cop as Node3D).global_position, ppos, yaw, scale_m, mc, r * 0.88)
				var aggro_flash: bool = bool(cop.get("is_aggro")) and int(Time.get_ticks_msec() / 220) % 2 == 0
				var blip_col := Color(1.0, 0.22, 0.26, 1.0) if aggro_flash else (Color(0.95, 0.82, 0.22, 1.0) if is_omon else Color(0.22, 0.66, 1.0, 1.0))
				_draw_layer.draw_circle(cop_pt, 5.6 if is_omon else 5.0, blip_col)
				_draw_layer.draw_arc(cop_pt, 5.6 if is_omon else 5.0, 0.0, TAU, 16, Color(1, 1, 1, 0.92), 1.2, true)

	# Метка броневика ОМОНа на миникарте
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v != null and v is Node3D:
			var v_pt: Vector2 = _world_to_minimap((v as Node3D).global_position, ppos, yaw, scale_m, mc, r * 0.88)
			var v_flash: bool = int(Time.get_ticks_msec() / 160) % 2 == 0
			_draw_layer.draw_rect(Rect2(v_pt.x - 5.5, v_pt.y - 5.5, 11.0, 11.0), Color(0.20, 0.55, 1.0, 1.0) if v_flash else Color(1.0, 0.22, 0.26, 1.0))
			_draw_layer.draw_rect(Rect2(v_pt.x - 5.5, v_pt.y - 5.5, 11.0, 11.0), Color(1, 1, 1, 0.92), false, 1.4)

	# Обычные Raptor — белые квадратики
	for car in get_tree().get_nodes_in_group("enterable_vehicle"):
		if car is Node3D and not car.is_in_group("vehicles") and player != null and player.vehicle != car:
			var car_pt: Vector2 = _world_to_minimap((car as Node3D).global_position, ppos, yaw, scale_m, mc, r * 0.88)
			_draw_layer.draw_rect(Rect2(car_pt.x - 4.0, car_pt.y - 4.0, 8.0, 8.0), Color(0.93, 0.95, 1.0, 0.95))

	# Белая стрелка игрока в центре
	var arrow := PackedVector2Array([
		mc + Vector2(0, -11),
		mc + Vector2(7.5, 9),
		mc + Vector2(0, 4.5),
		mc + Vector2(-7.5, 9)
	])
	_draw_layer.draw_colored_polygon(arrow, Color(0.96, 0.98, 1.0, 1.0))

	# Ободок миникарты
	_draw_layer.draw_arc(mc, r, 0.0, TAU, 64, Color(0.72, 0.76, 0.84, 0.85), 3.0, true)
	_draw_layer.draw_arc(mc, r + 3.0, 0.0, TAU, 64, Color(0.08, 0.10, 0.14, 0.75), 2.0, true)

	# Значок севера N
	var n_pos := mc + Vector2(0, -r)
	_draw_layer.draw_circle(n_pos, 10.0, Color(0.10, 0.11, 0.15, 0.95))
	_draw_layer.draw_arc(n_pos, 10.0, 0.0, TAU, 20, Color(0.85, 0.88, 0.95, 0.65), 1.4, true)
	_draw_centered_text(font, n_pos + Vector2(0, 4), "N", 11, Color(1, 1, 1, 0.95))

	# Зелёная метка дистанции (15)
	var dist_m: int = int(round(ppos.distance_to(Vector3(target_wp.x, ppos.y, target_wp.z))))
	var d_pos := mc + Vector2(r * 0.72, r * 0.70)
	_draw_layer.draw_circle(d_pos, 11.0, Color(0.16, 0.68, 0.34, 0.95))
	_draw_layer.draw_arc(d_pos, 11.0, 0.0, TAU, 20, Color(0.92, 1.0, 0.94, 0.85), 1.5, true)
	_draw_centered_text(font, d_pos + Vector2(0, 3.5), "%d" % max(dist_m, 1), 10, Color(1, 1, 1, 1))

	# Карточка ЗДОРОВЬЕ и БРОНЯ
	var card_x: float = lx + h * 0.038
	var card_y: float = mc.y + r + h * 0.022
	var card_w: float = h * 0.345
	var card_h: float = h * 0.088
	_draw_round_rect(Rect2(card_x, card_y, card_w, card_h), 8.0, Color(0.10, 0.11, 0.16, 0.72), Color(1, 1, 1, 0.16), 1.2)

	var hp_ratio: float = clampf(player.hp / player.max_hp, 0.0, 1.0) if player != null else 1.0
	var ar_ratio: float = clampf(player.armor / player.max_armor, 0.0, 1.0) if player != null else 0.78

	# Сердце + полоса здоровья
	var bar_x: float = card_x + 28.0
	var bar_w: float = card_w - 110.0
	_draw_heart_icon(Vector2(card_x + 15.0, card_y + card_h * 0.31), 6.2, Color(0.98, 0.36, 0.44, 1.0))
	_draw_round_rect(Rect2(bar_x, card_y + card_h * 0.22, bar_w, 8.0), 4.0, Color(0.05, 0.06, 0.09, 0.75), Color(0, 0, 0, 0), 0.0)
	_draw_round_rect(Rect2(bar_x, card_y + card_h * 0.22, maxf(8.0, bar_w * hp_ratio), 8.0), 4.0, Color(0.98, 0.38, 0.46, 1.0), Color(0, 0, 0, 0), 0.0)
	_draw_layer.draw_string(font, Vector2(bar_x + bar_w + 8.0, card_y + card_h * 0.36), "ЗДОРОВЬЕ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.96, 0.99, 0.92))

	# Щит + полоса брони
	_draw_shield_icon(Vector2(card_x + 15.0, card_y + card_h * 0.70), 6.2, Color(0.28, 0.80, 0.98, 1.0))
	_draw_round_rect(Rect2(bar_x, card_y + card_h * 0.62, bar_w, 8.0), 4.0, Color(0.05, 0.06, 0.09, 0.75), Color(0, 0, 0, 0), 0.0)
	_draw_round_rect(Rect2(bar_x, card_y + card_h * 0.62, maxf(8.0, bar_w * ar_ratio), 8.0), 4.0, Color(0.28, 0.82, 0.99, 1.0), Color(0, 0, 0, 0), 0.0)
	_draw_layer.draw_string(font, Vector2(bar_x + bar_w + 8.0, card_y + card_h * 0.75), "БРОНЯ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.96, 0.99, 0.92))

	# Звёзды розыска
	var st_y: float = card_y + card_h + h * 0.015
	var st_w: float = h * 0.255
	var st_h: float = h * 0.054
	_draw_round_rect(Rect2(card_x, st_y, st_w, st_h), 8.0, Color(0.10, 0.11, 0.16, 0.72), Color(1.0, 0.68, 0.42, 0.55), 1.3)
	var stars: int = player.wanted_stars if player != null else 3
	var is_evading: bool = player != null and player.has_meta("wanted_evading") and bool(player.get_meta("wanted_evading"))
	var blink_dim: bool = is_evading and (int(Time.get_ticks_msec() / 280) % 2 == 0)
	var star_col := Color(0.70, 0.84, 1.0, 0.45) if blink_dim else Color(1.0, 0.68, 0.36, 1.0)
	for i in 5:
		var sx: float = card_x + 20.0 + float(i) * 26.0
		var sy: float = st_y + st_h * 0.5
		_draw_star_icon(Vector2(sx, sy), 9.0, i < stars, star_col)
	_draw_shield_icon(Vector2(card_x + st_w - 20.0, st_y + st_h * 0.5), 8.5, Color(1.0, 0.68, 0.44, 0.95))

func _draw_top_right_hud(font: Font, h: float) -> void:
	var rx: float = _safe_rect.end.x
	var ty: float = _safe_rect.position.y

	# Кнопка Телефон (верх право)
	var phone_rc: Rect2 = _buttons[0]["rect"]
	_draw_round_rect(phone_rc, 8.0, Color(0.12, 0.13, 0.19, 0.72), Color(1, 1, 1, 0.35), 1.4)
	_draw_phone_icon(phone_rc.get_center(), phone_rc.size.y * 0.28, Color(0.95, 0.97, 1.0, 0.96))

	# Кнопка Пауза (верх право)
	var pause_rc: Rect2 = _buttons[1]["rect"]
	_draw_round_rect(pause_rc, 8.0, Color(0.12, 0.13, 0.19, 0.72), Color(1, 1, 1, 0.35), 1.4)
	var pc := pause_rc.get_center()
	_draw_layer.draw_rect(Rect2(pc.x - 6, pc.y - 9, 4, 18), Color(0.96, 0.98, 1.0, 0.96))
	_draw_layer.draw_rect(Rect2(pc.x + 2, pc.y - 9, 4, 18), Color(0.96, 0.98, 1.0, 0.96))

	# Карточка оружия (кликабельна — открывает круговое меню оружия)
	var w_rc: Rect2 = _buttons[2]["rect"]
	var w_pressed: bool = _is_pressed("weapon_card")
	var w_border := Color(1.0, 0.56, 0.68, 0.85) if w_pressed else Color(1, 1, 1, 0.26)
	var w_fill := Color(0.18, 0.14, 0.24, 0.84) if w_pressed else Color(0.11, 0.12, 0.18, 0.72)
	_draw_round_rect(w_rc, 9.0, w_fill, w_border, 1.4)

	var eq: String = player.equipped_weapon if player != null else "ak74"
	if eq != "fist":
		if eq == "pm":
			_draw_layer.draw_texture_rect(preload("res://assets/textures/pm_icon.png"), Rect2(w_rc.get_center() - Vector2(34, 32), Vector2(68, 45)), false)
		else:
			_draw_ak_silhouette(w_rc.position + Vector2(18, 16), w_rc.size.x - 36.0, Color(0.95, 0.97, 1.0, 0.92))
		var mag: int = player.ammo_mag if player != null else 30
		var resv: int = player.ammo_reserve if player != null else 120
		var ammo_txt: String = "%d / %d" % [mag, resv]
		if player != null and player.is_reloading:
			ammo_txt = "ПЕРЕЗАР."
		_draw_layer.draw_string(font, Vector2(w_rc.position.x + 14, w_rc.end.y - 7), ammo_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.97, 0.98, 1.0, 0.96))
		# Иконки патронов справа
		for i in 4:
			var bx: float = w_rc.end.x - 16.0 - float(i) * 6.5
			_draw_layer.draw_rect(Rect2(bx, w_rc.end.y - 21, 3.0, 11.0), Color(0.95, 0.97, 1.0, 0.75))
	else:
		_draw_fist_icon(Vector2(w_rc.get_center().x, w_rc.position.y + w_rc.size.y * 0.40), w_rc.size.y * 0.28, Color(0.95, 0.90, 1.0, 0.95))
		_draw_layer.draw_string(font, Vector2(w_rc.position.x + 14, w_rc.end.y - 10), "КУЛАК", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.97, 0.98, 1.0, 0.96))
		_draw_layer.draw_string(font, Vector2(w_rc.end.x - 28, w_rc.end.y - 10), "∞", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.95, 0.97, 1.0, 0.85))

	# Плашка денег
	var m_rc := Rect2(rx - h * 0.285, ty + h * 0.258, h * 0.235, h * 0.056)
	_draw_round_rect(m_rc, 8.0, Color(0.11, 0.12, 0.18, 0.72), Color(1, 1, 1, 0.20), 1.2)
	var money_val: int = player.money if player != null else 0
	_draw_centered_text(font, m_rc.get_center() + Vector2(0, 5.5), "₽ " + _format_money(money_val), 17, Color(0.97, 0.99, 1.0, 0.98))

# ==================== ОТРИСОВКА КРУГОВОГО МЕНЮ ОРУЖИЯ 1в1 ====================
func _draw_weapon_wheel(font: Font, h: float) -> void:
	# Затемнение фона (GTA 6 slow-mo overlay)
	_draw_layer.draw_rect(Rect2(Vector2.ZERO, _vp_size), Color(0.05, 0.04, 0.10, 0.52))

	# Верхний заголовок «ВЫБОР ОРУЖИЯ» с линиями
	var title_y: float = _safe_rect.position.y + h * 0.075
	var title_cx: float = _safe_rect.position.x + _safe_rect.size.x * 0.5
	var title_fs: int = int(clampf(h * 0.040, 18.0, 32.0))
	_draw_centered_text(font, Vector2(title_cx, title_y), "ВЫБОР ОРУЖИЯ", title_fs, Color(0.98, 0.92, 1.0, 0.96))
	var tw: float = font.get_string_size("ВЫБОР ОРУЖИЯ", HORIZONTAL_ALIGNMENT_CENTER, -1, title_fs).x
	var line_y: float = title_y - float(title_fs) * 0.34
	var line_len: float = h * 0.165
	var lx_start: float = title_cx - tw * 0.5 - h * 0.025
	var rx_start: float = title_cx + tw * 0.5 + h * 0.025
	_draw_layer.draw_line(Vector2(lx_start - line_len, line_y), Vector2(lx_start - 6, line_y), Color(0.84, 0.52, 0.98, 0.55), 1.8, true)
	_draw_layer.draw_arc(Vector2(lx_start, line_y), 4.0, 0.0, TAU, 16, Color(0.92, 0.65, 1.0, 0.85), 1.5, true)
	_draw_layer.draw_line(Vector2(rx_start + 6, line_y), Vector2(rx_start + line_len, line_y), Color(0.84, 0.52, 0.98, 0.55), 1.8, true)
	_draw_layer.draw_arc(Vector2(rx_start, line_y), 4.0, 0.0, TAU, 16, Color(0.92, 0.65, 1.0, 0.85), 1.5, true)

	# 8 радиальных секторов
	var step_ang: float = TAU / 8.0
	var gap_ang: float = 0.026
	for i in 8:
		var slot: Dictionary = WHEEL_SLOTS[i]
		var unlocked: bool = bool(slot["unlocked"])
		var selected: bool = (i == _wheel_selected_idx)
		var a0: float = -PI * 0.5 + float(i) * step_ang - step_ang * 0.5 + gap_ang
		var a1: float = -PI * 0.5 + float(i) * step_ang + step_ang * 0.5 - gap_ang
		var mid_ang: float = (a0 + a1) * 0.5
		var r_in: float = _wheel_r_inner + (2.0 if selected else 0.0)
		var r_out: float = _wheel_r_outer + (10.0 if selected else 0.0)

		var fill_col: Color
		var border_col: Color
		var border_w: float
		if selected:
			fill_col = Color(0.55, 0.16, 0.28, 0.72) if unlocked else Color(0.24, 0.20, 0.30, 0.72)
			border_col = Color(1.0, 0.56, 0.58, 0.98) if unlocked else Color(0.82, 0.70, 0.92, 0.75)
			border_w = 3.0
			# Внешнее свечение выбранного сектора
			_draw_annular_sector(_wheel_center, r_in - 3.0, r_out + 5.0, a0, a1, Color(1.0, 0.42, 0.54, 0.18), Color(1.0, 0.46, 0.58, 0.35), 4.0)
		elif unlocked:
			fill_col = Color(0.14, 0.14, 0.22, 0.68)
			border_col = Color(0.76, 0.74, 0.90, 0.46)
			border_w = 1.6
		else:
			fill_col = Color(0.10, 0.10, 0.16, 0.50)
			border_col = Color(0.62, 0.62, 0.74, 0.22)
			border_w = 1.2

		_draw_annular_sector(_wheel_center, r_in, r_out, a0, a1, fill_col, border_col, border_w)

		# Иконка и подпись сектора
		var r_mid: float = (r_in + r_out) * 0.5
		var ic_pos: Vector2 = _wheel_center + Vector2.from_angle(mid_ang) * (r_mid - h * 0.012)
		var lbl_pos: Vector2 = _wheel_center + Vector2.from_angle(mid_ang) * (r_mid + h * 0.048)
		if i == 0:
			ic_pos = _wheel_center + Vector2(0, -r_mid - h * 0.015)
			lbl_pos = _wheel_center + Vector2(0, -r_mid + h * 0.045)
		elif i == 4:
			ic_pos = _wheel_center + Vector2(0, r_mid - h * 0.025)
			lbl_pos = _wheel_center + Vector2(0, r_mid + h * 0.040)

		var icon_col: Color
		var txt_col: Color
		if selected and unlocked:
			icon_col = Color(1.0, 0.80, 0.78, 1.0)
			txt_col = Color(1.0, 0.96, 0.98, 0.98)
		elif unlocked:
			icon_col = Color(0.86, 0.74, 1.0, 0.92)
			txt_col = Color(0.95, 0.94, 0.99, 0.92)
		else:
			icon_col = Color(0.65, 0.64, 0.74, 0.28)
			txt_col = Color(0.75, 0.74, 0.82, 0.36)

		_draw_wheel_slot_icon(i, ic_pos, h * 0.045, icon_col)
		var slbl: String = String(slot["slot_label"])
		var sfs: int = int(clampf(h * 0.017, 10.0, 14.0))
		_draw_centered_text(font, lbl_pos, slbl, sfs, txt_col)
		if not unlocked:
			_draw_centered_text(font, lbl_pos + Vector2(0, float(sfs) + 1.0), "ПУСТО", maxi(8, sfs - 3), Color(0.85, 0.82, 0.90, 0.28))

	# Центральный диск «АРСЕНАЛ» со щитом и светящимся кольцом
	var r_hub: float = _wheel_r_inner * 0.84
	_draw_layer.draw_circle(_wheel_center, r_hub + 8.0, Color(0.96, 0.42, 0.62, 0.14))
	_draw_layer.draw_circle(_wheel_center, r_hub, Color(0.11, 0.09, 0.16, 0.78))
	_draw_layer.draw_arc(_wheel_center, r_hub, 0.0, TAU, 64, Color(1.0, 0.54, 0.60, 0.95), 3.0, true)
	_draw_layer.draw_arc(_wheel_center, r_hub - 6.0, 0.0, TAU, 56, Color(0.74, 0.48, 0.98, 0.42), 1.5, true)
	# 4 риски прицела на кольце
	for k in 4:
		var tick_ang: float = float(k) * PI * 0.5
		var td := Vector2.from_angle(tick_ang)
		_draw_layer.draw_line(_wheel_center + td * (r_hub - 12.0), _wheel_center + td * (r_hub + 12.0), Color(1.0, 0.62, 0.66, 0.92), 2.5, true)
	_draw_shield_icon(_wheel_center + Vector2(0, 2.0), r_hub * 0.52, Color(0.32, 0.24, 0.44, 0.45))
	var hub_fs: int = int(clampf(h * 0.032, 15.0, 26.0))
	_draw_centered_text(font, _wheel_center + Vector2(0, float(hub_fs) * 0.34), "АРСЕНАЛ", hub_fs, Color(0.98, 0.96, 1.0, 0.96))

	# Правая карточка характеристик оружия 1в1 как на фото
	_draw_wheel_info_card(font, h)

func _draw_wheel_info_card(font: Font, h: float) -> void:
	var rc := _wheel_card_rect
	_draw_round_rect(rc, 14.0, Color(0.11, 0.11, 0.17, 0.78), Color(1.0, 1.0, 1.0, 0.22), 1.4)

	var slot: Dictionary = WHEEL_SLOTS[_wheel_selected_idx]
	var unlocked: bool = bool(slot["unlocked"])
	var wid: String = String(slot["id"])
	var px: float = rc.position.x + rc.size.x * 0.09
	var py: float = rc.position.y + h * 0.062

	# Заголовок и подзаголовок
	_draw_layer.draw_string(font, Vector2(px, py), String(slot["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(clampf(h * 0.033, 16.0, 26.0)), Color(0.98, 0.98, 1.0, 0.98 if unlocked else 0.52))
	_draw_layer.draw_string(font, Vector2(px, py + h * 0.032), String(slot["subtitle"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(clampf(h * 0.019, 11.0, 15.0)), Color(0.84, 0.80, 0.92, 0.75))

	# ПАТРОНЫ
	var ammo_y: float = py + h * 0.078
	_draw_layer.draw_string(font, Vector2(px, ammo_y), "ПАТРОНЫ", HORIZONTAL_ALIGNMENT_LEFT, -1, int(clampf(h * 0.020, 11.0, 15.0)), Color(0.92, 0.92, 0.98, 0.82))
	var ammo_str: String = "—"
	if wid == "ak74" or wid == "pm":
		var mag: int = player.ammo_mag if player != null else 30
		var resv: int = player.ammo_reserve if player != null else 120
		ammo_str = "%d / %d" % [mag, resv]
	elif wid == "fist":
		ammo_str = "∞"
	var ammo_fs: int = int(clampf(h * 0.022, 12.0, 17.0))
	var ammo_w: float = font.get_string_size(ammo_str, HORIZONTAL_ALIGNMENT_LEFT, -1, ammo_fs).x
	_draw_layer.draw_string(font, Vector2(rc.end.x - rc.size.x * 0.09 - ammo_w, ammo_y), ammo_str, HORIZONTAL_ALIGNMENT_LEFT, -1, ammo_fs, Color(0.98, 0.98, 1.0, 0.96))

	# Разделительная линия
	_draw_layer.draw_line(Vector2(px, ammo_y + h * 0.018), Vector2(rc.end.x - rc.size.x * 0.09, ammo_y + h * 0.018), Color(1, 1, 1, 0.14), 1.2)

	# 3 сегментные шкалы характеристик: УРОН, СКОРОСТРЕЛЬНОСТЬ, ТОЧНОСТЬ
	var bar_total_w: float = rc.size.x * 0.82
	_draw_stat_bars(font, Vector2(px, ammo_y + h * 0.055), bar_total_w, h, "УРОН", float(slot["dmg"]))
	_draw_stat_bars(font, Vector2(px, ammo_y + h * 0.118), bar_total_w, h, "СКОРОСТРЕЛЬНОСТЬ", float(slot["rof"]))
	_draw_stat_bars(font, Vector2(px, ammo_y + h * 0.181), bar_total_w, h, "ТОЧНОСТЬ", float(slot["acc"]))

	# Кнопка ВЫБРАТЬ (кораллово-розовый градиент как на фото)
	var brc := _wheel_select_btn_rect
	if unlocked:
		_draw_round_rect(brc.grow(3.0), 12.0, Color(1.0, 0.44, 0.56, 0.25), Color(0, 0, 0, 0), 0.0)
		_draw_round_rect(brc, 10.0, Color(0.98, 0.48, 0.54, 0.96), Color(1.0, 0.78, 0.80, 0.78), 1.5)
		_draw_centered_text(font, brc.get_center() + Vector2(0, float(clampf(h * 0.022, 12.0, 17.0)) * 0.34), "ВЫБРАТЬ", int(clampf(h * 0.022, 12.0, 17.0)), Color(1, 1, 1, 0.98))
	else:
		_draw_round_rect(brc, 10.0, Color(0.22, 0.20, 0.28, 0.72), Color(1, 1, 1, 0.18), 1.2)
		_draw_centered_text(font, brc.get_center() + Vector2(0, float(clampf(h * 0.022, 12.0, 17.0)) * 0.34), "ПУСТО", int(clampf(h * 0.020, 11.0, 15.0)), Color(0.82, 0.80, 0.88, 0.55))

func _draw_stat_bars(font: Font, origin: Vector2, total_w: float, h: float, label: String, val: float) -> void:
	_draw_layer.draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(clampf(h * 0.017, 10.0, 13.0)), Color(0.92, 0.92, 0.98, 0.88))
	var segs: int = 6
	var gap: float = 5.0
	var seg_w: float = (total_w - gap * float(segs - 1)) / float(segs)
	var seg_h: float = clampf(h * 0.013, 6.0, 10.0)
	var sy: float = origin.y + h * 0.014
	for i in segs:
		var sx: float = origin.x + float(i) * (seg_w + gap)
		var fill_frac: float = clampf(val - float(i), 0.0, 1.0)
		_draw_round_rect(Rect2(sx, sy, seg_w, seg_h), 3.0, Color(0.18, 0.18, 0.26, 0.75), Color(0, 0, 0, 0), 0.0)
		if fill_frac > 0.01:
			var t: float = float(i) / float(segs - 1)
			var col := Color(0.58, 0.38, 0.94, 0.95).lerp(Color(1.0, 0.56, 0.44, 0.98), t)
			_draw_round_rect(Rect2(sx, sy, seg_w * fill_frac, seg_h), 3.0, col, Color(0, 0, 0, 0), 0.0)

func _draw_annular_sector(center: Vector2, r_in: float, r_out: float, a0: float, a1: float, fill_col: Color, border_col: Color, bw: float) -> void:
	var steps: int = 18
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var a: float = lerpf(a0, a1, t)
		pts.append(center + Vector2.from_angle(a) * r_out)
	for i in range(steps, -1, -1):
		var t: float = float(i) / float(steps)
		var a: float = lerpf(a0, a1, t)
		pts.append(center + Vector2.from_angle(a) * r_in)
	_draw_layer.draw_colored_polygon(pts, fill_col)
	if bw > 0.0:
		var loop_pts := pts.duplicate()
		loop_pts.append(pts[0])
		_draw_layer.draw_polyline(loop_pts, border_col, bw, true)

func _draw_wheel_slot_icon(slot_idx: int, c: Vector2, s: float, col: Color) -> void:
	if slot_idx == 6:
		_draw_pistol(c, s, col)
		return
	match slot_idx:
		0: # АВТОМАТ (AK-74M)
			_draw_ak_silhouette(c + Vector2(-s * 1.45, -s * 0.35), s * 2.9, col)
		1: # ВИНТОВКА (пустой слот)
			_draw_layer.draw_line(c + Vector2(-s * 1.15, 0), c + Vector2(s * 1.15, 0), col, 3.0, true)
			_draw_layer.draw_rect(Rect2(c.x - s * 0.35, c.y - s * 0.28, s * 0.55, s * 0.16), col)
		2: # МЕТАТЕЛЬНОЕ (пустой слот)
			_draw_layer.draw_circle(c + Vector2(s * 0.22, s * 0.15), s * 0.34, Color(0, 0, 0, 0))
			_draw_layer.draw_arc(c + Vector2(s * 0.22, s * 0.15), s * 0.32, 0.0, TAU, 16, col, 2.2, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.38, s * 0.42), c + Vector2(-s * 0.12, -s * 0.36), col, 2.6, true)
		3: # ДРОБОВИК (пустой слот)
			_draw_layer.draw_line(c + Vector2(-s * 1.10, s * 0.12), c + Vector2(s * 1.10, -s * 0.06), col, 3.2, true)
			_draw_layer.draw_rect(Rect2(c.x - s * 0.15, c.y + s * 0.02, s * 0.42, s * 0.14), col)
		4: # КУЛАК
			_draw_fist_icon(c, s * 0.72, col)
		5: # БИТА / ЛОМ (пустой слот)
			_draw_layer.draw_line(c + Vector2(-s * 0.55, s * 0.55), c + Vector2(s * 0.12, -s * 0.55), col, 3.8, true)
			_draw_layer.draw_line(c + Vector2(s * 0.18, s * 0.52), c + Vector2(s * 0.58, -s * 0.45), col, 2.2, true)
		6: # ПИСТОЛЕТ (пустой слот)
			_draw_layer.draw_rect(Rect2(c.x - s * 0.55, c.y - s * 0.26, s * 1.10, s * 0.26), col)
			_draw_layer.draw_line(c + Vector2(-s * 0.38, 0), c + Vector2(-s * 0.50, s * 0.50), col, 4.5, true)
		7: # ПП (пустой слот)
			_draw_layer.draw_rect(Rect2(c.x - s * 0.65, c.y - s * 0.24, s * 1.15, s * 0.30), col)
			_draw_layer.draw_line(c + Vector2(-s * 0.20, 0), c + Vector2(-s * 0.20, s * 0.55), col, 4.0, true)

func _draw_fist_icon(c: Vector2, s: float, col: Color) -> void:
	_draw_round_rect(Rect2(c.x - s * 0.48, c.y - s * 0.18, s * 0.96, s * 0.80), 6.0, col, Color(0, 0, 0, 0), 0.0)
	for k in 4:
		var kx: float = c.x - s * 0.34 + float(k) * s * 0.225
		_draw_layer.draw_circle(Vector2(kx, c.y - s * 0.26), s * 0.13, col)
	_draw_layer.draw_line(c + Vector2(-s * 0.52, s * 0.18), c + Vector2(s * 0.02, -s * 0.02), Color(0.14, 0.12, 0.22, 0.55), 2.0, true)

func _draw_joystick(h: float) -> void:
	var c := _stick_center
	var r := _stick_radius
	_draw_layer.draw_circle(c, r, Color(0.10, 0.12, 0.16, 0.28))
	_draw_layer.draw_arc(c, r, 0.0, TAU, 56, Color(0.95, 0.97, 1.0, 0.55), 2.2, true)
	_draw_layer.draw_arc(c, r * 0.70, 0.0, TAU, 48, Color(0.95, 0.97, 1.0, 0.20), 1.2, true)

	# 4 стрелочки направлений
	var arr_col := Color(0.96, 0.98, 1.0, 0.72)
	var off := r * 0.80
	_draw_chevron(c + Vector2(0, -off), -PI * 0.5, 6.0, arr_col)
	_draw_chevron(c + Vector2(0, off), PI * 0.5, 6.0, arr_col)
	_draw_chevron(c + Vector2(-off, 0), PI, 6.0, arr_col)
	_draw_chevron(c + Vector2(off, 0), 0.0, 6.0, arr_col)

	# Ручка стика
	_draw_layer.draw_circle(_stick_pos, r * 0.34, Color(0.88, 0.92, 0.98, 0.36 if _stick_touch_id == -1 else 0.56))
	_draw_layer.draw_arc(_stick_pos, r * 0.34, 0.0, TAU, 36, Color(1, 1, 1, 0.78), 2.0, true)

func _draw_all_buttons(font: Font, h: float) -> void:
	for i in _buttons.size():
		if i < 3:
			continue # top_phone, pause и weapon_card уже отрисованы
		var btn: Dictionary = _buttons[i]
		var bid: String = String(btn["id"])
		var pressed: bool = _is_pressed(bid)
		var label: String = String(btn.get("label", ""))

		if String(btn["shape"]) == "circle":
			var c: Vector2 = btn["center"]
			var r: float = float(btn["radius"])
			if bid == "fire":
				var ring_col := Color(1.0, 0.44, 0.42, 0.95)
				if _fire_flash > 0.0 or pressed:
					_draw_layer.draw_circle(c, r + 6.0, Color(1.0, 0.35, 0.32, 0.32))
				_draw_layer.draw_circle(c, r, Color(0.28, 0.10, 0.12, 0.62 if pressed else 0.46))
				_draw_layer.draw_arc(c, r, 0.0, TAU, 56, ring_col, 4.0, true)
				_draw_layer.draw_arc(c, r - 6.0, 0.0, TAU, 48, Color(1.0, 0.75, 0.70, 0.42), 1.5, true)
				_draw_fire_icon(c, r * 0.46, Color(1.0, 0.92, 0.90, 0.98))
			else:
				var active: bool = (
					(bid == "crouch" and player != null and player.is_crouching)
					or (bid == "walk" and player != null and player.walk_locked)
					or (bid == "sprint" and player != null and player.gait_mode == Player.GaitMode.SPRINT)
					or (bid == "aim" and player != null and player.is_aiming)
					or (bid == "cover" and player != null and player.is_in_cover)
				)
				var bg := Color(0.26, 0.22, 0.36, 0.72) if (pressed or active) else Color(0.11, 0.12, 0.18, 0.56)
				var rim := Color(1.0, 0.66, 0.38, 0.95) if active else Color(0.95, 0.97, 1.0, 0.68 if pressed else 0.48)
				_draw_layer.draw_circle(c, r, bg)
				_draw_layer.draw_arc(c, r, 0.0, TAU, 40, rim, 2.2, true)
				_draw_button_icon(bid, c, r * 0.44, Color(0.97, 0.98, 1.0, 0.95))

			if label != "":
				_draw_centered_text(font, c + Vector2(0, r + 14.0), label, 11, Color(0.98, 0.99, 1.0, 0.92))
		else:
			var rc: Rect2 = btn["rect"]
			if bid == "freelook":
				var active_fl: bool = (camera_rig != null and camera_rig.is_free_look)
				var bg := Color(0.22, 0.28, 0.38, 0.78) if (pressed or active_fl) else Color(0.10, 0.12, 0.18, 0.64)
				var rim := Color(0.26, 0.90, 0.96, 0.95) if active_fl else Color(1, 1, 1, 0.38)
				_draw_round_rect(rc, 9.0, bg, rim, 1.5)
				_draw_centered_text(font, rc.get_center() + Vector2(8, 4.5), "ОСМОТРЕТЬСЯ", 12, Color(0.96, 0.98, 1.0, 0.95))
				_draw_layer.draw_arc(rc.position + Vector2(22, rc.size.y * 0.5), 7.0, 0.0, TAU, 16, Color(0.96, 0.98, 1.0, 0.85), 1.5, true)
				# Индикаторная полоска снизу как на фото
				_draw_round_rect(Rect2(rc.get_center().x - 28, rc.end.y + 6, 26, 4), 2.0, Color(1, 1, 1, 0.85), Color(0, 0, 0, 0), 0.0)
				_draw_round_rect(Rect2(rc.get_center().x + 4, rc.end.y + 6, 26, 4), 2.0, Color(1, 1, 1, 0.28), Color(0, 0, 0, 0), 0.0)
			elif bid == "medkit":
				_draw_round_rect(rc, 8.0, Color(0.11, 0.12, 0.18, 0.64 if not pressed else 0.86), Color(1, 1, 1, 0.42), 1.4)
				var mc := rc.get_center()
				_draw_layer.draw_rect(Rect2(mc.x - 9, mc.y - 6, 18, 13), Color(0.95, 0.97, 1.0, 0.92))
				_draw_layer.draw_rect(Rect2(mc.x - 2, mc.y - 4, 4, 9), Color(0.14, 0.15, 0.20, 1.0))
				_draw_layer.draw_rect(Rect2(mc.x - 4.5, mc.y - 1.5, 9, 4), Color(0.14, 0.15, 0.20, 1.0))
				_draw_centered_text(font, Vector2(rc.end.x + 8, mc.y + 5), "+", 15, Color(1, 1, 1, 0.9))
			elif bid == "armor":
				_draw_round_rect(rc, 8.0, Color(0.11, 0.12, 0.18, 0.64 if not pressed else 0.86), Color(1, 1, 1, 0.42), 1.4)
				_draw_shield_icon(rc.get_center(), 10.0, Color(0.92, 0.96, 1.0, 0.92))

func _draw_button_icon(bid: String, c: Vector2, s: float, col: Color) -> void:
	match bid:
		"sprint":
			_draw_layer.draw_circle(c + Vector2(s * 0.22, -s * 0.52), s * 0.20, col)
			_draw_layer.draw_line(c + Vector2(s * 0.10, -s * 0.26), c + Vector2(-s * 0.10, s * 0.22), col, 2.5, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.10, s * 0.22), c + Vector2(s * 0.34, s * 0.62), col, 2.3, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.10, s * 0.22), c + Vector2(-s * 0.46, s * 0.54), col, 2.3, true)
			_draw_layer.draw_line(c + Vector2(s * 0.05, -s * 0.12), c + Vector2(s * 0.45, -s * 0.05), col, 2.2, true)
			_draw_layer.draw_line(c + Vector2(s * 0.05, -s * 0.12), c + Vector2(-s * 0.36, -s * 0.28), col, 2.2, true)
		"jump":
			_draw_layer.draw_circle(c + Vector2(0, -s * 0.56), s * 0.18, col)
			_draw_layer.draw_line(c + Vector2(0, -s * 0.32), c + Vector2(0, s * 0.14), col, 2.5, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.46, -s * 0.38), c + Vector2(0, -s * 0.22), col, 2.2, true)
			_draw_layer.draw_line(c + Vector2(s * 0.46, -s * 0.38), c + Vector2(0, -s * 0.22), col, 2.2, true)
			_draw_layer.draw_line(c + Vector2(0, s * 0.14), c + Vector2(-s * 0.38, s * 0.54), col, 2.3, true)
			_draw_layer.draw_line(c + Vector2(0, s * 0.14), c + Vector2(s * 0.38, s * 0.58), col, 2.3, true)
		"walk":
			_draw_layer.draw_circle(c + Vector2(0, -s * 0.56), s * 0.18, col)
			_draw_layer.draw_line(c + Vector2(0, -s * 0.32), c + Vector2(0, s * 0.14), col, 2.5, true)
			_draw_layer.draw_line(c + Vector2(0, s * 0.14), c + Vector2(-s * 0.26, s * 0.62), col, 2.3, true)
			_draw_layer.draw_line(c + Vector2(0, s * 0.14), c + Vector2(s * 0.28, s * 0.62), col, 2.3, true)
		"crouch":
			_draw_layer.draw_circle(c + Vector2(s * 0.12, -s * 0.44), s * 0.18, col)
			_draw_layer.draw_line(c + Vector2(s * 0.08, -s * 0.20), c + Vector2(-s * 0.22, s * 0.20), col, 2.5, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.22, s * 0.20), c + Vector2(s * 0.24, s * 0.26), col, 2.3, true)
			_draw_layer.draw_line(c + Vector2(s * 0.24, s * 0.26), c + Vector2(s * 0.24, s * 0.60), col, 2.3, true)
		"aim":
			_draw_layer.draw_arc(c, s * 0.56, 0.0, TAU, 28, col, 2.2, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.78, 0), c + Vector2(s * 0.78, 0), col, 1.8, true)
			_draw_layer.draw_line(c + Vector2(0, -s * 0.78), c + Vector2(0, s * 0.78), col, 1.8, true)
		"reload":
			_draw_layer.draw_arc(c, s * 0.58, 0.3, PI * 1.15, 20, col, 2.4, true)
			_draw_layer.draw_arc(c, s * 0.58, PI + 0.3, TAU - 0.1, 20, col, 2.4, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.16, s * 0.24), c + Vector2(s * 0.20, -s * 0.22), col, 3.0, true)
		"car":
			_draw_round_rect(Rect2(c.x - s * 0.55, c.y - s * 0.22, s * 1.10, s * 0.62), 4.0, Color(0, 0, 0, 0), col, 2.2)
			_draw_layer.draw_line(c + Vector2(-s * 0.36, -s * 0.22), c + Vector2(-s * 0.18, -s * 0.55), col, 2.2, true)
			_draw_layer.draw_line(c + Vector2(-s * 0.18, -s * 0.55), c + Vector2(s * 0.32, -s * 0.55), col, 2.2, true)
		"melee":
			_draw_layer.draw_rect(Rect2(c.x - s * 0.28, c.y - s * 0.15, s * 0.56, s * 0.60), col)
			for k in 3:
				var kx: float = c.x - s * 0.22 + float(k) * s * 0.22
				_draw_layer.draw_line(Vector2(kx, c.y - s * 0.24), Vector2(kx, c.y - s * 0.58), col, 2.2, true)
		"cover":
			_draw_layer.draw_rect(Rect2(c.x - s * 0.45, c.y - s * 0.52, s * 0.22, s * 1.05), col)
			_draw_layer.draw_circle(c + Vector2(s * 0.16, -s * 0.34), s * 0.18, col)
			_draw_layer.draw_line(c + Vector2(s * 0.16, -s * 0.12), c + Vector2(s * 0.16, s * 0.45), col, 2.5, true)
		"phone":
			_draw_phone_icon(c, s * 0.58, col)

func _draw_fire_icon(c: Vector2, s: float, col: Color) -> void:
	_draw_layer.draw_arc(c, s * 0.72, 0.0, TAU, 32, col, 2.6, true)
	_draw_layer.draw_line(c + Vector2(-s * 0.96, 0), c + Vector2(-s * 0.52, 0), col, 2.5, true)
	_draw_layer.draw_line(c + Vector2(s * 0.52, 0), c + Vector2(s * 0.96, 0), col, 2.5, true)
	_draw_layer.draw_line(c + Vector2(0, -s * 0.96), c + Vector2(0, -s * 0.52), col, 2.5, true)
	_draw_layer.draw_line(c + Vector2(0, s * 0.52), c + Vector2(0, s * 0.96), col, 2.5, true)
	_draw_layer.draw_line(c + Vector2(-s * 0.26, s * 0.30), c + Vector2(s * 0.28, -s * 0.32), col, 4.5, true)

func _draw_crosshair() -> void:
	var c := _vp_size * 0.5
	var col := Color(1, 1, 1, 0.92)
	_draw_layer.draw_circle(c, 2.2, col)
	_draw_layer.draw_line(c + Vector2(-12, 0), c + Vector2(-5, 0), col, 1.8, true)
	_draw_layer.draw_line(c + Vector2(5, 0), c + Vector2(12, 0), col, 1.8, true)
	_draw_layer.draw_line(c + Vector2(0, -12), c + Vector2(0, -5), col, 1.8, true)
	_draw_layer.draw_line(c + Vector2(0, 5), c + Vector2(0, 12), col, 1.8, true)

func _draw_wasted_overlay(font: Font, h: float) -> void:
	_draw_layer.draw_rect(Rect2(Vector2.ZERO, _vp_size), Color(0.18, 0.02, 0.04, 0.62))
	var c := _vp_size * 0.5
	_draw_centered_text(font, c + Vector2(0, -10), "ПОТРАЧЕНО", int(clampf(h * 0.09, 32.0, 64.0)), Color(1.0, 0.24, 0.28, 0.98))
	_draw_centered_text(font, c + Vector2(0, h * 0.07), "НАЖМИТЕ ЧТОБЫ ВОЗРОДИТЬСЯ", int(clampf(h * 0.028, 14.0, 22.0)), Color(1.0, 1.0, 1.0, 0.88))

func _draw_toast(font: Font, h: float) -> void:
	var cx: float = _safe_rect.position.x + _safe_rect.size.x * 0.5
	var cy: float = _safe_rect.end.y - h * 0.175
	var rc := Rect2(cx - 140, cy - 18, 280, 36)
	var a: float = clampf(_toast_timer, 0.0, 1.0)
	_draw_round_rect(rc, 9.0, Color(0.08, 0.09, 0.14, 0.85 * a), Color(0.26, 0.90, 0.96, 0.65 * a), 1.3)
	_draw_centered_text(font, rc.get_center() + Vector2(0, 4.5), _toast_text, 13, Color(1, 1, 1, 0.96 * a))

func _ensure_minimap_scene_cache() -> void:
	if _minimap_city_checked:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var custom_city: Node = scene_root.find_child("CustomCity", true, false)
	_minimap_city_checked = true
	if custom_city != null:
		_minimap_is_city = true
		_minimap_buildings.clear()
		_collect_city_building_rects(custom_city)
	else:
		_minimap_is_city = false

func _collect_city_building_rects(node: Node) -> void:
	var nname: String = node.name.to_lower()
	if "stoplight" in nname:
		return
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var local_aabb: AABB = mi.mesh.get_aabb()
		if local_aabb.size.y > 200.0 and local_aabb.size.x > 150.0 and local_aabb.size.z > 150.0:
			var gt: Transform3D = mi.global_transform
			var min_x: float = INF
			var max_x: float = -INF
			var min_z: float = INF
			var max_z: float = -INF
			for cx in [local_aabb.position.x, local_aabb.end.x]:
				for cy in [local_aabb.position.y, local_aabb.end.y]:
					for cz in [local_aabb.position.z, local_aabb.end.z]:
						var wp: Vector3 = gt * Vector3(cx, cy, cz)
						min_x = minf(min_x, wp.x)
						max_x = maxf(max_x, wp.x)
						min_z = minf(min_z, wp.z)
						max_z = maxf(max_z, wp.z)
			if max_x > min_x and max_z > min_z:
				_minimap_buildings.append(Rect2(min_x, min_z, max_x - min_x, max_z - min_z))
				if _minimap_buildings.size() >= 180:
					return
	for ch in node.get_children():
		_collect_city_building_rects(ch)

# ==================== ВСПОМОГАТЕЛЬНАЯ ВЕКТОРНАЯ ГРАФИКА ====================
func _world_to_minimap(wp: Vector3, player_pos: Vector3, yaw: float, sc: float, mc: Vector2, max_r: float) -> Vector2:
	var dx: float = wp.x - player_pos.x
	var dz: float = wp.z - player_pos.z
	var cs: float = cos(-yaw)
	var sn: float = sin(-yaw)
	var rx: float = (dx * cs - dz * sn) * sc
	var rz: float = (dx * sn + dz * cs) * sc
	var v := Vector2(rx, rz)
	if v.length() > max_r:
		v = v.normalized() * max_r
	return mc + v

func _draw_map_rect_world(mc: Vector2, r: float, ppos: Vector3, yaw: float, sc: float, rect_xz: Rect2, col: Color) -> void:
	var pts := PackedVector2Array([
		_world_to_minimap(Vector3(rect_xz.position.x, 0, rect_xz.position.y), ppos, yaw, sc, mc, r * 0.92),
		_world_to_minimap(Vector3(rect_xz.end.x, 0, rect_xz.position.y), ppos, yaw, sc, mc, r * 0.92),
		_world_to_minimap(Vector3(rect_xz.end.x, 0, rect_xz.end.y), ppos, yaw, sc, mc, r * 0.92),
		_world_to_minimap(Vector3(rect_xz.position.x, 0, rect_xz.end.y), ppos, yaw, sc, mc, r * 0.92),
	])
	if not Geometry2D.triangulate_polygon(pts).is_empty():
		_draw_layer.draw_colored_polygon(pts, col)

func _draw_round_rect(rc: Rect2, rad: float, fill: Color, border: Color, bw: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(int(ceil(bw)))
	sb.set_corner_radius_all(int(rad))
	_draw_layer.draw_style_box(sb, rc)

func _draw_centered_text(font: Font, pos: Vector2, text: String, fs: int, col: Color) -> void:
	if font == null:
		return
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	_draw_layer.draw_string(font, Vector2(pos.x - tw * 0.5, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _draw_chevron(c: Vector2, ang: float, s: float, col: Color) -> void:
	var dir := Vector2.from_angle(ang)
	var nrm := Vector2(-dir.y, dir.x)
	_draw_layer.draw_line(c - dir * s + nrm * s * 0.7, c + dir * s * 0.4, col, 2.0, true)
	_draw_layer.draw_line(c - dir * s - nrm * s * 0.7, c + dir * s * 0.4, col, 2.0, true)

func _draw_heart_icon(c: Vector2, s: float, col: Color) -> void:
	_draw_layer.draw_circle(c + Vector2(-s * 0.35, -s * 0.2), s * 0.42, col)
	_draw_layer.draw_circle(c + Vector2(s * 0.35, -s * 0.2), s * 0.42, col)
	_draw_layer.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s * 0.72, -s * 0.05),
		c + Vector2(s * 0.72, -s * 0.05),
		c + Vector2(0, s * 0.85)
	]), col)

func _draw_shield_icon(c: Vector2, s: float, col: Color) -> void:
	_draw_layer.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -s * 0.9),
		c + Vector2(s * 0.78, -s * 0.55),
		c + Vector2(s * 0.62, s * 0.35),
		c + Vector2(0, s * 0.95),
		c + Vector2(-s * 0.62, s * 0.35),
		c + Vector2(-s * 0.78, -s * 0.55)
	]), col)

func _draw_star_icon(c: Vector2, r_out: float, filled: bool, col: Color) -> void:
	var pts := PackedVector2Array()
	var r_in := r_out * 0.44
	for i in 10:
		var ang := -PI * 0.5 + float(i) * PI * 0.2
		var rr := r_out if (i % 2 == 0) else r_in
		pts.append(c + Vector2.from_angle(ang) * rr)
	if filled:
		_draw_layer.draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		_draw_layer.draw_polyline(pts, Color(col.r, col.g, col.b, 0.72), 1.4, true)

func _draw_phone_icon(c: Vector2, s: float, col: Color) -> void:
	_draw_round_rect(Rect2(c.x - s * 0.58, c.y - s * 0.95, s * 1.16, s * 1.90), 3.0, Color(0, 0, 0, 0), col, 2.0)
	_draw_layer.draw_line(c + Vector2(-s * 0.22, s * 0.65), c + Vector2(s * 0.22, s * 0.65), col, 1.8, true)

func _draw_pistol(c: Vector2, s: float, col: Color) -> void:
	_draw_layer.draw_rect(Rect2(c.x - s * 0.8, c.y - s * 0.45, s * 1.6, s * 0.38), col)
	_draw_layer.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.75, -0.1) * s, c + Vector2(-0.2, -0.1) * s, c + Vector2(-0.45, 0.8) * s, c + Vector2(-0.95, 0.8) * s]), col)

# слоты оружия зависят от того, что есть у игрока
func _sync_wheel() -> void:
	if player == null:
		return
	WHEEL_SLOTS[0]["unlocked"] = player.has_ak
	var pm: bool = SettingsManager.owns_pm
	WHEEL_SLOTS[6].merge({"id": "pm" if pm else "", "title": "ПМ МАКАРОВА" if pm else "ПУСТОЙ СЛОТ", "unlocked": pm, "dmg": 3.0, "rof": 2.5, "acc": 3.5}, true)

func _draw_ak_silhouette(origin: Vector2, w: float, col: Color = Color(0.95, 0.97, 1.0, 0.92)) -> void:
	if _ak74_icon_tex != null:
		var icon_h: float = w * (46.0 / 176.0)
		_draw_layer.draw_texture_rect(_ak74_icon_tex, Rect2(origin.x, origin.y - icon_h * 0.12, w, icon_h), false, col)
		return
	_draw_layer.draw_rect(Rect2(origin.x, origin.y + 4, w * 0.18, 9), col)
	_draw_layer.draw_rect(Rect2(origin.x + w * 0.18, origin.y + 3, w * 0.36, 8), col)
	_draw_layer.draw_rect(Rect2(origin.x + w * 0.54, origin.y + 5, w * 0.42, 4), col)
	_draw_layer.draw_line(origin + Vector2(w * 0.35, 11), origin + Vector2(w * 0.40, 25), col, 5.0, true)
	_draw_layer.draw_line(origin + Vector2(w * 0.24, 11), origin + Vector2(w * 0.21, 21), col, 4.0, true)

func _format_money(val: int) -> String:
	var s := str(val)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out

# ==================== МЕНЮ ПАУЗЫ ====================
func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.visible = false
	_pause_overlay.color = Color(0.04, 0.05, 0.09, 0.72)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_pause_overlay)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -160
	panel.offset_right = 160
	panel.offset_top = -125
	panel.offset_bottom = 125
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.18, 0.94)
	sb.border_color = Color(0.95, 0.46, 0.76, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", sb)
	_pause_overlay.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	col.add_child(title)

	var btn_resume := Button.new()
	btn_resume.text = "ПРОДОЛЖИТЬ"
	btn_resume.custom_minimum_size = Vector2(0, 44)
	btn_resume.pressed.connect(func(): _toggle_pause(false))
	col.add_child(btn_resume)

	var btn_settings := Button.new()
	btn_settings.text = "НАСТРОЙКИ"
	btn_settings.custom_minimum_size = Vector2(0, 44)
	btn_settings.pressed.connect(func():
		Engine.time_scale = 1.0
		AudioManager.play_ui_apply()
		get_tree().change_scene_to_file(SETTINGS_SCENE)
	)
	col.add_child(btn_settings)

	var btn_menu := Button.new()
	btn_menu.text = "В ГЛАВНОЕ МЕНЮ"
	btn_menu.custom_minimum_size = Vector2(0, 44)
	btn_menu.pressed.connect(func():
		Engine.time_scale = 1.0
		AudioManager.play_ui_back()
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	)
	col.add_child(btn_menu)

func _toggle_pause(open: bool) -> void:
	_pause_open = open
	if player != null and player.vehicle is RaptorVehicle:
		player.vehicle._reset_controls()
		if open: player.vehicle.set_meta("menu_block",true)
		else: player.vehicle.remove_meta("menu_block")
	_pause_overlay.visible = open
	if _wheel_open and open:
		_wheel_open = false
	Engine.time_scale = 1.0
	_reset_all_touches()
	if open:
		AudioManager.play_ui_back(-2.0, 1.05)
	else:
		AudioManager.play_ui_apply(-2.0, 1.05)

func _load_camera_cfg() -> void:
	if camera_rig == null or player == null:
		return
	var cfg := ConfigFile.new()
	if cfg.load(CAMERA_CFG_PATH) != OK:
		return
	camera_rig.sensitivity_x = float(cfg.get_value("camera", "sens_x", 1.0))
	camera_rig.sensitivity_y = float(cfg.get_value("camera", "sens_y", 1.0))
	camera_rig.invert_y = bool(cfg.get_value("camera", "invert_y", false))

var _death_t: float = 0.0
var _fade_t: float = 0.0

func _physics_process(delta: float) -> void:
	_death_t = _death_t + delta if player != null and player.is_dead else 0.0
	_fade_t = maxf(0.0, _fade_t - delta * 0.8)

func _draw_death(font: Font) -> void:
	var size: Vector2 = _draw_layer.size
	var c: Vector2 = size * 0.5
	var k := clampf(_death_t / 1.2, 0.0, 1.0)
	_draw_layer.draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.0, 0.02, 0.72 * k))
	var band := 90.0 * k
	_draw_layer.draw_rect(Rect2(0, c.y - band * 0.5, size.x, band), Color(0, 0, 0, 0.6 * k))
	var a := clampf((_death_t - 0.6) * 2.0, 0.0, 1.0)
	if a > 0.0:
		_draw_centered_text(font, c + Vector2(0, 18), "ПОТРАЧЕНО", int(52 + 22 * (1.0 - a)), Color(0.95, 0.22, 0.30, a))
	if _death_t > 2.0:
		var pulse := 0.6 + 0.4 * sin(_death_t * 4.0)
		_draw_centered_text(font, c + Vector2(0, 90), "Коснитесь, чтобы возродиться", 18, Color(1, 1, 1, pulse))

func _draw_hit_fx(font: Font) -> void:
	var size: Vector2 = _draw_layer.size
	var c: Vector2 = size * 0.5
	if player.hit_time > 0.0 or player.kill_time > 0.55:
		var col := Color(1.0, 0.2, 0.2) if player.kill_time > 0.55 else Color.WHITE
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_draw_layer.draw_line(c + d * 7.0, c + d * 17.0, col, 3.0, true)
	if player.kill_time > 0.0:
		var a: float = minf(1.0, player.kill_time * 2.0)
		_draw_centered_text(font, c + Vector2(0, 52 - (0.9 - player.kill_time) * 20.0), "УСТРАНЁН  +" + _format_money(player.kill_reward) + " ₽", 18, Color(1.0, 0.85, 0.35, a))
		_draw_layer.draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.1, 0.2, maxf(0.0, player.kill_time - 0.7)))
	if _fade_t > 0.0:
		_draw_layer.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, _fade_t))
