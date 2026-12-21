extends Node

signal money_changed(amount: int)

const SETTINGS_PATH := "user://nyc_settings.cfg"

# Audio
var master_volume: float = 0.85
var sfx_volume: float = 0.90
var engine_volume: float = 0.85

# Graphics & Performance
var graphics_quality: int = 1 # 0=Low, 1=Medium, 2=High
var target_fps: int = 60      # 30 or 60
var shadows_enabled: bool = true
var adaptive_resolution: bool = true
var _fps_sample_timer: float = 0.0
var _fps_accum: float = 0.0
var _fps_frames: int = 0
var _dyn_scale: float = 0.88

# Controls & Sensitivity
var cam_sensitivity: float = 1.0
var steer_sensitivity: float = 1.0
var invert_y: bool = false

# Saved custom touch-button positions (key -> Vector2)
var button_positions: Dictionary = {}

# Scene routing & runtime state (required by HUD, LivingRoom, Jason, iPhone, Minimap)
var next_scene_path: String = "res://scenes/LivingRoom.tscn"
var money: int = 3500
var game_minutes: float = 1190.0 # 19:50 default evening start
var collected_pickups: Array = []
var pending_crash_report: String = ""
var _last_stage: String = ""

var char_stats: Dictionary = {
	"energy": 100.0,
	"stamina": 100.0,
	"money": 3500,
}

func _ready() -> void:
	load_settings()
	apply_all()

func get_speed_mult(_idx: int = 0) -> float:
	return 1.0

func set_stage(stage: String) -> void:
	_last_stage = stage

func clear_crash_report() -> void:
	pending_crash_report = ""

func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	char_stats["money"] = money
	emit_signal("money_changed", money)

func advance_time(mins: float) -> void:
	game_minutes = fposmod(game_minutes + mins, 1440.0)

func get_time_string() -> String:
	var total: int = int(floor(fposmod(game_minutes, 1440.0)))
	var h: int = int(total / 60)
	var m: int = total % 60
	return "%02d:%02d" % [h, m]

func apply_all() -> void:
	apply_volume()
	apply_graphics()

func apply_volume(val: float = -1.0) -> void:
	if val >= 0.0:
		master_volume = clampf(val, 0.0, 1.0)
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		if master_volume <= 0.01:
			AudioServer.set_bus_mute(bus_idx, true)
		else:
			AudioServer.set_bus_mute(bus_idx, false)
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(clampf(master_volume, 0.01, 1.0)))

func apply_graphics() -> void:
	Engine.max_fps = target_fps
	var vp: Viewport = get_viewport()
	if vp != null:
		if graphics_quality == 0:
			vp.scaling_3d_scale = 0.72
			vp.msaa_3d = Viewport.MSAA_DISABLED
		elif graphics_quality == 1:
			vp.scaling_3d_scale = 0.88
			vp.msaa_3d = Viewport.MSAA_2X
		else:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X

func save_button_position(btn_key: String, pos: Vector2) -> void:
	button_positions[btn_key] = pos
	save_settings()

func reset_button_positions() -> void:
	button_positions.clear()
	save_settings()

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "engine_volume", engine_volume)
	cfg.set_value("graphics", "quality", graphics_quality)
	cfg.set_value("graphics", "target_fps", target_fps)
	cfg.set_value("graphics", "shadows", shadows_enabled)
	cfg.set_value("controls", "cam_sensitivity", cam_sensitivity)
	cfg.set_value("controls", "steer_sensitivity", steer_sensitivity)
	cfg.set_value("controls", "invert_y", invert_y)
	for k in button_positions.keys():
		var p: Vector2 = button_positions[k]
		cfg.set_value("buttons", String(k), [p.x, p.y])
	cfg.save(SETTINGS_PATH)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	sfx_volume = float(cfg.get_value("audio", "sfx_volume", sfx_volume))
	engine_volume = float(cfg.get_value("audio", "engine_volume", engine_volume))
	graphics_quality = int(cfg.get_value("graphics", "quality", graphics_quality))
	target_fps = int(cfg.get_value("graphics", "target_fps", target_fps))
	shadows_enabled = bool(cfg.get_value("graphics", "shadows", shadows_enabled))
	cam_sensitivity = float(cfg.get_value("controls", "cam_sensitivity", cam_sensitivity))
	steer_sensitivity = float(cfg.get_value("controls", "steer_sensitivity", steer_sensitivity))
	invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
	button_positions.clear()
	if cfg.has_section("buttons"):
		for k in cfg.get_section_keys("buttons"):
			var arr = cfg.get_value("buttons", k, null)
			if arr is Array and arr.size() == 2:
				button_positions[String(k)] = Vector2(float(arr[0]), float(arr[1]))

func _process(delta: float) -> void:
	if not adaptive_resolution:
		return
	_fps_sample_timer += delta
	_fps_accum += delta
	_fps_frames += 1
	if _fps_sample_timer >= 1.5 and _fps_frames > 0:
		var avg_fps: float = float(_fps_frames) / maxf(0.01, _fps_accum)
		_fps_sample_timer = 0.0
		_fps_accum = 0.0
		_fps_frames = 0
		var vp: Viewport = get_viewport()
		if vp == null:
			return
		var min_sc: float = 0.65 if graphics_quality == 0 else (0.76 if graphics_quality == 1 else 0.85)
		var max_sc: float = 0.82 if graphics_quality == 0 else (0.92 if graphics_quality == 1 else 1.0)
		var goal_fps: float = float(target_fps)
		if avg_fps < goal_fps * 0.82:
			_dyn_scale = maxf(min_sc, _dyn_scale - 0.04)
			vp.scaling_3d_scale = _dyn_scale
		elif avg_fps > goal_fps * 0.96 and _dyn_scale < max_sc:
			_dyn_scale = minf(max_sc, _dyn_scale + 0.02)
			vp.scaling_3d_scale = _dyn_scale
