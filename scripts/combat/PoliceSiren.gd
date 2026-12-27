extends Node
## Полицейские сирены вокруг игрока, пока он в розыске.

var player: Node3D = null
var _a: AudioStreamPlayer3D = null
var _b: AudioStreamPlayer3D = null
var _t: float = 0.0
var _level: float = 0.0

func _ready() -> void:
	_a = _make("siren_wail")
	_b = _make("siren_yelp")

func _make(sound: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = AudioManager.make_loop(sound)
	p.unit_size = 14.0
	p.max_distance = 160.0
	p.volume_db = -60.0
	add_child(p)
	return p

func _process(delta: float) -> void:
	if player == null or _a.stream == null:
		return
	var stars: int = int(player.get("wanted_stars"))
	var on: bool = stars > 0 and not bool(player.get("is_dead"))
	_level = move_toward(_level, 1.0 if on else 0.0, delta * 0.45)
	if _level <= 0.0:
		_a.stop()
		_b.stop()
		return
	_t += delta
	var radius: float = lerpf(55.0, 24.0, clampf(float(stars) / 5.0, 0.0, 1.0))
	var vol: float = linear_to_db(maxf(_level, 0.001)) - 9.0
	_place(_a, _t * 0.13, radius, vol)
	if stars >= 3:
		_place(_b, -_t * 0.17 + 2.4, radius * 1.2, vol - 3.0 if fmod(_t, 7.0) < 3.0 else -60.0)
	else:
		_b.stop()

func _place(p: AudioStreamPlayer3D, ang: float, radius: float, vol: float) -> void:
	if p.stream == null:
		return
	p.global_position = player.global_position + Vector3(cos(ang) * radius, 2.0, sin(ang) * radius)
	p.volume_db = vol
	if not p.playing:
		p.play()
