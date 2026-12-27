extends "res://scripts/City.gd"
## Отдельная сцена тюрьмы: то же небо, свет и погода, что в городе.

func _ready() -> void:
	_build_gta6_environment()
	_build_gta6_lighting()
	player.in_jail = true
	touch_controls.setup(player, player.camera_rig)
	var cycle: Node3D = preload("res://scripts/WorldCycle.gd").new()
	cycle.sun = _sun
	cycle.player = player
	for n in get_children():
		if n is WorldEnvironment:
			cycle.env = n.environment
	add_child(cycle)
	_build_buildings()
	_build_yard()

func _process(_delta: float) -> void:
	pass # в тюрьме нет городских подкреплений

# корпуса тюрьмы стоят за стенами двора (без коллизии, чтобы не тратить память)
func _build_buildings() -> void:
	var back := -18.0
	for n in ["prison_1", "prison_2"]:
		var m: Node3D = load("res://assets/models/%s.glb" % n).instantiate()
		add_child(m)
		var box := AABB()
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var one: AABB = mi.global_transform * mi.get_aabb()
			box = one if box.size == Vector3.ZERO else box.merge(one)
		m.position = Vector3(-box.get_center().x, -box.position.y - 0.05, back - box.end.z)
		back -= box.size.z + 2.0

func _build_yard() -> void:
	var yard := Node3D.new()
	yard.add_to_group("jail_yard")
	add_child(yard)
	yard.position = Vector3.ZERO
	for d in [[Vector3(0, -0.5, 0), Vector3(30, 1, 30)], [Vector3(15, 3, 0), Vector3(1, 6, 30)], [Vector3(-15, 3, 0), Vector3(1, 6, 30)], [Vector3(0, 3, 15), Vector3(30, 6, 1)], [Vector3(0, 3, -15), Vector3(30, 6, 1)]]:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = d[1]
		cs.shape = box
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = d[1]
		mi.mesh = bm
		body.add_child(cs)
		body.add_child(mi)
		body.position = d[0]
		yard.add_child(body)
	player.global_position = Vector3.UP
	player.spawn_position = Vector3.UP
	var covers: Array = []
	for c in [Vector3(-7, 0.6, -4), Vector3(0, 0.6, -6), Vector3(7, 0.6, -4), Vector3(-8, 0.6, 5), Vector3(8, 0.6, 5), Vector3(0, 0.6, 8)]:
		_jail_box(yard, c, Vector3(2.4, 1.2, 0.8))
		covers.append(yard.position + Vector3(c.x, 0.0, c.z))
	var guard := func(at: Vector3, ak: bool, on_tower: bool, slot: int):
		var g: CharacterBody3D = load("res://scripts/prison_guard.gd").new()
		g.player = player
		g.rifle = ak
		g.tower = on_tower
		g.covers = covers
		g.slot = slot
		g.position = at
		yard.add_child(g)
	var queue: Array = []
	for x in [-12.5, 12.5]:
		for z in [-12.5]:
			_jail_box(yard, Vector3(x, 2.0, z), Vector3(3, 4, 3))
			queue.append([Vector3(x, 4.05, z), true, true, 0])
	for i in 4:
		queue.append([Vector3(-10 + i * 4, 0.1, -13), i % 2 == 0, false, i])
	# охрана появляется по одному, чтобы не было пика памяти
	var one := Timer.new()
	one.wait_time = 0.5
	one.autostart = true
	yard.add_child(one)
	one.timeout.connect(func():
		if queue.is_empty():
			one.stop()
			preload("res://scripts/TokyoWorld.gd").mark("OK")
		else:
			guard.callv(queue.pop_front()))
	var spawner := Timer.new()
	spawner.wait_time = 4.0
	spawner.autostart = true
	yard.add_child(spawner)
	spawner.timeout.connect(func():
		var alive := 0
		for g in yard.get_children():
			if g is CharacterBody3D and not g.tower and g.state != 4:
				alive += 1
		if player.wanted_stars > 0 and alive < 5:
			var n := randi() % 6
			guard.call(Vector3(-10 + n * 4, 0.1, 13 if player.global_position.z < yard.position.z else -13), randf() < 0.5, false, n))
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.position = Vector2(560, 20)
	label.add_theme_font_size_override("font_size", 30)
	layer.add_child(label)
	yard.add_child(layer)
	if Player.jail_end <= Time.get_ticks_msec():
		Player.jail_end = Time.get_ticks_msec() + 300000
	var left := (Player.jail_end - Time.get_ticks_msec()) / 1000.0
	var tw := yard.create_tween()
	tw.tween_method(func(t: float): label.text = "ТЮРЬМА: %d:%02d" % [int(t) / 60, int(t) % 60], left, 0.0, left)
	tw.tween_callback(func():
		Player.jail_end = 0
		get_tree().change_scene_to_file("res://scenes/City.tscn"))

func _jail_box(yard: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	body.add_child(cs)
	body.add_child(mi)
	body.position = at
	yard.add_child(body)
