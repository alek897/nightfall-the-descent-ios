extends Node

const SETTINGS_PATH := "user://settings.cfg"

# Default Video settings
const DEFAULT_VIDEO_QUALITY := 2        # 0=Низкое, 1=Среднее, 2=Высокое, 3=УЛЬТРА
const DEFAULT_FPS_INDEX := 1            # 0=30, 1=60, 2=90, 3=Макс
const DEFAULT_DRAW_DISTANCE := 85.0     # 30..100%
const DEFAULT_SHADOWS_REFLECTIONS := true
const DEFAULT_MOTION_BLUR := false

# Default Control settings
const DEFAULT_LOOK_SENSITIVITY := 60.0  # 10..100%
const DEFAULT_CONTROL_SCHEME := 0       # 0=Сенсор, 1=Геймпад
const DEFAULT_AUTO_AIM := true

# Default Shop & Wardrobe state
const DEFAULT_PLAYER_MONEY := 0
const DEFAULT_OWNS_HOODY := false
const DEFAULT_OWNS_CAP := false
const DEFAULT_OWNS_UNIFORM := false
const DEFAULT_OWNS_GLASSES := false
const DEFAULT_EQUIPPED_HOODY := false
const DEFAULT_EQUIPPED_CAP := false
const DEFAULT_EQUIPPED_UNIFORM := false
const DEFAULT_EQUIPPED_GLASSES := false

# Active settings
var video_quality: int = DEFAULT_VIDEO_QUALITY
var fps_index: int = DEFAULT_FPS_INDEX
var draw_distance: float = DEFAULT_DRAW_DISTANCE
var shadows_reflections: bool = DEFAULT_SHADOWS_REFLECTIONS
var motion_blur: bool = DEFAULT_MOTION_BLUR

var look_sensitivity: float = DEFAULT_LOOK_SENSITIVITY
var control_scheme: int = DEFAULT_CONTROL_SCHEME
var auto_aim: bool = DEFAULT_AUTO_AIM

var player_money: int = DEFAULT_PLAYER_MONEY
var owns_hoody: bool = DEFAULT_OWNS_HOODY
var skin: String = ""
var owned_skins: Array = []
var items:Array=[]
var worn:Array=[]
var owns_pm := false
var pm_ammo := 0
var owns_cap: bool = DEFAULT_OWNS_CAP
var owns_uniform: bool = DEFAULT_OWNS_UNIFORM
var owns_glasses: bool = DEFAULT_OWNS_GLASSES
var equipped_hoody: bool = DEFAULT_EQUIPPED_HOODY
var equipped_cap: bool = DEFAULT_EQUIPPED_CAP
var equipped_uniform: bool = DEFAULT_EQUIPPED_UNIFORM
var equipped_glasses: bool = DEFAULT_EQUIPPED_GLASSES

# Persistent subtle parallax offset shared seamlessly between scenes
var parallax_offset: Vector2 = Vector2.ZERO

signal settings_changed

func _ready() -> void:
	load_settings()
	apply_settings()

func reset_to_defaults() -> void:
	video_quality = DEFAULT_VIDEO_QUALITY
	fps_index = DEFAULT_FPS_INDEX
	draw_distance = DEFAULT_DRAW_DISTANCE
	shadows_reflections = DEFAULT_SHADOWS_REFLECTIONS
	motion_blur = DEFAULT_MOTION_BLUR

	look_sensitivity = DEFAULT_LOOK_SENSITIVITY
	control_scheme = DEFAULT_CONTROL_SCHEME
	auto_aim = DEFAULT_AUTO_AIM

func apply_settings() -> void:
	var fps_values := [30, 60, 90, 0]
	var clamped_fps_idx: int = clampi(fps_index, 0, fps_values.size() - 1)
	Engine.max_fps = fps_values[clamped_fps_idx]

	var scales := [0.65, 0.78, 0.90, 1.0]
	var clamped_q: int = clampi(video_quality, 0, scales.size() - 1)
	# на телефоне 3D рендерится ниже разрешения экрана (интерфейс остаётся чётким)
	if OS.has_feature("mobile"):
		scales = [0.55, 0.65, 0.75, 0.85]
	if OS.has_feature("ios") and OS.get_model_name() in ["iPhone10,3","iPhone10,6","iPhone X"]:
		scales = [0.50,0.56,0.62,0.70]
		Engine.max_fps = 30 if clamped_fps_idx == 0 else 60
	get_viewport().scaling_3d_scale = scales[clamped_q]

	settings_changed.emit()

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", video_quality)
	cfg.set_value("video", "fps_index", fps_index)
	cfg.set_value("video", "draw_distance", draw_distance)
	cfg.set_value("video", "shadows_reflections", shadows_reflections)
	cfg.set_value("video", "motion_blur", motion_blur)

	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("controls", "control_scheme", control_scheme)
	cfg.set_value("controls", "auto_aim", auto_aim)

	cfg.set_value("shop", "player_money", player_money)
	cfg.set_value("shop", "money_version", 2)
	cfg.set_value("shop", "owns_hoody", owns_hoody)
	cfg.set_value("shop", "skin", skin)
	cfg.set_value("shop", "owned_skins", owned_skins)
	cfg.set_value("shop", "owns_cap", owns_cap)
	cfg.set_value("shop", "owns_uniform", owns_uniform)
	cfg.set_value("shop", "owns_glasses", owns_glasses)
	cfg.set_value("inv", "owns_pm", owns_pm)
	cfg.set_value("inv", "pm_ammo", pm_ammo)
	cfg.set_value("shop", "equipped_hoody", equipped_hoody)
	cfg.set_value("shop", "equipped_cap", equipped_cap)
	cfg.set_value("shop", "equipped_uniform", equipped_uniform)
	cfg.set_value("shop", "equipped_glasses", equipped_glasses)

	cfg.set_value("gear","items",items)
	cfg.set_value("gear","worn",worn)
	cfg.save(SETTINGS_PATH)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	video_quality = int(cfg.get_value("video", "quality", DEFAULT_VIDEO_QUALITY))
	fps_index = int(cfg.get_value("video", "fps_index", DEFAULT_FPS_INDEX))
	draw_distance = float(cfg.get_value("video", "draw_distance", DEFAULT_DRAW_DISTANCE))
	shadows_reflections = bool(cfg.get_value("video", "shadows_reflections", DEFAULT_SHADOWS_REFLECTIONS))
	motion_blur = bool(cfg.get_value("video", "motion_blur", DEFAULT_MOTION_BLUR))

	look_sensitivity = float(cfg.get_value("controls", "look_sensitivity", DEFAULT_LOOK_SENSITIVITY))
	control_scheme = int(cfg.get_value("controls", "control_scheme", DEFAULT_CONTROL_SCHEME))
	auto_aim = bool(cfg.get_value("controls", "auto_aim", DEFAULT_AUTO_AIM))

	player_money = int(cfg.get_value("shop", "player_money", DEFAULT_PLAYER_MONEY))
	owns_hoody = bool(cfg.get_value("shop", "owns_hoody", DEFAULT_OWNS_HOODY))
	skin = String(cfg.get_value("shop", "skin", ""))
	items=cfg.get_value("gear","items",[])
	worn=cfg.get_value("gear","worn",[])
	owned_skins = cfg.get_value("shop", "owned_skins", [])
	owns_pm = bool(cfg.get_value("inv", "owns_pm", false))
	pm_ammo = int(cfg.get_value("inv", "pm_ammo", 0))
	owns_cap = bool(cfg.get_value("shop", "owns_cap", DEFAULT_OWNS_CAP))
	owns_uniform = bool(cfg.get_value("shop", "owns_uniform", DEFAULT_OWNS_UNIFORM))
	owns_glasses = bool(cfg.get_value("shop", "owns_glasses", DEFAULT_OWNS_GLASSES))
	equipped_hoody = bool(cfg.get_value("shop", "equipped_hoody", DEFAULT_EQUIPPED_HOODY))
	equipped_cap = bool(cfg.get_value("shop", "equipped_cap", DEFAULT_EQUIPPED_CAP))
	equipped_uniform = bool(cfg.get_value("shop", "equipped_uniform", DEFAULT_EQUIPPED_UNIFORM))
	equipped_glasses = bool(cfg.get_value("shop", "equipped_glasses", DEFAULT_EQUIPPED_GLASSES))
	if int(cfg.get_value("shop", "money_version", 1)) < 2:
		player_money = DEFAULT_PLAYER_MONEY  # разовый сброс старого стартового баланса
		save_settings()
	if not owns_cap:
		equipped_cap = false
	if not owns_uniform:
		equipped_uniform = false
	if not owns_glasses:
		equipped_glasses = false
	if not owns_hoody:
		equipped_hoody = false

func format_rubles(amount: int) -> String:
	var s := str(absi(amount))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return ("₽ -" + out) if amount < 0 else ("₽ " + out)
