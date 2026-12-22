extends Node
class_name PoliceSpawner

## Manages active police pool (max 8 active), spawns officers from res://police/Police.tscn,
## wires PoliceDebugPanel signals, and broadcasts gunshot/fight sounds to nearby officers.

var config: PoliceConfig = null
var officers: Array[PoliceAI] = []
var debug_panel: PoliceDebugPanel = null
var _police_scene: PackedScene = null
var _cone_visible: bool = false

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	if ResourceLoader.exists("res://police/Police.tscn"):
		_police_scene = load("res://police/Police.tscn") as PackedScene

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
	var sc := get_tree().current_scene
	var pos := Vector3(0.0, 1.0, -8.0)
	if sc != null:
		var j := sc.find_child("Jason", true, false)
		if j is Node3D:
			pos = (j as Node3D).global_position + Vector3(0.0, 0.2, -10.0)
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
		debug_panel.set_state_text("Копов: %d | %s | HP %d" % [officers.size(), first.get_state_name(), int(first.hp)])

func _on_debug_stars(lvl: int) -> void:
	var ws := get_node_or_null("/root/WantedSystem")
	if ws != null:
		ws.set_stars(lvl)
	if debug_panel != null:
		debug_panel.set_state_text("Розыск: ★%d" % lvl)
