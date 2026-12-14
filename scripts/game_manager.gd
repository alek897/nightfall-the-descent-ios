extends Node

var current_chapter: int = 0
var has_uniform: bool = false
var has_gear: bool = false

var hp: float = 100.0
var stamina: float = 100.0
var battery: float = 100.0
var ammo: int = 12
var max_ammo: int = 12
var flares: int = 2
var fuses_collected: int = 0
var fuses_needed: int = 4
var is_paused: bool = false
var cam_sensitivity: float = 1.0
var audio_enabled: bool = true

var _sfx_cache: Dictionary = {}

func _ready() -> void:
	Engine.max_fps = 60

func reset_run(chapter_idx: int) -> void:
	current_chapter = chapter_idx
	hp = 100.0
	stamina = 100.0
	battery = 100.0
	ammo = 12
	flares = 2
	fuses_collected = 0
	is_paused = false
	if chapter_idx == 0:
		has_uniform = false
		has_gear = false
	else:
		has_uniform = true
		has_gear = true

func play_sfx(wav_name: String, vol_db: float = -4.0, pitch: float = 1.0) -> void:
	if not audio_enabled:
		return
	var path := "res://assets/audio/" + wav_name
	if not _sfx_cache.has(path):
		if ResourceLoader.exists(path):
			_sfx_cache[path] = load(path)
	var stream = _sfx_cache.get(path, null)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func add_static_collisions_recursive(root: Node, skip_sky: bool = true) -> void:
	for child in root.get_children():
		var cname := child.name.to_lower()
		if skip_sky and ("sky_dome" in cname or "sky_background" in cname):
			if "sky_dome" in cname:
				child.visible = false
				continue
		if child is MeshInstance3D and child.mesh != null:
			if skip_sky and child.mesh.resource_name.to_lower().contains("sky_dome"):
				child.visible = false
				continue
			child.create_trimesh_collision()
		add_static_collisions_recursive(child, skip_sky)
