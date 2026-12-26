extends Node3D

## Встроенный кинематографичный 3D-трейлер при запуске игры (Godot 4.3, iOS 60 FPS).
## Использует РЕАЛЬНЫЕ файлы проекта: player.glb, ford_f150_raptor_police.glb, omon.glb,
## moscow_city_panorama.jpg и menu_bg.jpg. Показывает кино-полосы 21:9, титры и кнопку ПРОПУСТИТЬ.

const NEXT_SCENE := "res://scenes/MainMenu.tscn"

var _cam: Camera3D
var _t: float = 0.0
var _duration: float = 11.5
var _title_lbl: Label
var _sub_lbl: Label
var _fade_rect: ColorRect
var _leaving: bool = false

func _ready() -> void:
	_build_sky()
	_build_stage()
	_build_camera()
	_build_cinema_hud()
	if ResourceLoader.exists("res://assets/audio/menu_theme.wav"):
		var ap := AudioStreamPlayer.new()
		ap.stream = load("res://assets/audio/menu_theme.wav") as AudioStream
		add_child(ap)
		ap.play()

func _build_sky() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var pano := load("res://assets/textures/moscow_city_panorama.jpg") as Texture2D
	if pano != null:
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = pano
		pm.energy_multiplier = 1.15
		var sky := Sky.new()
		sky.sky_material = pm
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.28
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.72, 0.62, 1.0)
	sun.light_energy = 2.0
	add_child(sun)

func _build_stage() -> void:
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.08, 0.07, 0.11, 1.0)
	fm.roughness = 0.35
	fm.metallic = 0.25
	floor_mi.material_override = fm
	add_child(floor_mi)

	# Главный герой (в центре кадра)
	_spawn_model("res://characters/player.glb", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 12.0, 0.0), 1.0)
	# Полицейский Ford Raptor ОМОН слева
	_spawn_model("res://assets/models/ford_f150_raptor_police.glb", Vector3(-4.2, 0.05, -2.5), Vector3(0.0, 32.0, 0.0), 1.0)
	# Обычный Ford Raptor справа
	_spawn_model("res://assets/models/ford_f150_raptor.glb", Vector3(4.5, 0.05, -3.2), Vector3(0.0, -28.0, 0.0), 1.0)
	# Бойцы ОМОН на заднем плане
	_spawn_model("res://assets/models/omon.glb", Vector3(-1.8, 0.0, -2.8), Vector3(0.0, 15.0, 0.0), 1.89)
	_spawn_model("res://assets/models/omon.glb", Vector3(1.9, 0.0, -3.0), Vector3(0.0, -15.0, 0.0), 1.89)

	# Красно-синий контровой свет мигалки
	var red_l := OmniLight3D.new()
	red_l.light_color = Color(1.0, 0.15, 0.22, 1.0)
	red_l.light_energy = 4.5
	red_l.omni_range = 14.0
	red_l.position = Vector3(-4.2, 2.5, -1.5)
	add_child(red_l)

	var blue_l := OmniLight3D.new()
	blue_l.light_color = Color(0.18, 0.45, 1.0, 1.0)
	blue_l.light_energy = 4.5
	blue_l.omni_range = 14.0
	blue_l.position = Vector3(-2.6, 2.5, -2.2)
	add_child(blue_l)

func _spawn_model(path: String, pos: Vector3, rot_deg: Vector3, sc: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = Vector3.ONE * sc
	add_child(inst)

func _build_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = 52.0
	_cam.current = true
	add_child(_cam)

func _build_cinema_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)

	var bar_top := ColorRect.new()
	bar_top.color = Color.BLACK
	bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar_top.offset_bottom = 66
	cl.add_child(bar_top)

	var bar_bot := ColorRect.new()
	bar_bot.color = Color.BLACK
	bar_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_bot.offset_top = -66
	cl.add_child(bar_bot)

	_title_lbl = Label.new()
	_title_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_title_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title_lbl.grow_vertical = Control.GROW_DIRECTION_BOTH
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 46)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.44, 1.0))
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.04, 0.16, 1.0))
	_title_lbl.add_theme_constant_override("outline_size", 8)
	_title_lbl.modulate.a = 0.0
	cl.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_sub_lbl.offset_top = 46
	_sub_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_font_size_override("font_size", 18)
	_sub_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 1.0, 0.90))
	_sub_lbl.modulate.a = 0.0
	cl.add_child(_sub_lbl)

	var skip := Button.new()
	skip.text = "ПРОПУСТИТЬ"
	skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.offset_right = -32
	skip.offset_left = -190
	skip.offset_bottom = -14
	skip.offset_top = -54
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(_finish_intro)
	cl.add_child(skip)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color.BLACK
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_fade_rect)
	create_tween().tween_property(_fade_rect, "modulate:a", 0.0, 0.7)

func _process(delta: float) -> void:
	if _leaving:
		return
	_t += delta
	# Плавный кинематографичный облёт сцены (3 плана как в трейлере)
	if _t < 4.0:
		var k: float = _t / 4.0
		_cam.position = Vector3(lerpf(-6.5, -1.2, k), 1.9, lerpf(6.5, 4.2, k))
		_cam.look_at(Vector3(0.0, 1.25, -0.8), Vector3.UP)
		_set_title("МОСКВА • 2026", "НОВЫЙ ОТКРЫТЫЙ МИР", clampf(sin(k * PI) * 1.4, 0.0, 1.0))
	elif _t < 7.8:
		var k: float = (_t - 4.0) / 3.8
		_cam.position = Vector3(lerpf(5.8, 0.8, k), lerpf(2.8, 1.5, k), lerpf(4.8, 5.8, k))
		_cam.look_at(Vector3(-1.4, 1.2, -1.8), Vector3.UP)
		_set_title("ОМОН • FORD RAPTOR", "БЕЗ ПРАВИЛ И КОМПРОМИССОВ", clampf(sin(k * PI) * 1.4, 0.0, 1.0))
	elif _t < _duration:
		var k: float = (_t - 7.8) / (_duration - 7.8)
		_cam.position = Vector3(0.0, lerpf(1.7, 3.6, k), lerpf(5.5, 9.8, k))
		_cam.look_at(Vector3(0.0, 1.35, -1.5), Vector3.UP)
		_set_title("CRIMINAL RUSSIAN X", "M O B I L E", clampf(k * 1.8, 0.0, 1.0))
	else:
		_finish_intro()

func _set_title(t: String, s: String, a: float) -> void:
	_title_lbl.text = t
	_sub_lbl.text = s
	_title_lbl.modulate.a = a
	_sub_lbl.modulate.a = a

func _finish_intro() -> void:
	if _leaving:
		return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "modulate:a", 1.0, 0.45)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(NEXT_SCENE)
	)
