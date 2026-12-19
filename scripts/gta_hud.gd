extends CanvasLayer

signal sleep_requested()

@export var player_path: NodePath
@onready var player: Node = get_node_or_null(player_path)
var _bound_hit_cb: Callable
var _bound_ammo_cb: Callable

@onready var joy_zone: Control = $JoyZone
@onready var joy_bg: Control = $JoyZone/JoyBG
@onready var joy_knob: Control = $JoyZone/JoyBG/JoyKnob
@onready var btn_sprint: Button = $BtnSprint

var btn_menu: Button = null
var btn_crouch: Button = null
var btn_jump: Button = null
var btn_sit: Button = null
var btn_sleep: Button = null
var btn_attack: Button = null
var btn_aim: Button = null
var btn_reload: Button = null
var btn_wheel: Button = null
var btn_door: Button = null

var weapon_wheel: Control = null
var minimap: Control = null
var cash_lbl: Label = null
var cash_delta_lbl: Label = null
var clock_lbl: Label = null
var weapon_lbl: Label = null
var crosshair: Control = null
var sleep_fade: ColorRect = null

var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
var _mouse_mode := 0
var _saw_screen_touch := false
var _sleeping := false
var _hit_flash := 0.0

const JOY_RADIUS := 56.0
const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)
const LivingMinimapScript = preload("res://scripts/gta_minimap.gd")
const WeaponWheelScript = preload("res://scripts/gta_weapon_wheel.gd")

func _ready() -> void:
	GameSettings.set_stage("HUD:1_joy")
	if joy_zone:
		joy_zone.offset_left = 244.0
		joy_zone.offset_right = 410.0
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5
	GameSettings.set_stage("HUD:2_sprint")
	_style_sprint_btn()
	GameSettings.set_stage("HUD:3_minimap")
	_add_minimap()
	GameSettings.set_stage("HUD:6_crosshair")
	_add_crosshair()
	GameSettings.set_stage("HUD:7_buttons")
	_add_gta_action_buttons()
	GameSettings.set_stage("HUD:8_top_right")
	_add_top_right_hud()
	GameSettings.set_stage("HUD:9_wheel")
	_add_weapon_wheel()
	GameSettings.set_stage("HUD:10_sleep")
	_add_sleep_overlay()
	GameSettings.set_stage("HUD:11_banner")
	_show_area_banner("NEW YORK CRIMES", "АПАРТАМЕНТЫ • NYC")

	GameSettings.money_changed.connect(_on_money_changed)
	_bound_hit_cb = func(): _hit_flash = 0.16
	_bound_ammo_cb = Callable(self, "_on_ammo_updated")
	_bind_player_signals(player)
	GameSettings.set_stage("HUD:_ready_done")

func _bind_player_signals(p: Node) -> void:
	if p == null:
		return
	if p.has_signal("combat_hit") and not p.combat_hit.is_connected(_bound_hit_cb):
		p.combat_hit.connect(_bound_hit_cb)
	if p.has_signal("ammo_updated") and not p.ammo_updated.is_connected(_bound_ammo_cb):
		p.ammo_updated.connect(_bound_ammo_cb)

func _unbind_player_signals(p: Node) -> void:
	if p == null:
		return
	if p.has_signal("combat_hit") and p.combat_hit.is_connected(_bound_hit_cb):
		p.combat_hit.disconnect(_bound_hit_cb)
	if p.has_signal("ammo_updated") and p.ammo_updated.is_connected(_bound_ammo_cb):
		p.ammo_updated.disconnect(_bound_ammo_cb)

func set_active_player(new_player: Node) -> void:
	if new_player == null or new_player == player:
		return
	_reset_touch_state()
	_unbind_player_signals(player)
	player = new_player
	_bind_player_signals(player)
	var wid_v = player.get("weapon_id")
	var wid: int = int(wid_v) if wid_v != null else 0
	var mag: int = 0
	var res: int = 0
	if wid == 1:
		var m1 = player.get("ammo_mag")
		var r1 = player.get("ammo_reserve")
		mag = int(m1) if m1 != null else 0
		res = int(r1) if r1 != null else 0
	elif wid == 2:
		var m2 = player.get("pistol_mag")
		var r2 = player.get("pistol_reserve")
		mag = int(m2) if m2 != null else 0
		res = int(r2) if r2 != null else 0
	_on_ammo_updated(mag, res, wid)
	if btn_aim:
		_apply_btn_active(btn_aim, bool(player.get("is_aiming")), GTA_BLUE)
	if btn_crouch:
		_apply_btn_active(btn_crouch, bool(player.get("is_crouching")), GTA_BLUE)
	if btn_sprint:
		_apply_btn_active(btn_sprint, bool(player.get("is_sprinting")), Color(0.95, 0.78, 0.22))

func _make_gta_btn_style(bg: Color, border: Color, radius: int = 28) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = border
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb

func _style_sprint_btn() -> void:
	if not btn_sprint:
		return
	btn_sprint.focus_mode = Control.FOCUS_NONE
	btn_sprint.text = "БЕГ"
	btn_sprint.offset_left = -278.0
	btn_sprint.offset_top = -90.0
	btn_sprint.offset_right = -212.0
	btn_sprint.offset_bottom = -24.0
	btn_sprint.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_sprint, false)
	_attach_icon(btn_sprint, "sprint")

func _apply_btn_active(btn: Button, active: bool, accent: Color = GTA_BLUE) -> void:
	var bg := Color(accent.r, accent.g, accent.b, 0.38) if active else Color(0.04, 0.05, 0.08, 0.56)
	var bd := Color(1.0, 1.0, 1.0, 1.0) if active else Color(0.95, 0.96, 1.0, 0.88)
	var st := _make_gta_btn_style(bg, bd, 48)
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st)
	btn.add_theme_stylebox_override("pressed", _make_gta_btn_style(Color(1, 1, 1, 0.36), Color.WHITE, 48))
	btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0, 0.98))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))

var _attack_wid := 0
func _attach_icon(btn: Button, kind: String) -> void:
	if btn == null:
		return
	var ic := Control.new()
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.draw.connect(func():
		var c := ic.size * 0.5
		var r := minf(ic.size.x, ic.size.y) * 0.30
		var w := Color(1.0, 1.0, 1.0, 0.98)
		var dark := Color(0.05, 0.06, 0.09, 0.92)
		if kind == "attack":
			if _attack_wid == 1 or _attack_wid == 2:
				# GTA VI angled bullet silhouette (bottom-left base to top-right tip)
				var dir := Vector2(0.7071, -0.7071)
				var perp := Vector2(-0.7071, -0.7071)
				var base_c := c - dir * (r * 0.92)
				var hw: float = r * 0.31
				# Casing rim
				var rim := PackedVector2Array([
					base_c + perp * (hw * 1.02),
					base_c - perp * (hw * 1.02),
					base_c + dir * (r * 0.16) - perp * (hw * 1.02),
					base_c + dir * (r * 0.16) + perp * (hw * 1.02),
				])
				ic.draw_colored_polygon(rim, w)
				# Main body + tapered ogive tip
				var body_s := base_c + dir * (r * 0.28)
				var shoulder := c + dir * (r * 0.36)
				var tip := c + dir * (r * 1.08)
				var bullet_poly := PackedVector2Array([
					body_s + perp * hw,
					body_s - perp * hw,
					shoulder - perp * hw,
					shoulder + dir * (r * 0.32) - perp * (hw * 0.68),
					tip,
					shoulder + dir * (r * 0.32) + perp * (hw * 0.68),
					shoulder + perp * hw,
				])
				ic.draw_colored_polygon(bullet_poly, w)
				# Dark extractor groove separating rim & casing
				var g0 := base_c + dir * (r * 0.22) + perp * (hw * 0.90)
				var g1 := base_c + dir * (r * 0.22) - perp * (hw * 0.90)
				ic.draw_line(g0, g1, dark, 2.2)
			else:
				# GTA VI bold closed fist silhouette
				var palm := PackedVector2Array([
					c + Vector2(-r * 0.72, -r * 0.16),
					c + Vector2(-r * 0.62, -r * 0.56),
					c + Vector2(r * 0.60, -r * 0.62),
					c + Vector2(r * 0.80, -r * 0.24),
					c + Vector2(r * 0.72, r * 0.42),
					c + Vector2(r * 0.28, r * 0.76),
					c + Vector2(-r * 0.42, r * 0.74),
					c + Vector2(-r * 0.76, r * 0.34),
				])
				ic.draw_colored_polygon(palm, w)
				# 4 curled finger creases across top
				ic.draw_line(c + Vector2(-r * 0.42, -r * 0.56), c + Vector2(-r * 0.34, -r * 0.06), dark, 2.1)
				ic.draw_line(c + Vector2(-r * 0.04, -r * 0.59), c + Vector2(r * 0.00, -r * 0.06), dark, 2.1)
				ic.draw_line(c + Vector2(r * 0.32, -r * 0.60), c + Vector2(r * 0.34, -r * 0.08), dark, 2.1)
				# Folded thumb crease across lower-middle
				ic.draw_line(c + Vector2(-r * 0.66, r * 0.12), c + Vector2(r * 0.16, r * 0.04), dark, 2.4)
				ic.draw_line(c + Vector2(r * 0.16, r * 0.04), c + Vector2(r * 0.28, r * 0.34), dark, 2.2)
				ic.draw_line(c + Vector2(-r * 0.52, r * 0.42), c + Vector2(r * 0.22, r * 0.34), dark, 1.9)
		elif kind == "aim":
			# GTA VI 4-point crosshair ring with bold inward notches
			var rr: float = r * 0.88
			ic.draw_arc(c, rr, 0.0, TAU, 32, w, 3.2)
			# 4 cardinal inward wedges
			var top_tri := PackedVector2Array([c + Vector2(-r*0.24, -rr-r*0.18), c + Vector2(r*0.24, -rr-r*0.18), c + Vector2(0, -r*0.24)])
			var bot_tri := PackedVector2Array([c + Vector2(-r*0.24, rr+r*0.18), c + Vector2(r*0.24, rr+r*0.18), c + Vector2(0, r*0.24)])
			var lft_tri := PackedVector2Array([c + Vector2(-rr-r*0.18, -r*0.24), c + Vector2(-rr-r*0.18, r*0.24), c + Vector2(-r*0.24, 0)])
			var rgt_tri := PackedVector2Array([c + Vector2(rr+r*0.18, -r*0.24), c + Vector2(rr+r*0.18, r*0.24), c + Vector2(r*0.24, 0)])
			ic.draw_colored_polygon(top_tri, w)
			ic.draw_colored_polygon(bot_tri, w)
			ic.draw_colored_polygon(lft_tri, w)
			ic.draw_colored_polygon(rgt_tri, w)
			ic.draw_circle(c, r * 0.14, dark)
		elif kind == "reload":
			# GTA VI 3 vertical bullets inside a crisp ring
			ic.draw_arc(c, r * 1.12, 0.0, TAU, 32, w, 2.2)
			for dx_f in [-0.46, 0.0, 0.46]:
				var bx: float = c.x + r * dx_f
				var bw: float = r * 0.14
				var b_poly := PackedVector2Array([
					Vector2(bx - bw, c.y + r * 0.56),
					Vector2(bx + bw, c.y + r * 0.56),
					Vector2(bx + bw, c.y - r * 0.22),
					Vector2(bx + bw * 0.65, c.y - r * 0.46),
					Vector2(bx, c.y - r * 0.64),
					Vector2(bx - bw * 0.65, c.y - r * 0.46),
					Vector2(bx - bw, c.y - r * 0.22),
				])
				ic.draw_colored_polygon(b_poly, w)
				ic.draw_line(Vector2(bx - bw * 1.05, c.y + r * 0.36), Vector2(bx + bw * 1.05, c.y + r * 0.36), dark, 1.5)
		elif kind == "sprint":
			# GTA VI solid bold white lightning bolt
			var bolt := PackedVector2Array([
				c + Vector2(r * 0.18, -r * 0.96),
				c + Vector2(-r * 0.56, r * 0.06),
				c + Vector2(r * 0.02, r * 0.06),
				c + Vector2(-r * 0.24, r * 0.98),
				c + Vector2(r * 0.58, -r * 0.12),
				c + Vector2(-r * 0.02, -r * 0.12),
			])
			ic.draw_colored_polygon(bolt, w)
		elif kind == "jump":
			# GTA VI tilted sneaker with upward motion lines
			var shoe := PackedVector2Array([
				c + Vector2(-r * 0.52, r * 0.18),
				c + Vector2(-r * 0.20, -r * 0.30),
				c + Vector2(r * 0.12, -r * 0.24),
				c + Vector2(r * 0.42, -r * 0.68),
				c + Vector2(r * 0.72, -r * 0.46),
				c + Vector2(r * 0.40, r * 0.12),
				c + Vector2(-r * 0.12, r * 0.54),
				c + Vector2(-r * 0.46, r * 0.42),
			])
			ic.draw_colored_polygon(shoe, w)
			# Sole separator line
			ic.draw_line(c + Vector2(-r * 0.40, r * 0.32), c + Vector2(r * 0.56, -r * 0.42), dark, 2.0)
			# Motion lines below sneaker
			ic.draw_line(c + Vector2(-r * 0.76, r * 0.56), c + Vector2(-r * 0.50, r * 0.80), w, 2.2)
			ic.draw_line(c + Vector2(-r * 0.36, r * 0.70), c + Vector2(-r * 0.12, r * 0.94), w, 2.2)
			ic.draw_line(c + Vector2(r * 0.06, r * 0.58), c + Vector2(r * 0.28, r * 0.80), w, 2.2)
		elif kind == "crouch":
			# GTA VI walking/crouching person silhouette
			ic.draw_circle(c + Vector2(r * 0.08, -r * 0.68), r * 0.24, w)
			# Torso
			ic.draw_line(c + Vector2(r * 0.04, -r * 0.40), c + Vector2(-r * 0.08, r * 0.18), w, r * 0.26)
			# Arms
			ic.draw_line(c + Vector2(r * 0.02, -r * 0.32), c + Vector2(-r * 0.38, r * 0.02), w, r * 0.16)
			ic.draw_line(c + Vector2(r * 0.04, -r * 0.32), c + Vector2(r * 0.42, r * 0.00), w, r * 0.16)
			# Striding / bent legs
			ic.draw_line(c + Vector2(-r * 0.08, r * 0.16), c + Vector2(-r * 0.40, r * 0.80), w, r * 0.19)
			ic.draw_line(c + Vector2(-r * 0.04, r * 0.16), c + Vector2(r * 0.24, r * 0.48), w, r * 0.19)
			ic.draw_line(c + Vector2(r * 0.24, r * 0.48), c + Vector2(r * 0.40, r * 0.82), w, r * 0.18)
		elif kind == "wheel":
			# Clean 3x3 weapon/action grid silhouette
			for ix in [-0.46, 0.0, 0.46]:
				for iy in [-0.46, 0.0, 0.46]:
					ic.draw_circle(c + Vector2(ix * r * 1.48, iy * r * 1.48), r * 0.17, w)
	)
	btn.text = ""
	btn.add_child(ic)

func _add_minimap() -> void:
	GameSettings.set_stage("HUD:3a_mm_new")
	minimap = LivingMinimapScript.new()
	GameSettings.set_stage("HUD:3b_mm_add")
	add_child(minimap)
	GameSettings.set_stage("HUD:5_mm_anchors")
	GameSettings.set_stage("HUD:5b_mm_offsets")

func _add_crosshair() -> void:
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -20
	crosshair.offset_top = -20
	crosshair.offset_right = 20
	crosshair.offset_bottom = 20
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(func():
		var c := Vector2(20, 20)
		var is_hit := _hit_flash > 0.0
		var col := Color(1.0, 0.22, 0.22) if is_hit else Color(0.98, 0.99, 1.0, 0.96)
		crosshair.draw_circle(c, 3.4, Color(0.0, 0.0, 0.0, 0.72))
		crosshair.draw_circle(c, 2.1, col)
		var show_ticks: bool = false
		if player != null:
			var p_wid: int = int(player.get("weapon_id"))
			var p_aim: bool = bool(player.get("is_aiming"))
			var p_fire: bool = bool(player.get("is_firing"))
			show_ticks = (p_wid == 1 or p_wid == 2) and (p_aim or p_fire or is_hit)
		if show_ticks:
			var kick_v = player.get("_recoil_kick")
			var sp: float = 6.0 + (float(kick_v) if kick_v != null else 0.0) * 7.0
			crosshair.draw_line(c + Vector2(-sp - 6, 0), c + Vector2(-sp, 0), col, 1.8)
			crosshair.draw_line(c + Vector2(sp, 0), c + Vector2(sp + 6, 0), col, 1.8)
			crosshair.draw_line(c + Vector2(0, -sp - 6), c + Vector2(0, -sp), col, 1.8)
			crosshair.draw_line(c + Vector2(0, sp), c + Vector2(0, sp + 6), col, 1.8)
		if is_hit:
			crosshair.draw_line(c + Vector2(-6, -6), c + Vector2(-2, -2), Color(1.0, 0.2, 0.2), 2.0)
			crosshair.draw_line(c + Vector2(2, 2), c + Vector2(6, 6), Color(1.0, 0.2, 0.2), 2.0)
			crosshair.draw_line(c + Vector2(6, -6), c + Vector2(2, -2), Color(1.0, 0.2, 0.2), 2.0)
			crosshair.draw_line(c + Vector2(-2, 2), c + Vector2(-6, 6), Color(1.0, 0.2, 0.2), 2.0)
	)
	add_child(crosshair)

func _add_gta_action_buttons() -> void:
	btn_attack = Button.new()
	btn_attack.text = "УДАР"
	btn_attack.focus_mode = Control.FOCUS_NONE
	btn_attack.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_attack.offset_left = -112.0
	btn_attack.offset_top = -112.0
	btn_attack.offset_right = -24.0
	btn_attack.offset_bottom = -24.0
	btn_attack.add_theme_font_size_override("font_size", 14)
	_apply_btn_active(btn_attack, false, Color(0.95, 0.30, 0.25))
	_attach_icon(btn_attack, "attack")
	btn_attack.button_down.connect(func():
		if player and not _sleeping: player.start_attack()
	)
	btn_attack.button_up.connect(func():
		if player: player.stop_attack()
	)
	add_child(btn_attack)

	btn_aim = Button.new()
	btn_aim.text = "ПРИЦЕЛ"
	btn_aim.focus_mode = Control.FOCUS_NONE
	btn_aim.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_aim.offset_left = -100.0
	btn_aim.offset_top = -194.0
	btn_aim.offset_right = -28.0
	btn_aim.offset_bottom = -122.0
	btn_aim.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_aim, false)
	btn_aim.visible = false
	_attach_icon(btn_aim, "aim")
	btn_aim.pressed.connect(func():
		if player and not _sleeping:
			player.toggle_aim()
			_apply_btn_active(btn_aim, player.is_aiming, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22))
	)
	add_child(btn_aim)

	btn_jump = Button.new()
	btn_jump.text = "ПРЫЖОК"
	btn_jump.focus_mode = Control.FOCUS_NONE
	btn_jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_jump.offset_left = -192.0
	btn_jump.offset_top = -178.0
	btn_jump.offset_right = -124.0
	btn_jump.offset_bottom = -110.0
	btn_jump.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_jump, false)
	_attach_icon(btn_jump, "jump")
	btn_jump.button_down.connect(func():
		if player and not _sleeping: player.jump()
	)
	add_child(btn_jump)

	btn_crouch = Button.new()
	btn_crouch.text = "ПРИСЕД"
	btn_crouch.focus_mode = Control.FOCUS_NONE
	btn_crouch.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_crouch.offset_left = -192.0
	btn_crouch.offset_top = -92.0
	btn_crouch.offset_right = -124.0
	btn_crouch.offset_bottom = -24.0
	btn_crouch.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_crouch, false)
	_attach_icon(btn_crouch, "crouch")
	btn_crouch.pressed.connect(func():
		if player and not _sleeping:
			player.toggle_crouch()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22))
	)
	add_child(btn_crouch)

	btn_reload = Button.new()
	btn_reload.text = "ЗАРЯД"
	btn_reload.visible = false
	btn_reload.focus_mode = Control.FOCUS_NONE
	btn_reload.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_reload.offset_left = -276.0
	btn_reload.offset_top = -174.0
	btn_reload.offset_right = -212.0
	btn_reload.offset_bottom = -110.0
	btn_reload.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_reload, false)
	_attach_icon(btn_reload, "reload")
	btn_reload.pressed.connect(func():
		if player and not _sleeping: player.reload_weapon()
	)
	add_child(btn_reload)

	btn_wheel = Button.new()
	btn_wheel.text = "ОРУЖИЕ"
	btn_wheel.focus_mode = Control.FOCUS_NONE
	btn_wheel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_wheel.offset_left = -96.0
	btn_wheel.offset_top = -270.0
	btn_wheel.offset_right = -32.0
	btn_wheel.offset_bottom = -206.0
	btn_wheel.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_wheel, false, GTA_BLUE)
	_attach_icon(btn_wheel, "wheel")
	btn_wheel.pressed.connect(_open_weapon_wheel)
	add_child(btn_wheel)

	btn_sit = Button.new()
	btn_sit.text = "СЕСТЬ"
	btn_sit.visible = false
	btn_sit.focus_mode = Control.FOCUS_NONE
	btn_sit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sit.offset_left = -360.0
	btn_sit.offset_top = -90.0
	btn_sit.offset_right = -290.0
	btn_sit.offset_bottom = -36.0
	btn_sit.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_sit, true, GTA_BLUE)
	btn_sit.pressed.connect(func():
		if player and not _sleeping:
			player.toggle_sit()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
	)
	add_child(btn_sit)

	btn_sleep = Button.new()
	btn_sleep.text = "СПАТЬ"
	btn_sleep.visible = false
	btn_sleep.focus_mode = Control.FOCUS_NONE
	btn_sleep.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sleep.offset_left = -360.0
	btn_sleep.offset_top = -152.0
	btn_sleep.offset_right = -290.0
	btn_sleep.offset_bottom = -98.0
	btn_sleep.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_sleep, false, Color(0.65, 0.45, 0.95))
	btn_sleep.pressed.connect(_on_sleep_pressed)
	add_child(btn_sleep)

	btn_door = Button.new()
	btn_door.text = "НА ПОЛИГОН"
	btn_door.visible = false
	btn_door.focus_mode = Control.FOCUS_NONE
	btn_door.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_door.offset_left = -390.0
	btn_door.offset_top = -152.0
	btn_door.offset_right = -290.0
	btn_door.offset_bottom = -98.0
	btn_door.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_door, true, GTA_BLUE)
	btn_door.pressed.connect(func():
		if player and not _sleeping: player.enter_door()
	)
	add_child(btn_door)

func _reset_touch_state() -> void:
	_joy_touch_idx = -1
	_look_touch_idx = -1
	_mouse_mode = 0
	_reset_joy()
	if player:
		player.stop_attack()

func _add_weapon_wheel() -> void:
	weapon_wheel = WeaponWheelScript.new()
	weapon_wheel.weapon_selected.connect(func(wid: int):
		if player:
			player.equip_weapon(wid)
			_apply_btn_active(btn_aim, player.is_aiming, GTA_BLUE)
	)
	weapon_wheel.wheel_closed.connect(_reset_touch_state)
	add_child(weapon_wheel)

func _open_weapon_wheel() -> void:
	if player and weapon_wheel and not _sleeping:
		_reset_touch_state()
		weapon_wheel.open_wheel(player.weapon_id, player.ammo_mag, player.ammo_reserve, player.pistol_mag, player.pistol_reserve)

func _on_ammo_updated(mag: int, res: int, wid: int) -> void:
	_attack_wid = wid
	var armed := (wid == 1 or wid == 2)
	if btn_attack:
		btn_attack.text = ""
		for ch in btn_attack.get_children():
			if ch is Control: ch.queue_redraw()
	if btn_aim:
		btn_aim.visible = armed
	if btn_reload:
		btn_reload.visible = armed
	if weapon_lbl:
		weapon_lbl.text = "SG 553  %d / %d" % [mag, res] if wid == 1 else ("ПИСТОЛЕТ  %d / %d" % [mag, res] if wid == 2 else "КУЛАКИ")

func _add_top_right_hud() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	vbox.offset_left = -310.0
	vbox.offset_top = 20.0
	vbox.offset_right = -138.0
	vbox.offset_bottom = 115.0
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	cash_lbl = Label.new()
	cash_lbl.text = _format_money(GameSettings.money)
	cash_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_lbl.add_theme_font_size_override("font_size", 20)
	cash_lbl.add_theme_color_override("font_color", Color(0.38, 0.84, 0.44, 1.0))
	cash_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	cash_lbl.add_theme_constant_override("shadow_offset_x", 2)
	cash_lbl.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(cash_lbl)

	clock_lbl = Label.new()
	clock_lbl.text = GameSettings.get_time_string() + "  •  NYC"
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_lbl.add_theme_font_size_override("font_size", 12)
	clock_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96, 0.95))
	clock_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(clock_lbl)

	weapon_lbl = Label.new()
	weapon_lbl.text = "КУЛАКИ"
	weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_lbl.add_theme_font_size_override("font_size", 12)
	weapon_lbl.add_theme_color_override("font_color", GTA_BLUE)
	weapon_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(weapon_lbl)

	cash_delta_lbl = Label.new()
	cash_delta_lbl.text = ""
	cash_delta_lbl.modulate.a = 0.0
	cash_delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_delta_lbl.add_theme_font_size_override("font_size", 14)
	cash_delta_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(cash_delta_lbl)

	btn_menu = Button.new()
	btn_menu.text = "МЕНЮ"
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_menu.offset_left = -126
	btn_menu.offset_top = 24
	btn_menu.offset_right = -28
	btn_menu.offset_bottom = 64
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	sb.border_width_top = 3
	sb.border_color = GTA_BLUE
	btn_menu.add_theme_stylebox_override("normal", sb)
	var sb_p: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color(0.96, 0.97, 1.0, 1.0)
	btn_menu.add_theme_stylebox_override("hover", sb_p)
	btn_menu.add_theme_stylebox_override("pressed", sb_p)
	btn_menu.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
	btn_menu.add_theme_color_override("font_hover_color", Color(0.05, 0.06, 0.08, 1.0))
	btn_menu.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.08, 1.0))
	btn_menu.pressed.connect(func():
		Engine.time_scale = 1.0
		get_tree().call_deferred("change_scene_to_file", "res://scenes/MainMenu.tscn")
	)
	add_child(btn_menu)

func _add_sleep_overlay() -> void:
	sleep_fade = ColorRect.new()
	sleep_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	sleep_fade.color = Color(0, 0, 0, 0)
	sleep_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sleep_fade.z_index = 40
	add_child(sleep_fade)

func _format_money(val: int) -> String:
	var s := str(abs(val))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return ("-$ " if val < 0 else "$ ") + out

func _on_money_changed(new_amount: int, delta: int) -> void:
	if cash_lbl:
		cash_lbl.text = _format_money(new_amount)
	if cash_delta_lbl:
		cash_delta_lbl.text = ("+ " if delta >= 0 else "- ") + _format_money(abs(delta))
		cash_delta_lbl.add_theme_color_override("font_color", Color(0.42, 0.95, 0.48) if delta >= 0 else Color(0.95, 0.35, 0.35))
		cash_delta_lbl.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(1.2)
		tw.tween_property(cash_delta_lbl, "modulate:a", 0.0, 0.6)

func _on_sleep_pressed() -> void:
	if _sleeping or player == null:
		return
	_reset_touch_state()
	if sleep_requested.get_connections().size() > 0:
		emit_signal("sleep_requested")
		return
	_sleeping = true
	var tw := create_tween()
	tw.tween_property(sleep_fade, "color:a", 1.0, 0.55)
	tw.tween_callback(func():
		GameSettings.advance_time(480.0)
		player.stamina = 1.0
	)
	tw.tween_interval(0.55)
	tw.tween_property(sleep_fade, "color:a", 0.0, 0.65)
	tw.tween_callback(func():
		_sleeping = false
		show_area_banner("СОН ЗАВЕРШЁН (+8 ЧАСОВ)", "ИГРА СОХРАНЕНА  •  " + GameSettings.get_time_string())
	)

func show_area_banner(top_txt: String, sub_txt: String) -> void:
	_show_area_banner(top_txt, sub_txt)

func _show_area_banner(top_txt: String, sub_txt: String) -> void:
	var banner := PanelContainer.new()
	banner.set_anchors_preset(Control.PRESET_TOP_LEFT)
	banner.offset_left = 26.0
	banner.offset_top = 24.0
	banner.offset_right = 360.0
	banner.offset_bottom = 76.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.86)
	sb.border_width_left = 4
	sb.border_color = GTA_BLUE
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	banner.add_theme_stylebox_override("panel", sb)
	add_child(banner)

	var vb := VBoxContainer.new()
	banner.add_child(vb)
	var t1 := Label.new()
	t1.text = top_txt
	t1.add_theme_font_size_override("font_size", 11)
	t1.add_theme_color_override("font_color", GTA_BLUE)
	vb.add_child(t1)
	var t2 := Label.new()
	t2.text = sub_txt
	t2.add_theme_font_size_override("font_size", 15)
	t2.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	vb.add_child(t2)

	banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.4)
	tw.tween_interval(2.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		if is_instance_valid(banner):
			banner.queue_free()
	)

func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
	if crosshair:
		crosshair.queue_redraw()
	if clock_lbl:
		clock_lbl.text = GameSettings.get_time_string() + "  •  NYC"
	if player:
		if btn_sit:
			var raw_s: Variant = player.get_nearby_seat_name() if player.has_method("get_nearby_seat_name") else ""
			var lbl: String = "" if raw_s == null else str(raw_s)
			btn_sit.visible = (lbl != "" and lbl != "<null>")
			if btn_sit.visible:
				btn_sit.text = "ВСТАТЬ" if player.is_sitting else "СЕСТЬ"
		if btn_sleep:
			btn_sleep.visible = player.has_method("can_sleep_here") and bool(player.can_sleep_here()) and not _sleeping
		if btn_door:
			var raw_d: Variant = player.get_door_prompt() if player.has_method("get_door_prompt") else ""
			var dp: String = "" if raw_d == null else str(raw_d)
			btn_door.visible = (dp != "" and dp != "<null>") and not _sleeping
			if btn_door.visible:
				btn_door.text = dp

func _is_over_button(pos: Vector2) -> bool:
	for b in [btn_sprint, btn_menu, btn_crouch, btn_jump, btn_sit, btn_sleep, btn_door, btn_attack, btn_aim, btn_reload, btn_wheel]:
		if b and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	if not visible or player == null or _sleeping or player.cutscene_lock or (weapon_wheel and weapon_wheel.visible):
		return
	var vp_w := get_viewport().get_visible_rect().size.x
	var half_w := vp_w * 0.42

	if event is InputEventScreenTouch:
		_saw_screen_touch = true
		if event.pressed:
			if _is_over_button(event.position):
				return
			if event.position.x < half_w and _joy_touch_idx == -1:
				_joy_touch_idx = event.index
				_joy_center = event.position
				_update_joy(event.position)
			elif event.position.x >= half_w and _look_touch_idx == -1:
				_look_touch_idx = event.index
		else:
			if event.index == _joy_touch_idx:
				_joy_touch_idx = -1
				_reset_joy()
			elif event.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_idx:
			_update_joy(event.position)
		elif event.index == _look_touch_idx:
			player.add_look_delta(event.relative.x, event.relative.y)
	elif not _saw_screen_touch:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _is_over_button(event.position):
					return
				if event.position.x < half_w:
					_mouse_mode = 1
					_joy_center = event.position
					_update_joy(event.position)
				else:
					_mouse_mode = 2
			else:
				if _mouse_mode == 1:
					_reset_joy()
				_mouse_mode = 0
		elif event is InputEventMouseMotion:
			if _mouse_mode == 1:
				_update_joy(event.position)
			elif _mouse_mode == 2:
				player.add_look_delta(event.relative.x, event.relative.y)

func _reset_joy() -> void:
	if player:
		player.move_input = Vector2.ZERO
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	if dist > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5 + delta
	if player:
		player.move_input = Vector2(delta.x / JOY_RADIUS, delta.y / JOY_RADIUS)

func _on_sprint_pressed() -> void:
	if player and not _sleeping:
		if player.is_crouching:
			player.is_crouching = false
			if btn_crouch:
				_apply_btn_active(btn_crouch, false)
		player.is_sprinting = not player.is_sprinting
		_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22, 1.0))
