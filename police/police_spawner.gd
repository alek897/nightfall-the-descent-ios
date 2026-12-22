extends Node
class_name PoliceSpawner

## Manages active police pool (max 8 active), spawns officers from res://police/Police.tscn,
## auto-spawns patrol vehicles (2+ stars), helicopter & roadblock (4+ stars),
## wires PoliceDebugPanel signals, and broadcasts gunshot/fight sounds to nearby officers.

var config: PoliceConfig = null
var officers: Array[PoliceAI] = []
var vehicles: Array[PoliceVehicle] = []
var helicopter: PoliceHelicopter = null
var roadblock: PoliceRoadblock = null
var debug_panel: PoliceDebugPanel = null
var _police_scene: PackedScene = null
var _cone_visible: bool = false

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	if ResourceLoader.exists("res://police/Police.tscn"):
		_police_scene = load("res://police/Police.tscn") as PackedScene
	var ws := get_node_or_null("/root/WantedSystem")
	if ws != null:
		ws.stars_changed.connect(_on_stars_changed)
		ws.wanted_cleared.connect(_on_wanted_cleared)

func _voice(line_id: String) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_line"):
		vm.play_line(line_id)

func _find_player() -> Node3D:
	var sc := get_tree().current_scene
	if sc == null:
		return null
	var j := sc.find_child("Jason", true, false)
	if j is Node3D:
		return j as Node3D
	return null

func _on_stars_changed(stars: int, _is_searching: bool) -> void:
	if stars <= 0:
		_cleanup_escalation_units()
		return
	var player := _find_player()
	if player == null:
		return
	var parent_node := get_tree().current_scene if get_tree().current_scene != null else self

	# Patrol cars: 1 at 2-3 stars, 2 at 4-5 stars
	vehicles = vehicles.filter(func(v: PoliceVehicle) -> bool: return v != null and is_instance_valid(v))
	var desired_cars := 0
	if stars >= 4:
		desired_cars = 2
	elif stars >= 2:
		desired_cars = 1
	while vehicles.size() < desired_cars:
		var v := PoliceVehicle.new()
		v.setup(config, player)
		parent_node.add_child(v)
		var angle := float(vehicles.size()) * 1.9 + 0.6
		var offset := Vector3(cos(angle) * 28.0, 0.5, sin(angle) * 28.0)
		v.global_position = player.global_position + offset
		vehicles.append(v)
		_voice("car_pursuit")

	# Helicopter & Roadblock at 4-5 stars
	if stars >= 4:
		if helicopter == null or not is_instance_valid(helicopter):
			helicopter = PoliceHelicopter.new()
			helicopter.setup(player)
			parent_node.add_child(helicopter)
			helicopter.global_position = player.global_position + Vector3(16.0, 22.0, 16.0)
			_voice("heli_active")
		if roadblock == null or not is_instance_valid(roadblock):
			roadblock = PoliceRoadblock.new()
			parent_node.add_child(roadblock)
			var fwd := -player.global_transform.basis.z
			fwd.y = 0.0
			if fwd.length_squared() < 0.01:
				fwd = Vector3(0.0, 0.0, -1.0)
			roadblock.global_position = player.global_position + fwd.normalized() * 30.0
			roadblock.rotation.y = atan2(fwd.x, fwd.z)
			_voice("roadblock_up")

func _on_wanted_cleared() -> void:
	_cleanup_escalation_units()

func _cleanup_escalation_units() -> void:
	for v in vehicles:
		if v != null and is_instance_valid(v):
			v.queue_free()
	vehicles.clear()
	if helicopter != null and is_instance_valid(helicopter):
		helicopter.queue_free()
	helicopter = null
	if roadblock != null and is_instance_valid(roadblock):
		roadblock.queue_free()
	roadblock = null

func attach_debug_panel(panel: PoliceDebugPanel) -> void:
	debug_panel = panel
	debug_panel.spawn_cop_requested.connect(_on_debug_spawn)
	debug_panel.stars_requested.connect(_on_debug_stars)
	debug_panel.play_anim_requested.connect(_on_debug_play_anim)
	debug_panel.toggle_vision_cone_requested.connect(_on_debug_toggle_cone)

func spawn_officer(world_pos: Vector3, is_swat: bool = false) -> PoliceAI:
	officers = officers.filter(func(o: PoliceAI) -> bool: return o != null and is_instance_valid(o))
	if officers.size() >= config.max_active_cops or _police_scene == null:
		return null
	var cop := _police_scene.instantiate() as PoliceAI
	if cop == null:
		return null
	cop.config = config
	cop.is_swat = is_swat
	var parent_node := get_tree().current_scene if get_tree().current_scene != null else self
	parent_node.add_child(cop)
	cop.global_position = world_pos
	cop.set_debug_vision_visible(_cone_visible)
	officers.append(cop)
	return cop

func broadcast_sound(origin: Vector3, is_gunshot: bool) -> void:
	for o in officers:
		if o != null and is_instance_valid(o):
			o.hear_sound(origin, is_gunshot)

func _on_debug_spawn() -> void:
	var player := _find_player()
	var pos := Vector3(0.0, 1.0, -8.0)
	if player != null:
		pos = player.global_position + Vector3(0.0, 0.2, -10.0)
	var cop := spawn_officer(pos)
	if cop != null and debug_panel != null:
		debug_panel.set_state_text("Заспавнен коп: " + cop.get_state_name())

func _on_debug_play_anim(clip_name: String) -> void:
	for o in officers:
		if o != null and is_instance_valid(o):
			o.play_clip(clip_name)

func _on_debug_toggle_cone(enabled: bool) -> void:
	_cone_visible = enabled
	for o in officers:
		if o != null and is_instance_valid(o):
			o.set_debug_vision_visible(enabled)

func _process(_delta: float) -> void:
	if debug_panel == null or officers.is_empty():
		return
	var first := officers[0]
	if first != null and is_instance_valid(first):
		var heli_flag := " | Heli" if (helicopter != null and is_instance_valid(helicopter)) else ""
		debug_panel.set_state_text("Копов: %d | Машин: %d%s | %s | HP %d" % [officers.size(), vehicles.size(), heli_flag, first.get_state_name(), int(first.hp)])

func _on_debug_stars(lvl: int) -> void:
	var ws := get_node_or_null("/root/WantedSystem")
	if ws != null:
		ws.set_stars(lvl)
	if debug_panel != null:
		debug_panel.set_state_text("Розыск: ★%d" % lvl)
