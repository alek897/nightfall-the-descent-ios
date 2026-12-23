extends Node3D

## Мрачный постапокалиптический мир «Зона-01 (Пустошь)».
## Обычный мир (Main.tscn / World.gd) остаётся полностью без изменений —
## эти настройки света, тумана и цветокоррекции применяются ТОЛЬКО здесь.

const WASTELAND_ENV_PATH: String = "res://resources/wasteland_environment.tres"
const FLICKER_SCRIPT: Script = preload("res://scripts/FlickerLight.gd")

@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $DirectionalLight3D
@onready var _props_root: Node3D = $WastelandProps
@onready var _fires_root: Node3D = $Fires
@onready var _player: CharacterBody3D = $MercenaryPlayer
@onready var _player_cam: Camera3D = $MercenaryPlayer/PlayerCamera
@onready var _player_mesh: Node3D = $MercenaryPlayer/MercenaryModel
@onready var _cutscene_cam: Camera3D = $CutsceneCamera
@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _hud: CanvasLayer = $WastelandHUD
@onready var _skip_layer: CanvasLayer = $CutsceneSkipUI

var _in_cutscene: bool = false
var _yaw: float = 0.0
var _pitch: float = -0.05
var _stamina: float = 100.0
var _hunger: float = 92.0
var _health: float = 100.0
var _rad: float = 0.0

var _hp_bar: ProgressBar
var _sp_bar: ProgressBar
var _hunger_bar: ProgressBar
var _rad_bar: ProgressBar
var _rad_label: Label
var _compass_label: Label

# Материалы пустоши
var _mat_dirt: StandardMaterial3D
var _mat_ash: StandardMaterial3D
var _mat_concrete: StandardMaterial3D
var _mat_brick: StandardMaterial3D
var _mat_wood_dead: StandardMaterial3D
var _mat_water: StandardMaterial3D
var _mat_barrel: StandardMaterial3D
var _mat_ember: StandardMaterial3D


func _ready() -> void:
	GameSettings.ensure_loaded()
	_configure_wasteland_environment()
	_configure_sun()
	_init_materials()
	_build_wasteland_geometry()
	_build_ash_particles()
	_build_hud()
	_build_skip_ui()
	_build_intro_animation()

	if GameState.play_wasteland_intro:
		_start_intro_cutscene()
	else:
		_finish_cutscene_immediate()


func _configure_wasteland_environment() -> void:
	var env: Environment
	if ResourceLoader.exists(WASTELAND_ENV_PATH):
		env = (load(WASTELAND_ENV_PATH) as Environment).duplicate()
	else:
		env = Environment.new()
		env.background_mode = Environment.BG_SKY
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color("#3a3e38")
		sky_mat.sky_horizon_color = Color("#6e7366")
		sky_mat.ground_horizon_color = Color("#42453d")
		sky_mat.ground_bottom_color = Color("#2a2d28")
		var sky: Sky = Sky.new()
		sky.sky_material = sky_mat
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = Color("#474b42")
		env.ambient_light_energy = 0.45
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.95
		env.tonemap_white = 1.15
		env.adjustment_enabled = true
		env.adjustment_brightness = 0.95
		env.adjustment_contrast = 1.15
		env.adjustment_saturation = 0.50

	# Forward+ эффекты (SDFGI, SSAO, Volumetric Fog) безопасно отключаются только на Mobile/iOS (Godot 4.3 API)
	var renderer_name: String = str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"))
	var is_forward_plus: bool = (renderer_name == "forward_plus") and (not OS.has_feature("mobile"))
	env.sdfgi_enabled = is_forward_plus
	env.sdfgi_use_occlusion = is_forward_plus
	env.sdfgi_bounce_feedback = 0.45
	env.ssao_enabled = is_forward_plus
	env.ssao_radius = 1.5
	env.ssao_intensity = 3.2
	env.volumetric_fog_enabled = is_forward_plus
	env.volumetric_fog_density = 0.052
	env.volumetric_fog_albedo = Color("#5c6157")
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_length = 85.0
	env.volumetric_fog_emission_energy = 0.0

	_world_env.environment = env


func _configure_sun() -> void:
	_sun.light_color = Color("#d1cfa8")
	_sun.light_energy = 0.72
	_sun.shadow_enabled = true
	_sun.shadow_blur = 2.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.light_volumetric_fog_energy = 1.8
	_sun.rotation_degrees = Vector3(-34.0, -28.0, 0.0)


func _init_materials() -> void:
	_mat_dirt = _make_mat(Color("#47443b"), 0.95)
	_mat_ash = _make_mat(Color("#54564e"), 0.92)
	_mat_concrete = _make_mat(Color("#696b63"), 0.88)
	_mat_brick = _make_mat(Color("#6b4032"), 0.90)
	_mat_wood_dead = _make_mat(Color("#2b2622"), 0.96)
	_mat_barrel = _make_mat(Color("#3a322d"), 0.55)
	_mat_barrel.metallic = 0.45

	_mat_water = StandardMaterial3D.new()
	_mat_water.albedo_color = Color(0.18, 0.19, 0.14, 0.86)
	_mat_water.roughness = 0.14
	_mat_water.metallic = 0.15
	_mat_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_mat_ember = StandardMaterial3D.new()
	_mat_ember.albedo_color = Color("#ff8a33")
	_mat_ember.emission_enabled = true
	_mat_ember.emission = Color("#ff6a1a")
	_mat_ember.emission_energy_multiplier = 2.8


func _make_mat(c: Color, rough: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, with_col: bool = false) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	if with_col:
		var sb: StaticBody3D = StaticBody3D.new()
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bs: BoxShape3D = BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func _build_wasteland_geometry() -> void:
	# 1. Базовая земля пустоши (пепел, бетон, воронки)
	_add_box(_props_root, Vector3(0, -1.0, 0), Vector3(120, 2.0, 120), _mat_dirt, true)

	# Грязные стоячие лужи в низинах
	_add_box(_props_root, Vector3(-5.0, 0.04, 4.0), Vector3(9.5, 0.08, 7.5), _mat_water, false)
	_add_box(_props_root, Vector3(7.5, 0.04, 2.5), Vector3(7.0, 0.08, 6.0), _mat_water, false)
	# Неровные выступы земли и асфальта вокруг луж
	var slabs: Array[Array] = [
		[Vector3(-11, 0.25, 2), Vector3(6, 0.5, 10), _mat_ash],
		[Vector3(1, 0.2, 8), Vector3(10, 0.4, 5), _mat_ash],
		[Vector3(12, 0.3, -2), Vector3(8, 0.6, 12), _mat_dirt],
		[Vector3(0, 0.15, -4), Vector3(14, 0.3, 8), _mat_concrete],
		[Vector3(-14, 0.4, -10), Vector3(16, 0.8, 14), _mat_ash],
		[Vector3(16, 0.35, -18), Vector3(18, 0.7, 16), _mat_ash],
	]
	for s in slabs:
		_add_box(_props_root, s[0], s[1], s[2], true)

	# 2. Разрушенный бетонный мост (слева)
	_build_broken_bridge(Vector3(-14, 0, -4))

	# 3. Разрушенные кирпичные и бетонные здания
	_build_ruined_tower(Vector3(12, 0, -14), 7, 15, _mat_brick)
	_build_ruined_tower(Vector3(-22, 0, -24), 8, 13, _mat_concrete)
	_build_ruined_tower(Vector3(-6, 0, -34), 9, 10, _mat_concrete)
	_build_ruined_tower(Vector3(24, 0, -30), 7, 12, _mat_brick)
	_build_ruined_wall(Vector3(-4, 0, -6), 6, 4)

	# 4. Голые мёртвые деревья без листвы
	var tree_positions: Array[Vector3] = [
		Vector3(17.5, 0, -3.5),
		Vector3(-16.0, 0, 5.5),
		Vector3(-9.5, 0, -16.5),
		Vector3(6.0, 0, -24.0),
		Vector3(22.0, 0, -12.0),
		Vector3(-28.0, 0, -14.0),
	]
	for i in range(tree_positions.size()):
		_build_dead_tree(tree_positions[i], 6 + (i % 4))

	# 5. Редкие горящие бочки / костры среди руин (OmniLight3D #ff7a29, Energy 1.5, Range 8.0)
	_build_burning_barrel(Vector3(4.5, 0, -7.5))
	_build_burning_barrel(Vector3(-10.5, 0, -9.0))
	_build_burning_barrel(Vector3(18.5, 0, -21.0))

	# 6. Простая воксельная модель наёмника (видна во время кат-сцены)
	_build_mercenary_silhouette()


func _build_broken_bridge(origin: Vector3) -> void:
	# Опоры
	_add_box(_props_root, origin + Vector3(-4, 2.5, 0), Vector3(2.2, 5.0, 4.2), _mat_concrete, true)
	_add_box(_props_root, origin + Vector3(8, 2.5, 0), Vector3(2.2, 5.0, 4.2), _mat_concrete, true)
	# Левый пролёт
	_add_box(_props_root, origin + Vector3(-5.5, 5.2, 0), Vector3(11.0, 0.9, 4.6), _mat_concrete, true)
	# Правый пролёт (слегка обрушен)
	var span_r: MeshInstance3D = _add_box(_props_root, origin + Vector3(6.8, 4.4, 0), Vector3(8.5, 0.9, 4.6), _mat_concrete, true)
	span_r.rotation_degrees = Vector3(0, 0, -14.0)


func _build_ruined_tower(origin: Vector3, width: int, height: int, mat: Material) -> void:
	var half: float = float(width) * 0.5
	# Левая и правая стены с рваным верхним краем
	_add_box(_props_root, origin + Vector3(-half, float(height) * 0.5, 0), Vector3(1.2, float(height), float(width)), mat, true)
	_add_box(_props_root, origin + Vector3(half, float(height) * 0.44, 0), Vector3(1.2, float(height) * 0.88, float(width)), mat, true)
	# Задняя стена
	_add_box(_props_root, origin + Vector3(0, float(height) * 0.46, -half), Vector3(float(width), float(height) * 0.92, 1.2), mat, true)
	# Межэтажные плиты-остатки
	for y in range(4, height - 1, 4):
		_add_box(_props_root, origin + Vector3(-1.0, float(y), -1.0), Vector3(float(width) - 1.5, 0.6, float(width) - 2.0), _mat_concrete, true)
	# Столб передней стены (для силуэта окон)
	_add_box(_props_root, origin + Vector3(-half + 1.8, float(height) * 0.35, half), Vector3(1.8, float(height) * 0.7, 1.2), mat, true)
	_add_box(_props_root, origin + Vector3(half - 1.8, float(height) * 0.25, half), Vector3(1.8, float(height) * 0.5, 1.2), mat, true)


func _build_ruined_wall(origin: Vector3, width: int, height: int) -> void:
	_add_box(_props_root, origin + Vector3(0, float(height) * 0.5, 0), Vector3(float(width), float(height), 1.0), _mat_concrete, true)
	_add_box(_props_root, origin + Vector3(-1.5, float(height) + 0.5, 0), Vector3(2.0, 1.0, 1.0), _mat_brick, true)


func _build_dead_tree(origin: Vector3, height: int) -> void:
	_add_box(_props_root, origin + Vector3(0, float(height) * 0.5, 0), Vector3(0.85, float(height), 0.85), _mat_wood_dead, true)
	# Сухие голые ветви без листвы
	var b1: MeshInstance3D = _add_box(_props_root, origin + Vector3(1.4, float(height) - 1.4, 0.1), Vector3(2.8, 0.35, 0.35), _mat_wood_dead)
	b1.rotation_degrees = Vector3(0, 12, 28)
	var b2: MeshInstance3D = _add_box(_props_root, origin + Vector3(-1.3, float(height) - 2.0, -0.2), Vector3(2.6, 0.35, 0.35), _mat_wood_dead)
	b2.rotation_degrees = Vector3(0, -18, -32)
	var b3: MeshInstance3D = _add_box(_props_root, origin + Vector3(0.2, float(height) - 0.6, 1.1), Vector3(0.3, 0.3, 2.2), _mat_wood_dead)
	b3.rotation_degrees = Vector3(-24, 0, 0)


func _build_burning_barrel(pos: Vector3) -> void:
	_add_box(_fires_root, pos + Vector3(0, 0.55, 0), Vector3(0.85, 1.1, 0.85), _mat_barrel, true)
	_add_box(_fires_root, pos + Vector3(0, 1.15, 0), Vector3(0.55, 0.25, 0.55), _mat_ember, false)
	var light: OmniLight3D = OmniLight3D.new()
	light.set_script(FLICKER_SCRIPT)
	light.position = pos + Vector3(0, 1.65, 0)
	_fires_root.add_child(light)


func _build_mercenary_silhouette() -> void:
	var gear_mat: StandardMaterial3D = _make_mat(Color("#252826"), 0.85)
	var vest_mat: StandardMaterial3D = _make_mat(Color("#363d35"), 0.80)
	var visor_mat: StandardMaterial3D = _make_mat(Color("#1d2326"), 0.25)
	_add_box(_player_mesh, Vector3(-0.22, 0.45, 0), Vector3(0.32, 0.9, 0.34), gear_mat)
	_add_box(_player_mesh, Vector3(0.22, 0.45, 0), Vector3(0.32, 0.9, 0.34), gear_mat)
	_add_box(_player_mesh, Vector3(0, 1.25, 0), Vector3(0.76, 0.82, 0.44), vest_mat)
	_add_box(_player_mesh, Vector3(-0.52, 1.22, 0), Vector3(0.26, 0.72, 0.28), gear_mat)
	_add_box(_player_mesh, Vector3(0.52, 1.22, 0), Vector3(0.26, 0.72, 0.28), gear_mat)
	_add_box(_player_mesh, Vector3(0, 1.92, 0), Vector3(0.46, 0.46, 0.46), visor_mat)


func _build_ash_particles() -> void:
	var ash: CPUParticles3D = CPUParticles3D.new()
	ash.position = Vector3(0, 8, -6)
	ash.amount = 140
	ash.lifetime = 6.5
	ash.preprocess = 2.0
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(28, 10, 28)
	ash.direction = Vector3(0.4, -0.7, 0.2)
	ash.spread = 35.0
	ash.gravity = Vector3(0.2, -0.35, 0.0)
	ash.initial_velocity_min = 0.6
	ash.initial_velocity_max = 1.8
	var quad: BoxMesh = BoxMesh.new()
	quad.size = Vector3(0.08, 0.08, 0.08)
	var qm: StandardMaterial3D = _make_mat(Color(0.68, 0.67, 0.60, 0.7), 1.0)
	quad.material = qm
	ash.mesh = quad
	add_child(ash)


func _build_intro_animation() -> void:
	var anim: Animation = Animation.new()
	anim.length = 8.5

	var pos_track: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(pos_track, NodePath("CutsceneCamera:position"))
	anim.track_set_interpolation_type(pos_track, Animation.INTERPOLATION_CUBIC)
	anim.track_insert_key(pos_track, 0.0, Vector3(-16.0, 9.5, 16.0))
	anim.track_insert_key(pos_track, 3.0, Vector3(-6.0, 5.2, 10.0))
	anim.track_insert_key(pos_track, 6.0, Vector3(2.8, 2.8, 7.6))
	anim.track_insert_key(pos_track, 8.5, _player.position + Vector3(0.0, 1.72, 0.0))

	var rot_track: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(rot_track, NodePath("CutsceneCamera:rotation_degrees"))
	anim.track_set_interpolation_type(rot_track, Animation.INTERPOLATION_CUBIC)
	anim.track_insert_key(rot_track, 0.0, Vector3(-16.0, -32.0, 0.0))
	anim.track_insert_key(rot_track, 3.0, Vector3(-10.0, -18.0, 0.0))
	anim.track_insert_key(rot_track, 6.0, Vector3(-5.0, 8.0, 0.0))
	anim.track_insert_key(rot_track, 8.5, Vector3(-3.0, 0.0, 0.0))

	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation("intro", anim)
	_anim_player.add_animation_library("", lib)
	_anim_player.animation_finished.connect(_on_intro_animation_finished)


func _build_hud() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(18, 16)
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.09, 0.08, 0.84)
	st.border_color = Color(0.58, 0.54, 0.44, 0.90)
	st.set_border_width_all(2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", st)
	_hud.add_child(panel)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)

	var title: Label = Label.new()
	title.text = "ЗОНА-01  •  " + GameState.get_mode_display_name().to_upper()
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.92, 0.86, 0.68))
	v.add_child(title)

	_hp_bar = _make_hud_bar(v, "HP", Color(0.76, 0.22, 0.18))
	_sp_bar = _make_hud_bar(v, "SP", Color(0.84, 0.68, 0.22))
	_hunger_bar = _make_hud_bar(v, "ГОЛОД", Color(0.62, 0.48, 0.24))
	_rad_bar = _make_hud_bar(v, "РАД", Color(0.52, 0.78, 0.28))
	_rad_label = Label.new()
	_rad_label.text = "Радиация: 0.12 мЗв/ч"
	_rad_label.add_theme_font_size_override("font_size", 11)
	_rad_label.add_theme_color_override("font_color", Color(0.74, 0.84, 0.56))
	v.add_child(_rad_label)

	# Компас сверху по центру
	_compass_label = Label.new()
	_compass_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_compass_label.offset_left = -120
	_compass_label.offset_right = 120
	_compass_label.offset_top = 14
	_compass_label.offset_bottom = 38
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.text = "W  •  NW  •  N  •  NE  •  E"
	_compass_label.add_theme_font_size_override("font_size", 14)
	_compass_label.add_theme_color_override("font_color", Color(0.92, 0.90, 0.80))
	_hud.add_child(_compass_label)

	# Кнопка возврата в меню выбора мира
	var menu_btn: Button = Button.new()
	menu_btn.text = "МЕНЮ"
	menu_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	menu_btn.offset_left = -104
	menu_btn.offset_right = -18
	menu_btn.offset_top = 16
	menu_btn.offset_bottom = 46
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.pressed.connect(func():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file(GameState.SCENE_WORLD_SELECT)
	)
	_hud.add_child(menu_btn)


func _make_hud_bar(parent: VBoxContainer, caption: String, fill_col: Color) -> ProgressBar:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.custom_minimum_size = Vector2(46, 0)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.90, 0.88, 0.80))
	h.add_child(lbl)

	var pb: ProgressBar = ProgressBar.new()
	pb.custom_minimum_size = Vector2(148, 12)
	pb.max_value = 100.0
	pb.value = 100.0
	pb.show_percentage = false
	var bg_st: StyleBoxFlat = StyleBoxFlat.new()
	bg_st.bg_color = Color(0.14, 0.14, 0.13, 0.95)
	pb.add_theme_stylebox_override("background", bg_st)
	var f_st: StyleBoxFlat = StyleBoxFlat.new()
	f_st.bg_color = fill_col
	pb.add_theme_stylebox_override("fill", f_st)
	h.add_child(pb)
	return pb


func _build_skip_ui() -> void:
	var btn: Button = Button.new()
	btn.text = "ПРОПУСТИТЬ ▸"
	btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	btn.offset_left = -168
	btn.offset_right = -20
	btn.offset_top = -54
	btn.offset_bottom = -18
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func():
		if _in_cutscene:
			_anim_player.stop()
			_finish_cutscene_immediate()
	)
	_skip_layer.add_child(btn)


func _start_intro_cutscene() -> void:
	_in_cutscene = true
	GameState.is_cutscene_active = true
	_hud.visible = false
	_skip_layer.visible = true
	_player_mesh.visible = true
	_player_cam.current = false
	_cutscene_cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_anim_player.play("intro")


func _on_intro_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"intro":
		_finish_cutscene_immediate()


func _finish_cutscene_immediate() -> void:
	_in_cutscene = false
	GameState.is_cutscene_active = false
	GameState.play_wasteland_intro = false
	_skip_layer.visible = false
	_player_mesh.visible = false
	_cutscene_cam.current = false
	_player_cam.current = true
	_hud.visible = true
	if not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if _in_cutscene:
		if event.is_action_pressed("ui_cancel"):
			_anim_player.stop()
			_finish_cutscene_immediate()
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.0025 * GameSettings.sensitivity
		_pitch = clampf(_pitch - event.relative.y * 0.0025 * GameSettings.sensitivity, -1.2, 1.2)
		_player.rotation.y = _yaw
		_player_cam.rotation.x = _pitch
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if _in_cutscene:
		return

	var input_dir: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		input_dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		input_dir.x += 1.0

	var dir: Vector3 = (_player.transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var sprinting: bool = Input.is_key_pressed(KEY_SHIFT) and input_dir.length() > 0.1 and _stamina > 5.0
	var spd: float = 7.4 if sprinting else 4.6
	_player.velocity.x = dir.x * spd
	_player.velocity.z = dir.z * spd

	if not _player.is_on_floor():
		_player.velocity.y -= 18.0 * delta
	elif Input.is_key_pressed(KEY_SPACE):
		_player.velocity.y = 6.5
	_player.move_and_slide()

	# Обновление показателей выживания пустоши
	if sprinting:
		_stamina = maxf(0.0, _stamina - 22.0 * delta)
	else:
		_stamina = minf(100.0, _stamina + 12.0 * delta)
	_hunger = maxf(0.0, _hunger - 0.18 * delta)
	_rad = clampf(_rad + (0.35 if GameState.selected_mode == GameState.GameMode.APOCALYPSE else 0.08) * delta, 0.0, 100.0)
	GameState.radiation_level = _rad

	if _hp_bar:
		_hp_bar.value = _health
	if _sp_bar:
		_sp_bar.value = _stamina
	if _hunger_bar:
		_hunger_bar.value = _hunger
	if _rad_bar:
		_rad_bar.value = _rad
	if _rad_label:
		_rad_label.text = "Радиация: %.2f мЗв/ч" % (0.12 + _rad * 0.015)
	if _compass_label:
		var deg: int = posmod(int(round(rad_to_deg(_yaw))), 360)
		_compass_label.text = "КУРС %03d°  •  ЗОНА-01" % deg
