extends Node3D

@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")

var girl: GirlCharacter = null
var active_char := 0
var _t := 0.0
var _cash_audio: AudioStreamPlayer = null
var _shop_ui: CanvasLayer = null
var _btn_buy: Button = null
var _btn_switch: Button = null
var _btn_home: Button = null
var _nearest_item_id := ""
var _displays: Array[Dictionary] = []

const SHOP_SCALE := 2.2
const EXIT_POS := Vector3(0.0, 0.0, 4.2)

# Product display spots neatly arranged along the store aisle
const PRODUCT_SPOTS := [
	{"id": "water",     "pos": Vector3(-3.4, 0.0,  0.6), "col": Color(0.25, 0.72, 1.0)},
	{"id": "monster",   "pos": Vector3(-1.7, 0.0, -1.6), "col": Color(0.25, 0.95, 0.45)},
	{"id": "soda",      "pos": Vector3( 0.0, 0.0, -2.1), "col": Color(0.95, 0.30, 0.25)},
	{"id": "chocolate", "pos": Vector3( 1.7, 0.0, -1.6), "col": Color(0.85, 0.55, 0.22)},
	{"id": "beer",      "pos": Vector3( 3.4, 0.0,  0.6), "col": Color(0.98, 0.78, 0.18)},
]

func _ready() -> void:
	GameSettings.set_stage("GroceryShop:_ready_start")
	_build_shop_interior()
	_spawn_product_displays()
	_setup_audio()
	_setup_characters()
	_build_shop_ui()
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("24/7 МАРКЕТ • NYC", "ПОДОЙДИТЕ К ПРОДУКТУ ДЛЯ ПОКУПКИ")
	GameSettings.set_stage("GroceryShop:_ready_done")

func _build_shop_interior() -> void:
	# Clean flat floor collider so neither character can ever fall through
	var fl_sb := StaticBody3D.new()
	fl_sb.collision_layer = 1
	var fl_cs := CollisionShape3D.new()
	var fl_bs := BoxShape3D.new()
	fl_bs.size = Vector3(14.0, 0.4, 12.0)
	fl_cs.shape = fl_bs
	fl_sb.position = Vector3(0.0, -0.2, 0.0)
	fl_sb.add_child(fl_cs)
	add_child(fl_sb)

	# Load the user's shop.glb centered cleanly on the floor
	var sc: PackedScene = load("res://assets/models/shop.glb")
	if sc:
		var inst := sc.instantiate()
		inst.scale = Vector3.ONE * SHOP_SCALE
		inst.position = Vector3(-5.6, 0.0, -3.4)
		add_child(inst)
		_add_trimesh(inst)

	# Invisible boundary walls keeping player inside store
	for w in [
		[Vector3(-6.2, 2.0, 0.0), Vector3(0.4, 4.0, 12.0)],
		[Vector3( 6.2, 2.0, 0.0), Vector3(0.4, 4.0, 12.0)],
		[Vector3( 0.0, 2.0,-4.6), Vector3(13.0, 4.0, 0.4)],
		[Vector3( 0.0, 2.0, 5.2), Vector3(13.0, 4.0, 0.4)],
	]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = w[0]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[1]
		cs.shape = bs
		sb.add_child(cs)
		add_child(sb)

	# Warm convenience-store ceiling lights
	for lp in [Vector3(-2.6, 3.6, 0.0), Vector3(2.6, 3.6, 0.0), Vector3(0.0, 3.6, -1.8)]:
		var l := OmniLight3D.new()
		l.position = lp
		l.light_color = Color(1.0, 0.96, 0.88)
		l.light_energy = 2.4
		l.omni_range = 12.0
		l.shadow_enabled = false
		add_child(l)

	# Blue glowing exit ring back to Living Room
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.65
	cyl.bottom_radius = 0.65
	cyl.height = 0.04
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.294, 0.639, 0.890, 0.85)
	rm.emission_enabled = true
	rm.emission = Color(0.294, 0.639, 0.890)
	rm.emission_energy_multiplier = 2.0
	cyl.material = rm
	ring.mesh = cyl
	ring.position = EXIT_POS + Vector3(0.0, 0.03, 0.0)
	add_child(ring)

func _add_trimesh(root: Node) -> void:
	for c in root.get_children():
		if c is MeshInstance3D and c.mesh != null:
			c.create_trimesh_collision()
		_add_trimesh(c)

func _spawn_product_displays() -> void:
	for sp in PRODUCT_SPOTS:
		var item_id: String = String(sp["id"])
		var it: Dictionary = GameSettings.ITEMS[item_id]
		var pos: Vector3 = sp["pos"]
		var col: Color = sp["col"]

		var holder := Node3D.new()
		holder.position = pos
		add_child(holder)

		# Sleek dark store display stand
		var stand := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.72, 0.88, 0.72)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.11, 0.13, 0.17)
		sm.roughness = 0.35
		sm.metallic = 0.25
		bm.material = sm
		stand.mesh = bm
		stand.position.y = 0.44
		holder.add_child(stand)

		# Glowing price ring around stand base
		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.62
		cyl.bottom_radius = 0.62
		cyl.height = 0.03
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(col.r, col.g, col.b, 0.6)
		rm.emission_enabled = true
		rm.emission = col
		rm.emission_energy_multiplier = 1.6
		cyl.material = rm
		ring.mesh = cyl
		ring.position.y = 0.02
		holder.add_child(ring)

		# Real 3D product model rotating gently above stand
		var p_pivot := Node3D.new()
		p_pivot.position.y = 1.06
		holder.add_child(p_pivot)
		var sc: PackedScene = load(String(it["model"]))
		if sc:
			var m := sc.instantiate()
			m.scale = Vector3.ONE * float(it["scale"]) * 1.45
			p_pivot.add_child(m)

		# Floating 3D price tag
		var lbl := Label3D.new()
		lbl.text = "%s\n$%d" % [String(it["name"]), int(it["price"])]
		lbl.font_size = 34
		lbl.pixel_size = 0.0042
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(1.0, 1.0, 1.0)
		lbl.outline_size = 10
		lbl.position = Vector3(0.0, 1.56, 0.0)
		holder.add_child(lbl)

		_displays.append({"id": item_id, "pos": pos, "pivot": p_pivot, "base_y": 1.06})

func _setup_audio() -> void:
	_cash_audio = AudioStreamPlayer.new()
	_cash_audio.stream = load("res://assets/audio/cash_pickup.wav")
	_cash_audio.volume_db = -1.5
	add_child(_cash_audio)

func _setup_characters() -> void:
	girl = GirlCharacter.new()
	girl.name = "Girlfriend"
	girl.companion_mode = "partner"
	girl.partner_target = jason
	girl.is_sitting = false
	girl.position = Vector3(-1.3, 0.15, 2.5)
	add_child(girl)
	girl.set_active(false)

	active_char = clampi(GameSettings.active_character, 0, 1)
	if active_char == 1:
		jason.cutscene_lock = true
		girl.set_active(true)
		if hud and hud.has_method("set_active_player"):
			hud.set_active_player(girl)
	else:
		if jason.camera:
			jason.camera.current = true

func _build_shop_ui() -> void:
	_shop_ui = CanvasLayer.new()
	_shop_ui.layer = 14
	add_child(_shop_ui)

	_btn_switch = Button.new()
	_btn_switch.text = "ПЕРС: ДЕВУШКА" if active_char == 1 else "ПЕРС: ДЖЕЙСОН"
	_btn_switch.focus_mode = Control.FOCUS_NONE
	_btn_switch.position = Vector2(16, 16)
	_btn_switch.size = Vector2(148, 38)
	_style_btn(_btn_switch, Color(0.294, 0.639, 0.890))
	_btn_switch.pressed.connect(_on_switch_char)
	_shop_ui.add_child(_btn_switch)

	_btn_home = Button.new()
	_btn_home.text = "ДОМОЙ"
	_btn_home.focus_mode = Control.FOCUS_NONE
	_btn_home.position = Vector2(174, 16)
	_btn_home.size = Vector2(104, 38)
	_style_btn(_btn_home, Color(0.30, 0.90, 0.50))
	_btn_home.pressed.connect(func():
		GameSettings.next_scene_path = "res://scenes/LivingRoom.tscn"
		get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
	)
	_shop_ui.add_child(_btn_home)

	_btn_buy = Button.new()
	_btn_buy.visible = false
	_btn_buy.focus_mode = Control.FOCUS_NONE
	_btn_buy.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_buy.offset_left = -185.0
	_btn_buy.offset_top = -126.0
	_btn_buy.offset_right = 185.0
	_btn_buy.offset_bottom = -76.0
	_style_btn(_btn_buy, Color(0.28, 0.92, 0.45))
	_btn_buy.pressed.connect(_on_buy_pressed)
	_shop_ui.add_child(_btn_buy)

func _style_btn(b: Button, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.88)
	sb.border_color = border
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

func _on_switch_char() -> void:
	if jason == null or girl == null:
		return
	active_char = 1 if active_char == 0 else 0
	GameSettings.active_character = active_char
	if active_char == 1:
		jason.cutscene_lock = true
		girl.set_active(true)
		if hud and hud.has_method("set_active_player"):
			hud.set_active_player(girl)
		_btn_switch.text = "ПЕРС: ДЕВУШКА"
	else:
		girl.set_active(false)
		jason.cutscene_lock = false
		if jason.camera: jason.camera.current = true
		if hud and hud.has_method("set_active_player"):
			hud.set_active_player(jason)
		_btn_switch.text = "ПЕРС: ДЖЕЙСОН"

func _on_buy_pressed() -> void:
	if _nearest_item_id == "":
		return
	var it: Dictionary = GameSettings.ITEMS[_nearest_item_id]
	if GameSettings.buy_item(_nearest_item_id):
		if _cash_audio: _cash_audio.play()
		var cnt: int = int(GameSettings.fridge_items.get(_nearest_item_id, 0))
		if hud and hud.has_method("show_area_banner"):
			hud.show_area_banner("КУПЛЕНО В ХОЛОДИЛЬНИК (%d ШТ)" % cnt, "%s  •  %s" % [String(it["name"]), String(it["desc"])])
	else:
		if hud and hud.has_method("show_area_banner"):
			hud.show_area_banner("НЕДОСТАТОЧНО ДЕНЕГ", "НУЖНО $%d" % int(it["price"]))

func _process(delta: float) -> void:
	_t += delta
	for i in range(_displays.size()):
		var d: Dictionary = _displays[i]
		var pv: Node3D = d["pivot"]
		pv.rotation.y += delta * 1.4
		pv.position.y = float(d["base_y"]) + sin(_t * 2.6 + float(i)) * 0.04

	var actor: Node3D = girl if (active_char == 1 and girl != null) else jason
	if actor == null:
		return

	# Check nearest product display within 2.1m
	var best_id := ""
	var best_d := 2.1
	for d in _displays:
		var dist: float = actor.global_position.distance_to(d["pos"])
		if dist < best_d:
			best_d = dist
			best_id = String(d["id"])
	_nearest_item_id = best_id
	if _btn_buy:
		if best_id != "":
			var it: Dictionary = GameSettings.ITEMS[best_id]
			_btn_buy.visible = true
			_btn_buy.text = "КУПИТЬ: %s ($%d)\n%s" % [String(it["name"]), int(it["price"]), String(it["desc"])]
		else:
			_btn_buy.visible = false

	# Check exit door back to Living Room
	if actor.global_position.distance_to(EXIT_POS) < 1.15:
		GameSettings.next_scene_path = "res://scenes/LivingRoom.tscn"
		get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
