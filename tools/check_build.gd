extends Node
# Проверка перед экспортом: все скрипты, сцены и модели должны загружаться.
var bad: Array[String] = []

func _ready() -> void:
	for dir in ["res://scripts", "res://scenes", "res://assets/models", "res://assets/moscow", "res://assets/quarantine"]:
		_scan(dir)
	for f in ["res://assets/quarantine/walls.json", "res://assets/kvartal.json"]:
		if not FileAccess.file_exists(f): bad.append(f)
	for f in bad: printerr("СЛОМАНО ИЛИ ОТСУТСТВУЕТ: ", f)
	print("Проверка сборки: ошибок ", bad.size())
	get_tree().quit(0 if bad.is_empty() else 1)

func _scan(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		bad.append(path)
		return
	for sub in d.get_directories():
		_scan(path.path_join(sub))
	for f in d.get_files():
		if f.get_extension() in ["gd", "tscn", "glb"]:
			var full := path.path_join(f)
			var r := load(full)
			if r == null or (r is GDScript and not r.can_instantiate()):
				bad.append(full)
