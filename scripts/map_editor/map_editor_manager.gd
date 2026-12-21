extends Node3D
class_name MapEditorManager

## Central coordinator for the embedded 3D Map Editor in New York Crimes (Godot 4.3, iPhone).
## Wires all 12 modular controllers, handles autosave, real GLB import/export,
## Environment presets, and live Play Test Mode spawning the existing Jason & Ford F-150 Raptor.

var current_map_name: String = "My_NYC_Map"
var env_state: Dictionary = {
	"time_of_day": 18.5,
	"fog_density": 0.008,
	"ambient_energy": 1.0,
	"sun_energy": 2.2,
	"sky_mood": "sunset", # sunset, day, night
}

var world_root: Node3D = null
var objects_root: Node3D = null
var roads_root: Node3D = null
var editor_cam: Camera3D = null
var sun_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null

var import_mgr: MapImportManager = null
var export_mgr: MapExportManager = null
var save_mgr: MapSaveManager = null
var physics_mgr: MapPhysicsManager = null
var undo_redo: MapUndoRedoManager = null
var object_mgr: MapObjectManager = null
var selection_ctrl: MapSelectionController = null
var transform_ctrl: MapTransformController = null
var camera_ctrl: MapCameraController = null
var terrain_ed: MapTerrainEditor = null
var road_ed: MapRoadEditor = null
var ui: MapEditorUI = null

# Play Test state
var is_play_testing: bool = false
var _playtest_root: Node3D = null
var _return_btn: Button = null
var _playtest_layer: CanvasLayer = null

var _autosave_timer: float = 0.0
var _tap_start_pos: Vector2 = Vector2.ZERO
var _tap_moved: bool = false

func _ready() -> void:
	Engine.max_fps = 60
	_build_world_root()
	_build_modules()
	_apply_environment()
	_restore_last_or_seed()

func _build_world_root() -> void:
	world_root = Node3D.new()
	world_root.name = "EditorWorld"
	add_child(world_root)

	objects_root = Node3D.new()
	objects_root.name = "PlacedObjects"
	world_root.add_child(objects_root)

	roads_root = Node3D.new()
	roads_root.name = "Roads"
	world_root.add_child(roads_root)

	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world_env.environment = env
	world_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	sun_light.rotation_degrees = Vector3(-32.0, 140.0, 0.0)
	world_root.add_child(sun_light)

	editor_cam = Camera3D.new()
	editor_cam.current = true
	editor_cam.fov = 56.0
	world_root.add_child(editor_cam)

func _build_modules() -> void:
	import_mgr = MapImportManager.new()
	import_mgr.name = "MapImportManager"
	add_child(import_mgr)

	export_mgr = MapExportManager.new()
	export_mgr.name = "MapExportManager"
	add_child(export_mgr)

	save_mgr = MapSaveManager.new()
	save_mgr.name = "MapSaveManager"
	add_child(save_mgr)

	physics_mgr = MapPhysicsManager.new()
	physics_mgr.name = "MapPhysicsManager"
	add_child(physics_mgr)

	undo_redo = MapUndoRedoManager.new()
	undo_redo.name = "MapUndoRedoManager"
	add_child(undo_redo)

	object_mgr = MapObjectManager.new()
	object_mgr.name = "MapObjectManager"
	add_child(object_mgr)
	object_mgr.setup(objects_root, import_mgr, physics_mgr)

	selection_ctrl = MapSelectionController.new()
	selection_ctrl.name = "MapSelectionController"
	add_child(selection_ctrl)
	selection_ctrl.setup(object_mgr, world_root)

	transform_ctrl = MapTransformController.new()
	transform_ctrl.name = "MapTransformController"
	add_child(transform_ctrl)
	transform_ctrl.setup(selection_ctrl, object_mgr, undo_redo, world_root)

	camera_ctrl = MapCameraController.new()
	camera_ctrl.name = "MapCameraController"
	add_child(camera_ctrl)
	camera_ctrl.setup(editor_cam)

	terrain_ed = MapTerrainEditor.new()
	terrain_ed.name = "MapTerrainEditor"
	add_child(terrain_ed)
	terrain_ed.setup(world_root)

	road_ed = MapRoadEditor.new()
	road_ed.name = "MapRoadEditor"
	add_child(road_ed)
	road_ed.setup(roads_root)

	ui = MapEditorUI.new()
	ui.name = "MapEditorUI"
	add_child(ui)
	ui.setup(self)

func _restore_last_or_seed() -> void:
	var auto := save_mgr.load_autosave()
	if not auto.is_empty() and (auto.get("objects", []) as Array).size() > 0:
		apply_map_payload(auto)
		ui.set_status("Восстановлена автосохранённая сессия")
	else:
		road_ed.add_road_segment(Vector3(0.0, 0.0, 0.0), 32.0, 9.0, 0.0, true, false)
		ui.set_status("Готов к работе • выберите модель или импортируйте GLB")

func _apply_environment() -> void:
	if world_env == null or sun_light == null:
		return
	var env := world_env.environment
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
	var mood := String(env_state.get("sky_mood", "sunset"))
	if mood == "day":
		sky_mat.sky_top_color = Color(0.18, 0.44, 0.86)
		sky_mat.sky_horizon_color = Color(0.76, 0.86, 0.96)
		sun_light.light_color = Color(1.0, 0.97, 0.90)
		sun_light.rotation_degrees = Vector3(-52.0, 120.0, 0.0)
	elif mood == "night":
		sky_mat.sky_top_color = Color(0.02, 0.03, 0.08)
		sky_mat.sky_horizon_color = Color(0.08, 0.10, 0.22)
		sun_light.light_color = Color(0.45, 0.58, 0.96)
		sun_light.rotation_degrees = Vector3(-35.0, -40.0, 0.0)
	else:
		sky_mat.sky_top_color = Color(0.12, 0.12, 0.34)
		sky_mat.sky_horizon_color = Color(0.98, 0.44, 0.32)
		sun_light.light_color = Color(1.0, 0.64, 0.38)
		sun_light.rotation_degrees = Vector3(-16.0, 145.0, 0.0)
	env.ambient_light_energy = float(env_state.get("ambient_energy", 1.0))
	sun_light.light_energy = float(env_state.get("sun_energy", 2.2))
	env.fog_enabled = float(env_state.get("fog_density", 0.008)) > 0.0005
	env.fog_density = float(env_state.get("fog_density", 0.008))

func set_sky_mood(mood: String) -> void:
	env_state["sky_mood"] = mood
	_apply_environment()

func adjust_fog(delta: float) -> void:
	env_state["fog_density"] = clampf(float(env_state.get("fog_density", 0.008)) + delta, 0.0, 0.04)
	_apply_environment()

func build_map_payload() -> Dictionary:
	return {
		"map_name": current_map_name,
		"objects": object_mgr.serialize_all(),
		"terrain": terrain_ed.serialize(),
		"roads": road_ed.serialize(),
		"environment": env_state.duplicate(true),
	}

func apply_map_payload(data: Dictionary) -> void:
	current_map_name = String(data.get("map_name", "Loaded_Map"))
	if data.has("environment") and data["environment"] is Dictionary:
		env_state = (data["environment"] as Dictionary).duplicate(true)
	_apply_environment()
	terrain_ed.deserialize(data.get("terrain", {}))
	road_ed.deserialize(data.get("roads", []))
	object_mgr.load_all(data.get("objects", []))
	selection_ctrl.clear_selection()
	undo_redo.clear()
	if ui != null:
		ui.refresh_header()

func create_new_map() -> void:
	current_map_name = "Map_" + str(int(Time.get_unix_time_from_system()) % 10000)
	object_mgr.clear_all()
	road_ed.clear_roads()
	terrain_ed.flatten_all()
	selection_ctrl.clear_selection()
	undo_redo.clear()
	ui.refresh_header()
	ui.set_status("Создана новая карта: " + current_map_name)

func save_current_map() -> bool:
	var ok := save_mgr.save_map(current_map_name, build_map_payload())
	ui.set_status("Карта сохранена" if ok else "Ошибка сохранения карты")
	return ok

func export_current_map_glb() -> String:
	var export_root := Node3D.new()
	export_root.name = current_map_name
	add_child(export_root)

	# Clone placed objects + terrain + roads into a clean export root
	var t_dup := terrain_ed.terrain_node.duplicate() as Node3D
	if t_dup != null:
		var tc := t_dup.get_node_or_null("TerrainCollider")
		if tc != null: tc.free()
		export_root.add_child(t_dup)
	var r_dup := roads_root.duplicate() as Node3D
	if r_dup != null:
		export_root.add_child(r_dup)
	var o_dup := objects_root.duplicate() as Node3D
	if o_dup != null:
		export_root.add_child(o_dup)

	var path := export_mgr.export_scene_to_glb(export_root, current_map_name)
	export_root.queue_free()
	return path

func start_play_test() -> void:
	if is_play_testing:
		return
	save_mgr.autosave(build_map_payload())
	is_play_testing = true
	camera_ctrl.active = false
	ui.visible = false
	editor_cam.current = false

	_playtest_root = Node3D.new()
	_playtest_root.name = "PlayTestActors"
	world_root.add_child(_playtest_root)

	# Spawn real playable Jason using existing project script
	if ResourceLoader.exists("res://scripts/jason_controller.gd"):
		var j := CharacterBody3D.new()
		j.name = "Jason"
		j.set_script(load("res://scripts/jason_controller.gd"))
		j.position = Vector3(0.0, 1.2, 4.0)
		_playtest_root.add_child(j)

	# Spawn real drivable Ford F-150 Raptor using existing project script
	if ResourceLoader.exists("res://scripts/gta_vehicle.gd"):
		var v := CharacterBody3D.new()
		v.name = "FordRaptor"
		v.set_script(load("res://scripts/gta_vehicle.gd"))
		v.position = Vector3(3.5, 1.1, 0.0)
		_playtest_root.add_child(v)

	# Floating Return to Editor button
	_playtest_layer = CanvasLayer.new()
	_playtest_layer.layer = 50
	add_child(_playtest_layer)
	_return_btn = Button.new()
	_return_btn.text = "← Вернуться в редактор"
	_return_btn.position = Vector2(28, 22)
	_return_btn.size = Vector2(190, 38)
	_return_btn.focus_mode = Control.FOCUS_NONE
	_return_btn.pressed.connect(stop_play_test)
	_playtest_layer.add_child(_return_btn)

func stop_play_test() -> void:
	if not is_play_testing:
		return
	is_play_testing = false
	if _playtest_root != null:
		_playtest_root.queue_free()
		_playtest_root = null
	if _playtest_layer != null:
		_playtest_layer.queue_free()
		_playtest_layer = null
	editor_cam.current = true
	camera_ctrl.active = true
	ui.visible = true
	ui.set_status("Возврат в редактор — все изменения сохранены")

func _unhandled_input(event: InputEvent) -> void:
	if is_play_testing:
		return
	camera_ctrl.handle_input(event)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and st.index == 0:
			_tap_start_pos = st.position
			_tap_moved = false
		elif not st.pressed and st.index == 0 and not _tap_moved:
			selection_ctrl.try_pick_at_screen_pos(editor_cam, st.position)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == 0 and sd.position.distance_to(_tap_start_pos) > 12.0:
			_tap_moved = true

func _process(delta: float) -> void:
	if is_play_testing:
		return
	_autosave_timer += delta
	if _autosave_timer >= 25.0:
		_autosave_timer = 0.0
		save_mgr.autosave(build_map_payload())

func return_to_main_menu() -> void:
	save_mgr.autosave(build_map_payload())
	GameSettings.next_scene_path = "res://scenes/MainMenu.tscn"
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
