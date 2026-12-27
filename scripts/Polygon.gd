extends "res://scripts/City.gd"
## Тестовый полигон: та же полиция и ОМОН, что в городе, плюс админ-панель.
var _saved: Array = []
var _buttons: Array = []
var _box: VBoxContainer

func _ready() -> void:
	# всё, что получено на полигоне, не сохраняется
	_saved = [SettingsManager.player_money, SettingsManager.owns_pm, SettingsManager.pm_ammo]
	_city_spawn_points = [Vector3(-40, 0.05, -40), Vector3(40, 0.05, -40), Vector3(-40, 0.05, 40), Vector3(40, 0.05, 40)]
	_build_gta6_environment()
	_build_gta6_lighting()
	_slab(Vector3(0, -0.5, 0), Vector3(320, 1, 320), Color(0.24, 0.25, 0.27))
	for p in [Vector3(-8, 0.6, -6), Vector3(8, 0.6, -6), Vector3(-14, 0.6, 8), Vector3(14, 0.6, 8), Vector3(0, 0.6, -16)]:
		_slab(p, Vector3(4, 1.2, 0.8), Color(0.55, 0.5, 0.42))
	for x in [-18, 0, 18]:
		_slab(Vector3(x, 2, -30), Vector3(10, 4, 1), Color(0.4, 0.22, 0.18))
	player.spawn_position = Vector3(0, 0.1, 6)
	player.global_position = player.spawn_position
	touch_controls.setup(player, player.camera_rig)
	_setup_omon_ai_manager()
	_spawn_player_raptor()
	_build_panel()

func _slab(at: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	mi.mesh = box
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(mi)
	body.add_child(cs)
	add_child(body)

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	SettingsManager.player_money = _saved[0]
	SettingsManager.owns_pm = _saved[1]
	SettingsManager.pm_ammo = _saved[2]
	SettingsManager.save_settings()

func _spawn(n: int) -> void:
	for i in n:
		var at := player.global_position + Vector3(randf_range(-6, 6), 0.1, -10.0 - randf_range(0, 4))
		var cop := _spawn_cop(at, [at, at + Vector3(4, 0, 0)])
		if cop != null:
			cop.add_to_group("test_npc")

func _omon() -> void:
	player.wanted_stars = 5
	_omon_dispatched = true
	_dispatch_omon_squad()

func _clear() -> void:
	player.wanted_stars = 0
	_omon_dispatched = false
	_cleanup_omon()
	for n in get_tree().get_nodes_in_group("police"):
		n.queue_free()

func _arm(id: String) -> void:
	if id == "pm":
		SettingsManager.owns_pm = true
		player.add_ammo("pm", 48)
	else:
		if is_instance_valid(player._dropped_ak):
			player._dropped_ak.queue_free()
		player.has_ak = true
		player.add_ammo("ak74", 90)
	player.equip_weapon(id)

func _heal() -> void:
	if player.is_dead:
		player.respawn()
	player.hp = player.max_hp
	player.armor = player.max_armor

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_button(layer, "АДМИН", func(): _box.visible = not _box.visible).position = Vector2(470, 14)
	_box = VBoxContainer.new()
	_box.position = Vector2(470, 62)
	_box.visible = false
	layer.add_child(_box)
	var items := [["+ 1 КОП", func(): _spawn(1)], ["+ 3 КОПА", func(): _spawn(3)], ["ОМОН (5★)", _omon],
		["УБРАТЬ ВСЕХ", _clear], ["ДАТЬ АК-74", func(): _arm("ak74")], ["ДАТЬ ПМ", func(): _arm("pm")],
		["ЛЕЧИТЬ / ВОСКРЕСИТЬ", _heal], ["БЕССМЕРТИЕ ВКЛ/ВЫКЛ", func():
			player.god_mode = not player.god_mode
			touch_controls._show_toast("БЕССМЕРТИЕ: " + ("ВКЛ" if player.god_mode else "ВЫКЛ"), 1.4)],
		["ДОМОЙ", func(): get_tree().change_scene_to_file.call_deferred("res://scenes/Game.tscn")]]
	var row: HBoxContainer = null
	for i in items.size():
		if i % 2 == 0:
			row = HBoxContainer.new()
			_box.add_child(row)
		_button(row, items[i][0], items[i][1])

func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(190, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	_buttons.append([b, action])
	return b

# касания панели перехватываются раньше игрового управления
func _input(e: InputEvent) -> void:
	var press: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION)
	if not press:
		return
	for pair in _buttons:
		var b: Button = pair[0]
		if b.is_visible_in_tree() and b.get_global_rect().has_point(e.position):
			get_viewport().set_input_as_handled()
			pair[1].call()
			return
