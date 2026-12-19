extends Node3D

@onready var jason: CharacterBody3D = $Jason
@onready var hud: CanvasLayer = $HUD

const NPCScript = preload("res://scripts/npc_character.gd")
const MilitaryScript = preload("res://scripts/military_npc.gd")

var _env: Environment = null
var _sky_mat: ProceduralSkyMaterial = null
var _sun: DirectionalLight3D = null
var _is_night: bool = false

var _npcs: Array[Node] = []
var _nearest_npc: Node = null
var _active_npc: Node = null
var _dialogue_open: bool = false
var _subtitle_timer: float = 0.0

var _ui_layer: CanvasLayer = null
var _btn_daynight: Button = null
var _btn_talk: Button = null
var _npc_tag_panel: PanelContainer = null
var _npc_tag_lbl: Label = null
var _dlg_panel: PanelContainer = null
var _dlg_name_lbl: Label = null
var _dlg_text_lbl: Label = null
var _dlg_choices: HBoxContainer = null

const JASON_SPAWN := Vector3(1.5, 0.08, 4.2)

func _ready() -> void:
	GameSettings.apply_all()
	_build_environment()
	_load_courtyard_and_colliders()
	_spawn_npcs()
	_setup_jason()
	_build_ui()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = 1.10
	_env.fog_enabled = true
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = GameSettings.shadows_enabled
	_sun.shadow_opacity = 0.62
	_sun.directional_shadow_max_distance = 55.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun)

	_apply_time_of_day(false)

func _apply_time_of_day(night: bool) -> void:
	_is_night = night
	if night:
		_sky_mat.sky_top_color = Color(0.02, 0.04, 0.12)
		_sky_mat.sky_horizon_color = Color(0.07, 0.11, 0.22)
		_sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
		_sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.05)
		_env.ambient_light_energy = 0.36
		_env.tonemap_exposure = 0.94
		_env.fog_light_color = Color(0.05, 0.08, 0.18)
		_env.fog_density = 0.0040
		_sun.rotation_degrees = Vector3(-56.0, -138.0, 0.0)
		_sun.light_energy = 0.45
		_sun.light_color = Color(0.56, 0.70, 1.0)
	else:
		_sky_mat.sky_top_color = Color(0.16, 0.42, 0.80)
		_sky_mat.sky_horizon_color = Color(0.62, 0.80, 0.96)
		_sky_mat.ground_horizon_color = Color(0.46, 0.54, 0.58)
		_sky_mat.ground_bottom_color = Color(0.20, 0.22, 0.20)
		_env.ambient_light_energy = 0.76
		_env.tonemap_exposure = 1.04
		_env.fog_light_color = Color(0.62, 0.78, 0.92)
		_env.fog_density = 0.0022
		_sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
		_sun.light_energy = 1.55
		_sun.light_color = Color(1.0, 0.94, 0.84)
	if _sun != null:
		_sun.shadow_enabled = GameSettings.shadows_enabled
	if _btn_daynight != null:
		_btn_daynight.text = "ДЕНЬ" if night else "НОЧЬ"

func _add_invisible_collider(pos: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 1
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	sb.add_child(cs)
	add_child(sb)

func _load_courtyard_and_colliders() -> void:
	# Visual 3D model (Resident Evil Code Veronica courtyard plan)
	var model_path := "res://assets/models/npc_courtyard.glb"
	if ResourceLoader.exists(model_path):
		var sc := load(model_path) as PackedScene
		if sc != null:
			var inst := sc.instantiate()
			inst.name = "CourtyardModel"
			add_child(inst)

	# --- 1. Thick Safety Floor (top surface exactly at Y = 0.0) ---
	_add_invisible_collider(Vector3(-1.2, -0.5, 1.5), Vector3(52.0, 1.0, 42.0))

	# --- 2. Outer Perimeter Fence / Walls (fully seals the courtyard) ---
	# North wall (Z = -9.6)
	_add_invisible_collider(Vector3(-1.2, 4.0, -10.2), Vector3(38.0, 8.0, 1.2))
	# South wall (Z = 12.0)
	_add_invisible_collider(Vector3(-1.2, 4.0, 12.6), Vector3(38.0, 8.0, 1.2))
	# West wall (X = -17.1)
	_add_invisible_collider(Vector3(-17.7, 4.0, 1.5), Vector3(1.2, 8.0, 26.0))
	# East wall (X = 15.3)
	_add_invisible_collider(Vector3(15.9, 4.0, 1.5), Vector3(1.2, 8.0, 26.0))

	# --- 3. Left Building Solid Wall (House.001: X [-13.8, -3.2], Z [-7.1, 9.2]) ---
	_add_invisible_collider(Vector3(-8.5, 5.0, 1.05), Vector3(10.6, 10.0, 16.3))

	# Left Building Wooden Porch / Deck (X [-3.3, -1.3], Z [-6.7, 3.5])
	_add_invisible_collider(Vector3(-2.3, 1.2, -1.6), Vector3(2.05, 2.4, 10.2))

	# --- 4. Right Building Solid Wall (House.003: X [4.7, 15.4], Z [-7.1, 13.0]) ---
	_add_invisible_collider(Vector3(10.05, 5.0, 2.95), Vector3(10.7, 10.0, 20.1))

	# Soft courtyard overhead fill lamps for night visibility
	for lz in [-5.0, 2.0, 8.5]:
		var pl := OmniLight3D.new()
		pl.position = Vector3(1.4, 5.4, lz)
		pl.light_color = Color(1.0, 0.86, 0.66)
		pl.light_energy = 1.15
		pl.omni_range = 13.0
		pl.shadow_enabled = false
		add_child(pl)

func _spawn_npcs() -> void:
	var defs: Array[Dictionary] = [
		{
			"name": "Анна",
			"role": "Жительница",
			"model": "res://assets/models/npc_casual.glb",
			"pos": Vector3(0.4, 0.05, 1.6),
			"patrol": [Vector3(0.4, 0.05, 1.6), Vector3(2.6, 0.05, -0.8), Vector3(1.8, 0.05, 3.8)],
			"greet": [
				"Привет! Хороший денёк во дворе.",
				"Хей, давно тебя тут не видела!",
				"Здорово! Всё спокойно пока."
			],
			"ask": [
				"В этом дворе все друг друга знают. Охранник Марк у северного входа.",
				"Если нужен транспорт — на авто-полигоне стоит синий Raptor.",
				"По ночам тут включают фонари, но лучше держаться ближе к центру."
			],
			"insult": [
				"Эй, следи за языком!",
				"Сам такой! Иди своей дорогой.",
				"Я тебе сейчас охрану позову!"
			],
			"scare": [
				"Ай! Не подходи ко мне!",
				"Хватит! Отойди, пожалуйста!",
				"Ладно-ладно, я ухожу!"
			]
		},
		{
			"name": "Марк",
			"role": "Охранник",
			"model": "res://assets/models/jason_duval.glb",
			"tint": Color(0.62, 0.72, 0.85, 1.0),
			"pos": Vector3(2.1, 0.05, -4.4),
			"patrol": [Vector3(2.1, 0.05, -4.4), Vector3(0.2, 0.05, -4.6)],
			"greet": [
				"Здарова. Всё под контролем.",
				"Проходи спокойно, проблем не ищи.",
				"Привет, боец. Порядок во дворе."
			],
			"ask": [
				"Периметр закрыт бетонными стенами — никто снаружи не пройдёт.",
				"Здесь тестируем диалоги, реакцию на пушки и ближний бой.",
				"Кнопка «СБРОС NPC» вверху возвращает всех на места."
			],
			"insult": [
				"Ты нарываешься, парень?",
				"Ещё слово — и пожалеешь.",
				"Я тебе не прохожий, остынь!"
			],
			"scare": [
				"Чёрт! Тише-тише, опусти руки!",
				"Спокойно! Мне проблемы не нужны!",
				"Ладно, отойди только!"
			]
		},
		{
			"name": "Лена",
			"role": "Соседка",
			"model": "res://assets/models/npc_casual.glb",
			"tint": Color(1.0, 0.88, 0.80, 1.0),
			"pos": Vector3(1.6, 0.05, 8.2),
			"patrol": [Vector3(1.6, 0.05, 8.2), Vector3(-0.8, 0.05, 9.6), Vector3(2.8, 0.05, 9.2)],
			"greet": [
				"О, привет! Не спешишь?",
				"Добрый день! Классная куртка.",
				"Приветик! Как сам?"
			],
			"ask": [
				"Справа и слева старые склады — туда не пройти, двери заколочены.",
				"Слыхала, в апартаментах на кухне новый холодильник поставили.",
				"Если хочешь подраться или проверить реакцию — пробуй осторожно."
			],
			"insult": [
				"Какое хамство! Фу!",
				"Ты вообще нормальный?",
				"Отстань от меня!"
			],
			"scare": [
				"О боже! Не трогай меня!",
				"Стой, стой! Я ничего не сделала!",
				"Помогите! Отойди!"
			]
		},
		{
			"name": "Карл",
			"role": "Информатор",
			"model": "res://assets/models/jason_duval.glb",
			"tint": Color(0.75, 0.85, 0.65, 1.0),
			"pos": Vector3(-0.4, 0.05, -2.0),
			"patrol": [],
			"greet": [
				"Йо, Джейсон. Есть минутка?",
				"Тихо говори, стены слышат.",
				"Рад видеть. Всё готово к проверке."
			],
			"ask": [
				"Во дворе 4 человека — у каждого свой характер и настроение.",
				"Подойди ближе и жми «ПОГОВОРИТЬ», либо достань оружие и глянь реакцию.",
				"В главном меню теперь играет новая музыка."
			],
			"insult": [
				"Ты не с тем связался, Джейсон.",
				"Успокойся, пока я не ушёл.",
				"Зря ты так, инфа денег стоит."
			],
			"scare": [
				"Эй-эй! Без резких движений!",
				"Хорош, хорош, я не враг!",
				"Ладно, забудь!"
			]
		}
	]

	for d in defs:
		var npc := NPCScript.new()
		npc.setup(d)
		add_child(npc)
		npc.set_player_ref(jason)
		_npcs.append(npc)

	# Tactical Military Soldier NPC patrolling the courtyard with two-handed M4A4
	var soldier := MilitaryScript.new()
	soldier.setup({
		"name": "Сержант",
		"role": "Военный • M4A4",
		"pos": Vector3(1.2, 0.05, -0.4),
		"patrol": [
			Vector3(1.2, 0.05, -0.4),
			Vector3(2.8, 0.05, -5.8),
			Vector3(0.4, 0.05, -5.6),
			Vector3(2.4, 0.05, 5.2),
		]
	})
	add_child(soldier)
	soldier.set_player_ref(jason)
	soldier.npc_spoken.connect(func(n: Node, line: String):
		_show_dialogue(n, line, false)
	)
	_npcs.append(soldier)

func _setup_jason() -> void:
	if jason == null:
		return
	jason.global_position = JASON_SPAWN
	jason.rotation = Vector3(0.0, PI, 0.0)
	if hud != null and hud.has_method("set_active_player"):
		hud.set_active_player(jason)

func _make_pill_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = border
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

	# Title label
	var title := Label.new()
	title.text = "ПОЛИГОН NPC • ВЗАИМОДЕЙСТВИЕ"
	title.position = Vector2(18, 12)
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.95))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 1)
	_ui_layer.add_child(title)

	# Top-left compact button row
	var top_bar := HBoxContainer.new()
	top_bar.position = Vector2(18, 34)
	top_bar.add_theme_constant_override("separation", 6)
	_ui_layer.add_child(top_bar)

	var make_top_btn := func(txt: String, bg: Color, cb: Callable) -> Button:
		var b := Button.new()
		b.text = txt
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_stylebox_override("normal", _make_pill_style(bg, Color(1, 1, 1, 0.35)))
		b.add_theme_stylebox_override("hover", _make_pill_style(bg.lightened(0.15), Color.WHITE))
		b.add_theme_stylebox_override("pressed", _make_pill_style(Color(1, 1, 1, 0.35), Color.WHITE))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.pressed.connect(cb)
		top_bar.add_child(b)
		return b

	make_top_btn.call("ДОМ", Color(0.12, 0.14, 0.18, 0.84), func():
		GameSettings.next_scene_path = "res://scenes/LivingRoom.tscn"
		get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
	)
	make_top_btn.call("АВТО", Color(0.12, 0.22, 0.36, 0.84), func():
		GameSettings.next_scene_path = "res://scenes/TestPolygon.tscn"
		get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
	)
	_btn_daynight = make_top_btn.call("НОЧЬ", Color(0.18, 0.20, 0.32, 0.84), func():
		_apply_time_of_day(not _is_night)
	)
	make_top_btn.call("СБРОС NPC", Color(0.28, 0.16, 0.16, 0.84), func():
		_close_dialogue()
		for n in _npcs:
			if n != null and n.has_method("reset_npc"):
				n.reset_npc()
	)

	# Floating 3D-projected NPC name/mood tag
	_npc_tag_panel = PanelContainer.new()
	_npc_tag_panel.visible = false
	_npc_tag_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_npc_tag_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.04, 0.05, 0.08, 0.78), Color(1, 1, 1, 0.45)))
	_ui_layer.add_child(_npc_tag_panel)

	_npc_tag_lbl = Label.new()
	_npc_tag_lbl.add_theme_font_size_override("font_size", 11)
	_npc_tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_npc_tag_panel.add_child(_npc_tag_lbl)

	# Contextual "ПОГОВОРИТЬ" button near bottom center
	_btn_talk = Button.new()
	_btn_talk.text = "ПОГОВОРИТЬ"
	_btn_talk.visible = false
	_btn_talk.focus_mode = Control.FOCUS_NONE
	_btn_talk.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_talk.offset_left = -88
	_btn_talk.offset_right = 88
	_btn_talk.offset_top = -126
	_btn_talk.offset_bottom = -84
	_btn_talk.add_theme_font_size_override("font_size", 13)
	_btn_talk.add_theme_stylebox_override("normal", _make_pill_style(Color(0.14, 0.48, 0.84, 0.90), Color(0.95, 0.98, 1.0, 0.92)))
	_btn_talk.add_theme_stylebox_override("hover", _make_pill_style(Color(0.22, 0.56, 0.92, 0.95), Color.WHITE))
	_btn_talk.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.32, 0.64, 0.98, 1.0), Color.WHITE))
	_btn_talk.add_theme_color_override("font_color", Color.WHITE)
	_btn_talk.pressed.connect(_on_talk_pressed)
	_ui_layer.add_child(_btn_talk)

	# Dialogue / reaction subtitle box
	_dlg_panel = PanelContainer.new()
	_dlg_panel.visible = false
	_dlg_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dlg_panel.offset_left = -260
	_dlg_panel.offset_right = 260
	_dlg_panel.offset_top = -168
	_dlg_panel.offset_bottom = -22
	_dlg_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.04, 0.05, 0.08, 0.90), Color(0.30, 0.64, 0.90, 0.85)))
	_ui_layer.add_child(_dlg_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_dlg_panel.add_child(vb)

	_dlg_name_lbl = Label.new()
	_dlg_name_lbl.add_theme_font_size_override("font_size", 12)
	_dlg_name_lbl.add_theme_color_override("font_color", Color(0.36, 0.72, 1.0))
	vb.add_child(_dlg_name_lbl)

	_dlg_text_lbl = Label.new()
	_dlg_text_lbl.add_theme_font_size_override("font_size", 14)
	_dlg_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_text_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	vb.add_child(_dlg_text_lbl)

	_dlg_choices = HBoxContainer.new()
	_dlg_choices.add_theme_constant_override("separation", 6)
	_dlg_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(_dlg_choices)

	var make_choice := func(txt: String, col: Color, cb: Callable) -> void:
		var cb_btn := Button.new()
		cb_btn.text = txt
		cb_btn.focus_mode = Control.FOCUS_NONE
		cb_btn.add_theme_font_size_override("font_size", 11)
		cb_btn.add_theme_stylebox_override("normal", _make_pill_style(col, Color(1, 1, 1, 0.45)))
		cb_btn.add_theme_stylebox_override("pressed", _make_pill_style(Color(1, 1, 1, 0.35), Color.WHITE))
		cb_btn.add_theme_color_override("font_color", Color.WHITE)
		cb_btn.pressed.connect(cb)
		_dlg_choices.add_child(cb_btn)

	make_choice.call("ПРИВЕТ", Color(0.14, 0.46, 0.28, 0.92), func(): _do_choice("greet"))
	make_choice.call("СПРОСИТЬ", Color(0.16, 0.38, 0.66, 0.92), func(): _do_choice("ask"))
	make_choice.call("НАХАМИТЬ", Color(0.58, 0.30, 0.12, 0.92), func(): _do_choice("insult"))
	make_choice.call("НАПУГАТЬ", Color(0.62, 0.18, 0.18, 0.92), func(): _do_choice("scare"))
	make_choice.call("ЗАКРЫТЬ", Color(0.20, 0.22, 0.26, 0.92), func(): _close_dialogue())

func _on_talk_pressed() -> void:
	if _nearest_npc == null:
		return
	_active_npc = _nearest_npc
	_dialogue_open = true
	var reply: String = _active_npc.interact_greet()
	_show_dialogue(_active_npc, reply, true)

func _do_choice(action: String) -> void:
	if _active_npc == null:
		return
	var reply := ""
	match action:
		"greet":
			reply = _active_npc.interact_greet()
		"ask":
			reply = _active_npc.interact_ask()
		"insult":
			reply = _active_npc.interact_insult()
		"scare":
			reply = _active_npc.interact_scare(jason.global_position)
	_show_dialogue(_active_npc, reply, true)

func _show_dialogue(npc: Node, line: String, show_choices: bool) -> void:
	_dlg_name_lbl.text = "%s (%s) • %s" % [npc.npc_name.to_upper(), npc.npc_role.to_upper(), npc.get_mood_label()]
	_dlg_text_lbl.text = line
	_dlg_choices.visible = show_choices
	_dlg_panel.visible = true
	_btn_talk.visible = false
	_subtitle_timer = 5.5

func _close_dialogue() -> void:
	_dialogue_open = false
	_active_npc = null
	if _dlg_panel != null:
		_dlg_panel.visible = false

func _physics_process(_delta: float) -> void:
	# Hard fall/escape protection so Jason never falls under the map or leaves the courtyard
	if jason != null:
		if jason.global_position.y < -0.55:
			jason.global_position.y = 0.08
			jason.velocity.y = 0.0
		jason.global_position.x = clampf(jason.global_position.x, -16.2, 14.4)
		jason.global_position.z = clampf(jason.global_position.z, -8.8, 11.2)

func _process(delta: float) -> void:
	if _subtitle_timer > 0.0 and not _dialogue_open:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0 and _dlg_panel != null:
			_dlg_panel.visible = false

	# Find nearest alive NPC
	var best: Node = null
	var best_d := 3.1
	var jpos := jason.global_position if jason != null else Vector3.ZERO
	for n in _npcs:
		if n == null:
			continue
		var d := jpos.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	_nearest_npc = best

	# Auto-close dialogue if Jason walks away
	if _dialogue_open and _active_npc != null:
		if jpos.distance_to(_active_npc.global_position) > 4.6:
			_close_dialogue()

	# Contextual Talk button
	if _btn_talk != null:
		if not _dialogue_open and _nearest_npc != null and _nearest_npc.get_mood_label() != "БЕЗ СОЗНАНИЯ" and _nearest_npc.get_mood_label() != "УБИТ":
			_btn_talk.visible = true
			_btn_talk.text = "ПОГОВОРИТЬ: " + _nearest_npc.npc_name.to_upper()
		else:
			_btn_talk.visible = false

	# Floating 3D->2D tag over nearest NPC
	var cam := get_viewport().get_camera_3d()
	if _npc_tag_panel != null and cam != null and _nearest_npc != null:
		var head_pos: Vector3 = _nearest_npc.global_position + Vector3(0.0, 2.02, 0.0)
		if not cam.is_position_behind(head_pos):
			var sp := cam.unproject_position(head_pos)
			_npc_tag_lbl.text = "%s • %s" % [_nearest_npc.npc_name.to_upper(), _nearest_npc.get_mood_label()]
			_npc_tag_lbl.add_theme_color_override("font_color", _nearest_npc.get_mood_color())
			_npc_tag_panel.visible = true
			_npc_tag_panel.position = sp - Vector2(_npc_tag_panel.size.x * 0.5, 22.0)
		else:
			_npc_tag_panel.visible = false
	elif _npc_tag_panel != null:
		_npc_tag_panel.visible = false
