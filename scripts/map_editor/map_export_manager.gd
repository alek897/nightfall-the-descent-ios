extends Node
class_name MapExportManager

## Real runtime GLB exporter using Godot 4.3 GLTFDocument + GLTFState.
## Exports placed geometry, transforms, materials, textures, and hierarchy into user://map_editor_exports/<name>.glb.

signal export_finished(ok: bool, path: String, message: String)

const EXPORTS_DIR := "user://map_editor_exports/"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(EXPORTS_DIR)

func export_scene_to_glb(map_root: Node3D, map_name: String, custom_path: String = "") -> String:
	if map_root == null:
		emit_signal("export_finished", false, "", "Сцена карты пуста.")
		return ""

	DirAccess.make_dir_recursive_absolute(EXPORTS_DIR)
	var clean_name := map_name.strip_edges().replace(" ", "_")
	if clean_name == "":
		clean_name = "custom_map"
	var out_path := custom_path if custom_path != "" else (EXPORTS_DIR + clean_name + ".glb")
	if not out_path.to_lower().ends_with(".glb"):
		out_path += ".glb"

	var doc := GLTFDocument.new()
	var state := GLTFState.new()

	var err_append := doc.append_from_scene(map_root, state)
	if err_append != OK:
		var msg := "Ошибка сборки GLB (код %d)" % err_append
		emit_signal("export_finished", false, "", msg)
		return ""

	var err_write := doc.write_to_filesystem(state, out_path)
	if err_write != OK:
		var msg := "Ошибка записи GLB (код %d): %s" % [err_write, out_path]
		emit_signal("export_finished", false, "", msg)
		return ""

	var f := FileAccess.open(out_path, FileAccess.READ)
	var size_kb := 0
	if f != null:
		size_kb = int(f.get_length() / 1024)
		f.close()

	var ok_msg := "Экспортировано: %s (%d КБ)" % [out_path.get_file(), size_kb]
	emit_signal("export_finished", true, out_path, ok_msg)
	return out_path
