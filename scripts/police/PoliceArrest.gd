extends CanvasLayer
const Pose = preload("res://scripts/police/Pose.gd")
const FINE := 5000
var player: Node3D
var _spawn := Vector3.ZERO
var _t := 0.0
var _phase := 0 # 0 нет, 1 приказ, 2 руки вверх, 3 на колени, 4 наручники
var _still := 0.0
var _cooldown := 0.0
var _cop: Node3D
var _label := Label.new()
var _resist := Button.new()

func _ready() -> void:
	process_priority = 1000 # поза накладывается после анимаций
	layer = 20
	_spawn = player.global_position
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 90)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.add_theme_font_size_override("font_size", 34)
	_label.add_theme_constant_override("outline_size", 8)
	add_child(_label)
	_resist.text = "СОПРОТИВЛЯТЬСЯ"
	_resist.custom_minimum_size = Vector2(320, 80)
	_resist.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 60)
	_resist.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_resist.pressed.connect(func():
		player.wanted_stars = mini(player.wanted_stars + 1, 5)
		_finish())
	add_child(_resist)
	_label.hide()
	_resist.hide()

func _find_cop() -> Node3D:
	for c in get_tree().get_nodes_in_group("police"):
		if c is Node3D and c.visible and float(c.get("hp")) > 0.0 and c.global_position.distance_to(player.global_position) < 3.0:
			return c
	return null

func _process(delta: float) -> void:
	if _phase == 0:
		_cooldown -= delta
		var ok: bool = _cooldown <= 0.0 and not player.is_dead and player.vehicle == null and player.wanted_stars > 0 and player.wanted_stars < 5 and player.velocity.length() < 0.8
		_cop = _find_cop() if ok else null
		_still = _still + delta if _cop != null else 0.0
		if _still > 1.2:
			_start()
		return
	if player.is_dead or not is_instance_valid(_cop):
		_finish()
		return
	_t += delta
	if _phase == 1 and _t > 2.5:
		_next("РУКИ ЗА ГОЛОВУ!")
		_resist.hide()
	elif _phase == 2 and _t > 1.6:
		_next("НА КОЛЕНИ!")
	elif _phase == 3 and _t > 1.8:
		_next("НАРУЧНИКИ...")
	elif _phase == 4 and _t > 2.5:
		player.money = maxi(0,player.money - FINE)
		player.wanted_stars = 0
		player.equip_weapon("fist")
		player.is_fire_held=false
		player.stick_input=Vector2.ZERO
		for unit in get_tree().get_nodes_in_group("police"):
			if unit.has_method("reset_peaceful"):unit.reset_peaceful()
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(1.25,4.23,53.0) if get_parent().has_meta("kvartal") else _spawn
		AudioManager.play_sfx("door_close",-3.0,.7)
		if get_parent().has_meta("kvartal"):
			get_parent().touch_controls._show_toast("Камера 204   •   Задержание оформлено",3.0)
		_finish()
		return
	_pose()

func _next(text: String) -> void:
	_phase += 1
	_t = 0.0
	_label.text = text

func _start() -> void:
	_phase = 0
	_next("СТОЯТЬ! НЕ ДВИГАТЬСЯ!")
	AudioManager.play_at("order",_cop.global_position+Vector3.UP*1.5,3.0)
	_label.show()
	_resist.show()
	_freeze(true)

func _freeze(on: bool) -> void:
	var mode := Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	player.set_physics_process(not on)
	player.set_process(not on)
	for c in get_tree().get_nodes_in_group("police"):
		if c.visible and float(c.get("hp")) > 0.0:
			c.process_mode = mode
	for n in player.find_children("*", "AnimationPlayer", true, false):
		if on: n.pause()
		else: n.play()

func _pose() -> void:
	var found := player.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk: Skeleton3D = found[0]
	var ref: Node3D = sk.get_parent()
	sk.reset_bone_poses()
	var down := Vector3(0, -1, 0)
	if _phase == 1: # руки вверх
		Pose.limbs(sk, ref, down, down, Vector3(0, 0.5, 0.1), Vector3(0, 1, 0), 0.6)
	elif _phase == 2: # руки за голову
		Pose.limbs(sk, ref, down, down, Vector3(0, 0.3, 0), Vector3(0, 0.6, -0.3), 0.8)
	else:
		var k := clampf(_t / 0.6, 0.0, 1.0) if _phase == 3 else 1.0
		var back := Vector3(0, -0.85, -0.45)
		var arm := Vector3(0, 0.3, 0) if _phase == 3 else back
		var fore := Vector3(0, 0.6, -0.3) if _phase == 3 else Vector3(0, -0.6, -0.5)
		Pose.limbs(sk, ref, down, down.lerp(Vector3(0, -0.05, -1), k), arm, fore, 0.8 if _phase == 3 else -0.1)
		var hip := sk.find_bone("Hip")
		var p := sk.get_bone_parent(hip)
		var pb := sk.get_bone_global_pose(p) if p >= 0 else Transform3D.IDENTITY
		var at := sk.global_transform * sk.get_bone_global_pose(hip).origin + Vector3.DOWN * 0.42 * k
		sk.set_bone_pose_position(hip, pb.affine_inverse() * (sk.global_transform.affine_inverse() * at))
	var i := 0
	var c: Node3D = _cop
	var d := player.global_position - c.global_position
	c.rotation.y = atan2(d.x, d.z)
	var csk: Skeleton3D = c.get("_skel")
	for s in ["L", "R"]:
		Pose.aim(csk, s + "_Upperarm", s + "_Forearm", Vector3(0, -0.25, 1), c)
		Pose.aim(csk, s + "_Forearm", s + "_Hand", Vector3(-0.15 if s == "L" else 0.15, 0, 1), c)

func _finish() -> void:
	_phase = 0
	_still = 0.0
	_cooldown = 8.0
	_label.hide()
	_resist.hide()
	_freeze(false)
