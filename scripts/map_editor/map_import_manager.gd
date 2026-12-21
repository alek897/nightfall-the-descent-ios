extends Node
class_name MapImportManager

## Real runtime GLB importer using Godot 4.3 GLTFDocument + GLTFState.
## Maintains persistent user library + built-in starter catalog referencing existing project GLBs.

signal library_changed()
signal import_error(msg: String)
signal import_warning(msg: String)

const LIBRARY_PATH := "user://map_editor_library.json"
const MODELS_DIR := "user://map_editor_models/"
const HEAVY_FILE_MB := 25.0

const CATEGORIES := [
	"All", "Buildings", "Houses", "Roads", "Vehicles",
	"Trees", "Nature", "Furniture", "Props", "Characters", "Custom",
]

var library: Array[Dictionary] = []

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(MODELS_DIR)
	load_library()

func load_library() -> void:
	library.clear()
	# Built-in verified starter models from the existing project
	var builtins := [
		{"id": "builtin_raptor", "name": "Ford F-150 Raptor", "path": "res://assets/models/ford_f150_raptor.glb", "category": "Vehicles", "size_mb": 23.1, "dims": "2.2x1.9x5.9м", "builtin": true},
		{"id": "builtin_store", "name": "Магазин 24/7", "path": "res://assets/models/gta_store.glb", "category": "Buildings", "size_mb": 1.3, "dims": "12x5x10м", "builtin": true},
		{"id": "builtin_house", "name": "Дом (Sweet House)", "path": "res://assets/models/sweet_house.glb", "category": "Houses", "size_mb": 7.6, "dims": "14x7x12м", "builtin": true},
		{"id": "builtin_fridge", "name": "Холодильник ЗИЛ", "path": "res://assets/models/fridge_zil.glb", "category": "Furniture", "size_mb": 4.4, "dims": "0.7x1.7x0.7м", "builtin": true},
		{"id": "builtin_speaker", "name": "Колонка", "path": "res://assets/models/speaker.glb", "category": "Props", "size_mb": 2.4, "dims": "0.5x0.9x0.5м", "builtin": true},
		{"id": "builtin_jason", "name": "Джейсон", "path": "res://assets/models/jason_duval.glb", "category": "Characters", "size_mb": 11.8, "dims": "0.6x1.8x0.4м", "builtin": true},
		{"id": "builtin_palm", "name": "Пальма (процед.)", "path": "builtin://palm", "category": "Trees", "size_mb": 0.0, "dims": "2.8x6.8x2.8м", "builtin": true},
		{"id": "builtin_lamp", "name": "Фонарь (процед.)", "path": "builtin://lamp", "category": "Props", "size_mb": 0.0, "dims": "0.6x5.2x0.6м", "builtin": true},
		{"id": "builtin_rock", "name": "Камень (процед.)", "path": "builtin://rock", "category": "Nature", "size_mb": 0.0, "dims": "1.6x1.1x1.4м", "builtin": true},
		{"id": "builtin_cube", "name": "Блок стены", "path": "builtin://wall_block", "category": "Buildings", "size_mb": 0.0, "dims": "4.0x3.0x0.5м", "builtin": true},
	]
	for b in builtins:
		library.append(b)

	if not FileAccess.file_exists(LIBRARY_PATH):
		return
	var f := FileAccess.open(LIBRARY_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Array:
		for item in parsed:
			if item is Dictionary and FileAccess.file_exists(String(item.get("path", ""))):
				library.append(item as Dictionary)

func save_library() -> void:
	var user_only: Array = []
	for it in library:
		if not bool(it.get("builtin", false)):
			user_only.append(it)
	var f := FileAccess.open(LIBRARY_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(user_only, "\t"))
	f.close()

func import_glb_file(source_path: String, category: String = "Custom") -> Dictionary:
	if not FileAccess.file_exists(source_path):
		emit_signal("import_error", "Файл не найден: " + source_path)
		return {}
	if not source_path.to_lower().ends_with(".glb") and not source_path.to_lower().ends_with(".gltf"):
		emit_signal("import_error", "Поддерживаются только файлы .glb / .gltf")
		return {}

	var src_f := FileAccess.open(source_path, FileAccess.READ)
	if src_f == null:
		emit_signal("import_error", "Не удалось открыть файл для чтения")
		return {}
	var file_bytes: int = int(src_f.get_length())
	src_f.close()
	var size_mb: float = float(file_bytes) / (1024.0 * 1024.0)
	if size_mb > HEAVY_FILE_MB:
		emit_signal("import_warning", "Тяжёлая модель (%.1f МБ). Возможна просадка FPS на iPhone." % size_mb)

	# Validate with real Godot 4.3 GLTFDocument runtime loader
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(source_path, state)
	if err != OK:
		emit_signal("import_error", "Ошибка чтения GLB (код %d). Проверьте целостность файла." % err)
		return {}

	var test_node := doc.generate_scene(state)
	if test_node == null:
		emit_signal("import_error", "GLB загружен, но не содержит 3D-сцены.")
		return {}

	var aabb := _compute_aabb(test_node)
	var dims := "%.1fx%.1fx%.1fм" % [aabb.size.x, aabb.size.y, aabb.size.z]
	test_node.queue_free()

	# Copy into persistent user://map_editor_models/
	DirAccess.make_dir_recursive_absolute(MODELS_DIR)
	var base := source_path.get_file()
	var dst_path := MODELS_DIR + base
	if source_path != dst_path:
		var r := FileAccess.open(source_path, FileAccess.READ)
		var w := FileAccess.open(dst_path, FileAccess.WRITE)
		if r != null and w != null:
			w.store_buffer(r.get_buffer(r.get_length()))
			r.close()
			w.close()

	var entry := {
		"id": "usr_" + str(int(Time.get_unix_time_from_system())) + "_" + str(randi() % 999),
		"name": base.get_basename(),
		"path": dst_path,
		"category": category if category in CATEGORIES else "Custom",
		"size_mb": snapped(size_mb, 0.01),
		"dims": dims,
		"builtin": false,
	}
	library.append(entry)
	save_library()
	emit_signal("library_changed")
	return entry

func remove_library_item(item_id: String) -> bool:
	for i in range(library.size()):
		if String(library[i].get("id", "")) == item_id:
			if bool(library[i].get("builtin", false)):
				return false
			var p := String(library[i].get("path", ""))
			if p.begins_with(MODELS_DIR) and FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
			library.remove_at(i)
			save_library()
			emit_signal("library_changed")
			return true
	return false

func instantiate_model(path: String) -> Node3D:
	if path.begins_with("builtin://"):
		return _build_procedural_asset(path.replace("builtin://", ""))
	if path.begins_with("res://"):
		if not ResourceLoader.exists(path):
			return null
		var sc := load(path) as PackedScene
		if sc == null:
			return null
		return sc.instantiate() as Node3D
	# Runtime user:// GLB load via GLTFDocument
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		return null
	return doc.generate_scene(state) as Node3D

func _build_procedural_asset(kind: String) -> Node3D:
	var root := Node3D.new()
	if kind == "palm":
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color(0.28, 0.18, 0.12)
		var trunk := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.13
		cm.bottom_radius = 0.25
		cm.height = 6.2
		cm.material = tm
		trunk.mesh = cm
		trunk.position.y = 3.1
		root.add_child(trunk)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.10, 0.36, 0.14)
		for i in range(6):
			var fr := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.45, 0.08, 2.7)
			bm.material = fm
			fr.mesh = bm
			fr.position = Vector3(sin(float(i) * TAU / 6.0) * 1.2, 6.0, cos(float(i) * TAU / 6.0) * 1.2)
			fr.rotation = Vector3(0.32, float(i) * TAU / 6.0, 0.0)
			root.add_child(fr)
	elif kind == "lamp":
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.18, 0.19, 0.22)
		pm.metallic = 0.6
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.10
		cm.height = 5.0
		cm.material = pm
		pole.mesh = cm
		pole.position.y = 2.5
		root.add_child(pole)
		var bm := StandardMaterial3D.new()
		bm.emission_enabled = true
		bm.emission = Color(1.0, 0.84, 0.50)
		bm.emission_energy_multiplier = 3.0
		var head := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.material = bm
		head.mesh = sm
		head.position = Vector3(0.0, 5.1, 0.0)
		root.add_child(head)
	elif kind == "rock":
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(0.42, 0.40, 0.38)
		rm.roughness = 0.92
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.72
		sm.height = 1.05
		sm.material = rm
		m.mesh = sm
		m.position.y = 0.45
		m.scale = Vector3(1.2, 0.78, 1.0)
		root.add_child(m)
	else:
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.76, 0.78, 0.82)
		wm.roughness = 0.78
		var wall := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(4.0, 3.0, 0.5)
		bx.material = wm
		wall.mesh = bx
		wall.position.y = 1.5
		root.add_child(wall)
	return root

func _compute_aabb(node: Node) -> AABB:
	var result := AABB(Vector3.ZERO, Vector3.ONE)
	var first := true
	for child in _collect_meshes(node):
		var a: AABB = child.get_aabb()
		if first:
			result = a
			first = false
		else:
			result = result.merge(a)
	return result

func _collect_meshes(node: Node) -> Array[MeshInstance3D]:
	var arr: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		arr.append(node as MeshInstance3D)
	for c in node.get_children():
		arr.append_array(_collect_meshes(c))
	return arr
