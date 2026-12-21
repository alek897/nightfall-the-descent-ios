extends Node3D

@onready var room_holder: Node3D = $RoomMeshHolder
@onready var fireplace_light: OmniLight3D = $Lighting/FireplaceLight
@onready var tv_light: SpotLight3D = $Lighting/TVBounceLight
@onready var win_l: OmniLight3D = $Lighting/WindowMoonL
@onready var win_r: OmniLight3D = $Lighting/WindowMoonR
@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")

var director: CutsceneDirector = null
var _t := 0.0
var _pickups: Array[Dictionary] = []
var _cash_audio: AudioStreamPlayer = null
var _ui_layer: CanvasLayer = null
const ROOM_NIGHT_PATH := "res://assets/models/living_room.glb"
const ROOM_DAY_PATH := "res://assets/models/living_room_day.glb"
var _is_day_loaded := false
var _current_room: Node = null

# ZIL Fridge (interactive door animation only — no shop)
var _fridge_root: Node3D = null
var _fridge_anim: AnimationPlayer = null
var _fridge_anim_name := ""
var _fridge_open := false
var _btn_fridge: Button = null
const FRIDGE_POS := Vector3(2.05, -0.12, -2.55)

# Wall-mounted TV above fireplace (where the ship's wheel image hangs, facing +Z)
const TV_POS := Vector3(0.12, 1.56, -4.52)
const TV_VIDEO_PATH := "res://assets/video/tv_channel.ogv"
var _tv_video: VideoStreamPlayer = null
var _tv_mat: StandardMaterial3D = null
var _tv_on := true
var _has_tv_video := false
var _btn_tv: Button = null
var _phone: IPhoneOS = null
var _phone_3d: Node3D = null
var _notif_sent := false

const JASON_DOOR_SPAWN := Vector3(0.45, -0.12, 1.35)

const PICKUP_DEFS := [
	{"id": "lr_cash_1", "pos": Vector3(-0.05, 0.56, -2.05), "amount": 500},
	{"id": "lr_cash_2", "pos": Vector3(2.15, 0.16, 0.90), "amount": 250},
	{"id": "lr_cash_3", "pos": Vector3(-1.85, 0.16, 1.35), "amount": 300},
]

func _ready() -> void:
	GameSettings.set_stage("LivingRoom:_ready_start")
	_load_room_for_time(_is_day_time())
	_enhance_interior_atmosphere()
	_setup_fireplace_fx()
	_setup_room_audio()
	_spawn_cash_pickups()
	_spawn_shootable_props()
	_setup_cutscenes()
	_setup_ui_layer()
	_setup_jason()
	_setup_zil_fridge()
	_setup_wall_tv()
	_setup_music_speaker()
	_setup_iphone()
	GameSettings.set_stage("LivingRoom:_ready_done")

func _enhance_interior_atmosphere() -> void:
	var we: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env: Environment = we.environment
		env.ambient_light_energy = 0.88
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.06

func _add_interior_collisions(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		if not nm.contains("curtain") and not nm.contains("light") and not nm.contains("sphere002") and not nm.contains("plant"):
			if mi.mesh != null:
				mi.create_trimesh_collision()
	for c in node.get_children():
		_add_interior_collisions(c)

func _is_day_time() -> bool:
	var hr: float = GameSettings.game_minutes / 60.0
	return hr >= 6.5 and hr < 19.5

func _load_room_for_time(is_day: bool) -> void:
	_is_day_loaded = is_day
	if _current_room != null and is_instance_valid(_current_room):
		_current_room.queue_free()
		_current_room = null
	var path: String = ROOM_DAY_PATH if is_day else ROOM_NIGHT_PATH
	var r_scene: PackedScene = load(path)
	if r_scene:
		var r: Node = r_scene.instantiate()
		room_holder.add_child(r)
		_add_interior_collisions(r)
		_current_room = r
	_apply_time_lighting(is_day)

func _apply_time_lighting(is_day: bool) -> void:
	var we: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env: Environment = we.environment
		env.ambient_light_energy = 1.05 if is_day else 0.65
		env.tonemap_exposure = 1.15 if is_day else 1.08
	var win_col: Color = Color(1.0, 0.94, 0.80) if is_day else Color(0.55, 0.72, 1.0)
	var win_e: float = 1.85 if is_day else 0.85
	if win_l:
		win_l.light_color = win_col
		win_l.light_energy = win_e
	if win_r:
		win_r.light_color = win_col
		win_r.light_energy = win_e

func _setup_fireplace_fx() -> void:
	var fx_root := Node3D.new()
	fx_root.position = Vector3(0.12, 0.25, -4.45)
	add_child(fx_root)

	var flames := CPUParticles3D.new()
	flames.amount = 18
	flames.lifetime = 0.65
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(0.32, 0.05, 0.12)
	flames.direction = Vector3(0, 1, 0)
	flames.spread = 18.0
	flames.gravity = Vector3(0, 1.8, 0)
	flames.initial_velocity_min = 0.4
	flames.initial_velocity_max = 0.9
	flames.scale_amount_min = 0.18
	flames.scale_amount_max = 0.36
	var f_mesh := SphereMesh.new()
	f_mesh.radius = 0.18
	f_mesh.height = 0.36
	var f_mat := StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.vertex_color_use_as_albedo = true
	f_mesh.material = f_mat
	flames.mesh = f_mesh
	var f_grad := Gradient.new()
	f_grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	f_grad.colors = PackedColorArray([Color(1.0, 0.85, 0.25, 0.95), Color(1.0, 0.38, 0.05, 0.72), Color(0.25, 0.06, 0.02, 0.0)])
	flames.color_ramp = f_grad
	fx_root.add_child(flames)

	var sparks := CPUParticles3D.new()
	sparks.amount = 10
	sparks.lifetime = 1.2
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.30, 0.05, 0.10)
	sparks.direction = Vector3(0, 1, 0)
	sparks.spread = 28.0
	sparks.gravity = Vector3(0, 0.8, 0)
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.4
	sparks.scale_amount_min = 0.04
	sparks.scale_amount_max = 0.09
	var s_mesh := SphereMesh.new()
	s_mesh.radius = 0.08
	s_mesh.height = 0.16
	var s_mat := StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.albedo_color = Color(1.0, 0.82, 0.28)
	s_mesh.material = s_mat
	sparks.mesh = s_mesh
	fx_root.add_child(sparks)

func _setup_room_audio() -> void:
	var fire_stream: AudioStream = load("res://assets/audio/fireplace_crackling.wav")
	if fire_stream:
		var fa := AudioStreamPlayer3D.new()
		fa.stream = fire_stream
		fa.position = Vector3(0.12, 0.45, -4.45)
		fa.volume_db = -8.0
		fa.max_distance = 12.0
		fa.autoplay = true
		add_child(fa)
	var cash_stream: AudioStream = load("res://assets/audio/cash_pickup.wav")
	if cash_stream:
		_cash_audio = AudioStreamPlayer.new()
		_cash_audio.stream = cash_stream
		_cash_audio.volume_db = -4.0
		add_child(_cash_audio)

func _spawn_cash_pickups() -> void:
	for pd in PICKUP_DEFS:
		var pid: String = String(pd["id"])
		if GameSettings.collected_pickups.has(pid):
			continue
		var holder := Node3D.new()
		holder.position = pd["pos"]
		add_child(holder)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.07, 0.13)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.22, 0.78, 0.34)
		mat.emission_enabled = true
		mat.emission = Color(0.20, 0.85, 0.35)
		mat.emission_energy_multiplier = 0.14
		bm.material = mat
		mi.mesh = bm
		holder.add_child(mi)

		var glow := OmniLight3D.new()
		glow.light_color = Color(0.65, 0.82, 0.68)
		glow.light_energy = 0.18
		glow.omni_range = 1.4
		glow.shadow_enabled = false
		holder.add_child(glow)

		_pickups.append({"id": pid, "node": holder, "base_y": pd["pos"].y, "amount": pd["amount"]})

func _spawn_shootable_props() -> void:
	var spots := [
		Vector3(0.25, 0.56, -2.05),
		Vector3(-0.32, 0.56, -1.85),
		Vector3(2.25, 0.72, 1.35),
	]
	for sp in spots:
		var prop := ShootableProp.new()
		prop.position = sp
		add_child(prop)

func _setup_cutscenes() -> void:
	director = CutsceneDirector.new()
	add_child(director)
	if hud and hud.has_signal("sleep_requested"):
		hud.sleep_requested.connect(_on_sleep_cutscene)

func _on_sleep_cutscene() -> void:
	if director == null or jason == null:
		return
	jason.cutscene_lock = true
	director.begin_cinema(hud, self, true)
	var tw := create_tween()
	tw.tween_property(director.fade_rect, "color:a", 1.0, 0.8)
	await tw.finished
	GameSettings.game_minutes = fmod(GameSettings.game_minutes + 480.0, 1440.0)
	var now_day: bool = _is_day_time()
	if now_day != _is_day_loaded:
		_load_room_for_time(now_day)
	else:
		_apply_time_lighting(now_day)
	await get_tree().process_frame
	if hud and hud.has_method("show_area_banner"):
		var label_t: String = "ДЕНЬ" if now_day else "НОЧЬ"
		hud.show_area_banner("ПРОШЛО 8 ЧАСОВ • %s" % label_t, "ВРЕМЯ: %02d:%02d" % [int(GameSettings.game_minutes / 60.0), int(fmod(GameSettings.game_minutes, 60.0))])
	var tw2 := create_tween()
	tw2.tween_property(director.fade_rect, "color:a", 0.0, 0.8)
	await tw2.finished
	director.end_cinema(hud, jason.camera)
	jason.cutscene_lock = false

func _setup_ui_layer() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

func _style_hud_btn(b: Button, border_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.11, 0.84)
	sb.border_color = border_col
	sb.border_width_left = 2; sb.border_width_right = 2
	sb.border_width_top = 2; sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8; sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8; sb.corner_radius_bottom_right = 8
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

func _setup_jason() -> void:
	if jason:
		jason.global_position = JASON_DOOR_SPAWN
		jason.visible = true
		if jason.model_pivot:
			jason.model_pivot.visible = true
		if hud and hud.has_method("set_active_player"):
			hud.set_active_player(jason)

func _setup_zil_fridge() -> void:
	var packed: PackedScene = load("res://assets/models/fridge_zil.glb")
	if packed == null:
		return
	_fridge_root = packed.instantiate()
	_fridge_root.position = FRIDGE_POS
	_fridge_root.scale = Vector3.ONE * 0.0125
	_fridge_root.rotation_degrees.y = -90.0
	add_child(_fridge_root)

	_fridge_anim = _find_anim_player(_fridge_root)
	if _fridge_anim:
		for an in _fridge_anim.get_animation_list():
			if an != "RESET":
				_fridge_anim_name = an
				break

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.72, 1.65, 0.68)
	col.shape = bx
	col.position = FRIDGE_POS + Vector3(0.0, 0.82, 0.0)
	body.add_child(col)
	add_child(body)

	if _ui_layer:
		_btn_fridge = Button.new()
		_btn_fridge.text = "ХОЛОДИЛЬНИК"
		_btn_fridge.focus_mode = Control.FOCUS_NONE
		_btn_fridge.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_btn_fridge.offset_left = -84.0
		_btn_fridge.offset_right = 84.0
		_btn_fridge.offset_top = -108.0
		_btn_fridge.offset_bottom = -68.0
		_btn_fridge.visible = false
		_style_hud_btn(_btn_fridge, Color(0.29, 0.72, 0.96, 0.92))
		_btn_fridge.pressed.connect(_toggle_fridge)
		_ui_layer.add_child(_btn_fridge)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var f: AnimationPlayer = _find_anim_player(c)
		if f:
			return f
	return null

func _toggle_fridge() -> void:
	_fridge_open = not _fridge_open
	if jason and jason.has_method("play_open_anim"):
		jason.play_open_anim()
	if _fridge_anim and _fridge_anim_name != "":
		if _fridge_open:
			_fridge_anim.play(_fridge_anim_name)
		else:
			_fridge_anim.play_backwards(_fridge_anim_name)
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("ХОЛОДИЛЬНИК", "ОТКРЫТ" if _fridge_open else "ЗАКРЫТ")

func _setup_wall_tv() -> void:
	var tv_screen := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.42, 0.80)
	_tv_mat = StandardMaterial3D.new()
	_tv_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tv_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tv_mat.albedo_color = Color(0.14, 0.24, 0.42)
	qm.material = _tv_mat
	tv_screen.mesh = qm
	tv_screen.position = TV_POS
	tv_screen.rotation_degrees.y = 0.0
	add_child(tv_screen)

	if tv_light:
		tv_light.position = Vector3(0.12, 1.56, -4.25)
		tv_light.rotation_degrees = Vector3(-12.0, 0.0, 0.0)

	if ResourceLoader.exists(TV_VIDEO_PATH):
		var vs: VideoStream = load(TV_VIDEO_PATH)
		if vs:
			_has_tv_video = true
			_tv_video = VideoStreamPlayer.new()
			_tv_video.stream = vs
			_tv_video.loop = true
			_tv_video.autoplay = true
			_tv_video.expand = true
			_tv_video.size = Vector2(2, 2)
			_tv_video.modulate = Color(1, 1, 1, 0.0)
			_tv_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_tv_video.volume_db = -2.0
			add_child(_tv_video)
			_tv_video.call_deferred("play")
			var vtex: Texture2D = _tv_video.get_video_texture()
			if vtex:
				_tv_mat.albedo_texture = vtex
				_tv_mat.albedo_color = Color.WHITE

	if _ui_layer:
		_btn_tv = Button.new()
		_btn_tv.text = "ТВ: ВЫКЛ"
		_btn_tv.focus_mode = Control.FOCUS_NONE
		_btn_tv.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_btn_tv.offset_left = -78.0
		_btn_tv.offset_right = 78.0
		_btn_tv.offset_top = -156.0
		_btn_tv.offset_bottom = -116.0
		_btn_tv.visible = false
		_style_hud_btn(_btn_tv, Color(0.28, 0.56, 0.96, 0.92))
		_btn_tv.pressed.connect(_toggle_tv)
		_ui_layer.add_child(_btn_tv)

func _toggle_tv() -> void:
	_tv_on = not _tv_on
	if _tv_video:
		if _tv_on:
			_tv_video.play()
		else:
			_tv_video.stop()
	if _tv_mat:
		if _has_tv_video and _tv_video:
			_tv_mat.albedo_texture = _tv_video.get_video_texture() if _tv_on else null
			_tv_mat.albedo_color = Color.WHITE if _tv_on else Color(0.02, 0.02, 0.03)
		else:
			_tv_mat.albedo_color = Color(0.14, 0.22, 0.38) if _tv_on else Color(0.02, 0.02, 0.03)
	if tv_light:
		tv_light.visible = _tv_on
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("ТЕЛЕВИЗОР", "ВКЛЮЧЁН" if _tv_on else "ВЫКЛЮЧЕН")

func _process(delta: float) -> void:
	_t += delta
	if not _notif_sent and _t > 4.5 and _phone != null:
		_notif_sent = true
		_phone.show_notification("Ширли", "Зацени телик над камином и напиши мне 😉", "shirley")
	if fireplace_light:
		fireplace_light.light_energy = 2.55 + sin(_t * 11.3) * 0.28 + sin(_t * 23.7) * 0.16
	if tv_light and _tv_on:
		tv_light.light_energy = 1.25 + sin(_t * 3.8) * 0.18

	var now_day_p: bool = _is_day_time()
	if now_day_p != _is_day_loaded:
		_load_room_for_time(now_day_p)

	if jason:
		var j_xz := Vector2(jason.global_position.x, jason.global_position.z)
		for i in range(_pickups.size() - 1, -1, -1):
			var pk: Dictionary = _pickups[i]
			var n: Node3D = pk["node"]
			n.rotation.y += delta * 2.2
			n.position.y = pk["base_y"] + sin(_t * 3.0 + float(i)) * 0.05
			var p_xz := Vector2(n.position.x, n.position.z)
			if j_xz.distance_to(p_xz) < 1.15:
				GameSettings.collected_pickups.append(pk["id"])
				GameSettings.add_money(pk["amount"])
				if _cash_audio:
					_cash_audio.play()
				n.queue_free()
				_pickups.remove_at(i)

		if _btn_fridge and _fridge_root:
			var d_f: float = jason.global_position.distance_to(_fridge_root.global_position)
			_btn_fridge.visible = (d_f < 2.15) or _fridge_open
			_btn_fridge.text = "ЗАКРЫТЬ ХОЛОД." if _fridge_open else "ХОЛОДИЛЬНИК"

		var d_tv: float = jason.global_position.distance_to(TV_POS)
		if _tv_on and _tv_video and _has_tv_video:
			if not _tv_video.is_playing():
				_tv_video.play()
			var vtex_live: Texture2D = _tv_video.get_video_texture()
			if vtex_live and _tv_mat:
				if _tv_mat.albedo_texture != vtex_live:
					_tv_mat.albedo_texture = vtex_live
				_tv_mat.albedo_color = Color.WHITE
			var t_att: float = clampf((d_tv - 1.5) / 8.5, 0.0, 1.0)
			_tv_video.volume_db = lerpf(0.0, -28.0, t_att)
		if _btn_tv:
			_btn_tv.visible = (d_tv < 3.6) and not _fridge_open
			_btn_tv.text = "ТВ: ВЫКЛ" if _tv_on else "ТВ: ВКЛ"

func _setup_iphone() -> void:
	_phone = IPhoneOS.new()
	_phone.phone_toggled.connect(func(opened: bool) -> void:
		if jason:
			jason.set_phone_state(opened, false)
		if _phone_3d:
			_phone_3d.visible = false
	)
	_phone.call_state_changed.connect(func(calling: bool) -> void:
		if jason:
			jason.set_phone_state(_phone.is_open, calling)
	)
	_phone.tv_toggle_requested.connect(_toggle_tv)
	_phone.sleep_requested.connect(_on_sleep_cutscene)
	add_child(_phone)

	# Attach 3D iPhone 14 Pro prop near Jason when holding phone
	var packed: PackedScene = load("res://assets/models/iphone_14_pro.glb")
	if packed and jason:
		_phone_3d = packed.instantiate()
		_phone_3d.scale = Vector3.ONE * 0.14
		_phone_3d.position = Vector3(0.22, 1.32, -0.34)
		_phone_3d.rotation_degrees = Vector3(-18.0, 180.0, 0.0)
		_phone_3d.visible = false
		jason.add_child(_phone_3d)

func _setup_music_speaker() -> void:
	var sp := MusicSpeaker.new()
	sp.name = "LivingRoomSpeaker"
	sp.position = Vector3(-1.45, -0.12, -3.55)
	sp.rotation_degrees = Vector3(0.0, 24.0, 0.0)
	sp.speaker_scale = 0.42
	sp.start_on = true
	add_child(sp)
	if jason != null:
		sp.set_target_player(jason)
