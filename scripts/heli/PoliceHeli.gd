class_name PoliceHeli
extends CharacterBody3D
## Полицейский MD 902: ИИ (пилот + стрелок) при 5 звёздах или управление игроком.

signal speed_changed(kmh: float, rpm: float, gear: String)

const SCALE := 0.00859
const OFFSET := Vector3(-2.0, 204.0, -82.0) * SCALE
const LIVERY := preload("res://assets/models/heli/police_heli_livery.png")

var target: Player = null
var ai: bool = false
var leaving: bool = false
var health: float = 100.0
var siren_on: bool = false
var pilot: Player = null
var input_move := Vector3.ZERO  # x поворот, y высота, z вперёд
var boost: bool = false
var hover: bool = false

var _dead: bool = false
var _exploded: bool = false
var _rpm: float = 0.0
var _yaw_vel: float = 0.0
var _t: float = 0.0
var _shot_cd: float = 3.0
var _burst: int = 0
var _orbit: float = 0.0
var _layers := Vector2i.ZERO
var _model: Node3D
var _rotor: Node3D
var _disc: MeshInstance3D
var _doors: Array[Node3D] = []
var _door_home: Array[Vector3] = []
var _crew: Node3D
var _gunner: Node3D
var _cam: Camera3D
var _cam_yaw: float = 0.0
var _cam_drag := Vector2(0.0, 0.25)
var _cam_dist: float = 14.0
var _lamp: SpotLight3D
var _beacons: Array[OmniLight3D] = []
var _snd: Array[AudioStreamPlayer3D] = []
var _ui: CanvasLayer
var _enter_layer: CanvasLayer
var _enter_btn: Button
var _smoke: CPUParticles3D

func _ready() -> void:
	add_to_group("police_heli")
	collision_layer = 1
	collision_mask = 1
	_model = preload("res://assets/models/heli/md902.glb").instantiate()
	_model.scale = Vector3.ONE * SCALE
	_model.position = OFFSET
	add_child(_model)
	_paint_livery()
	_rotor = Node3D.new()
	_rotor.position = Vector3(0.0, 3.0, 0.0)
	add_child(_rotor)
	var r := _model.find_child("rotor", true, false) as Node3D
	if r:
		r.reparent(_rotor, true)
	_disc = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.1
	cyl.bottom_radius = 5.1
	cyl.height = 0.01
	var dm := StandardMaterial3D.new()
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.7, 0.72, 0.8, 0.09)
	cyl.material = dm
	_disc.mesh = cyl
	_disc.position = _rotor.position
	add_child(_disc)
	for n in ["Left_door", "Right_door"]:
		var d := _model.find_child(n, true, false) as Node3D
		if d:
			d.reparent(self, true)
			_doors.append(d)
			_door_home.append(d.position)
	_box(Vector3(2.0, 1.9, 5.0), Vector3(0, 1.3, 1.0))
	_box(Vector3(0.9, 0.9, 5.0), Vector3(0, 2.0, -4.0))
	_build_lights()
	for n in ["heli_rotor", "heli_turbine", "heli_alarm"]:
		var p := AudioStreamPlayer3D.new()
		p.stream = AudioManager.make_loop(n)
		p.unit_size = 18.0
		p.max_distance = 220.0
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_snd.append(p)
	_cam = Camera3D.new()
	_cam.top_level = true
	_cam.far = 900.0
	add_child(_cam)
	if ai:
		_rpm = 1.0
		siren_on = true
		_build_crew()
		_slide_door(0, true)
	else:
		_build_boarding()

func _box(size: Vector3, at: Vector3) -> void:
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	c.position = at
	add_child(c)

# мокрая полицейская окраска: проекция ливреи сбоку + капли дождя
func _paint_livery() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D livery : source_color, filter_linear_mipmap;
uniform mat4 to_model;
varying vec3 mp;
void vertex() { mp = (to_model * vec4(VERTEX, 1.0)).xyz; }
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = vec2((mp.z + 760.0) / 1240.0, (180.0 - mp.y) / 330.0 * 0.5 + (mp.x > 0.0 ? 0.0 : 0.5));
	ALBEDO = texture(livery, uv).rgb;
	float drop = step(0.93, h(floor(vec2(mp.z, mp.y) / 3.0)));
	ROUGHNESS = mix(0.16, 0.02, drop);
	METALLIC = 0.25;
	SPECULAR = 0.7 + drop * 0.3;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.05;
}"""
	var inv := _model.global_transform.affine_inverse()
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m and m.resource_name.begins_with("Color_A06"):
				var sm := ShaderMaterial.new()
				sm.shader = sh
				sm.set_shader_parameter("livery", LIVERY)
				sm.set_shader_parameter("to_model", Projection(inv * mi.global_transform))
				mi.set_surface_override_material(s, sm)

func _build_lights() -> void:
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 0.5, 2.6)
	_lamp.spot_range = 70.0
	_lamp.spot_angle = 11.0
	_lamp.light_energy = 14.0
	_lamp.light_color = Color(0.85, 0.92, 1.0)
	_lamp.visible = ai
	add_child(_lamp)
	for x in [-1.1, 1.1]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 0.6, 0.5)
		l.light_color = Color(1, 0.05, 0.05) if x < 0 else Color(0.05, 0.2, 1)
		l.omni_range = 9.0
		l.light_energy = 5.0
		add_child(l)
		_beacons.append(l)

func _part(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, col: Color) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.5
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi

func _cop(at: Vector3, armed: bool) -> Node3D:
	var c := Node3D.new()
	c.position = at
	_crew.add_child(c)
	var navy := Color(0.04, 0.07, 0.16)
	var body := CapsuleMesh.new()
	body.radius = 0.22
	body.height = 0.75
	_part(c, body, Vector3(0, 0.3, 0), navy)
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	_part(c, head, Vector3(0, 0.82, 0), Color(0.75, 0.55, 0.43))
	var helmet := SphereMesh.new()
	helmet.radius = 0.16
	helmet.height = 0.2
	_part(c, helmet, Vector3(0, 0.93, 0), navy)
	for x in [-0.14, 0.14]:
		var leg := BoxMesh.new()
		leg.size = Vector3(0.17, 0.17, 0.55)
		_part(c, leg, Vector3(x, -0.05, 0.25), navy)
	if armed:
		for d in [[Vector3(0.07, 0.11, 0.7), Vector3(0.1, 0.45, 0.45)], [Vector3(0.05, 0.24, 0.09), Vector3(0.1, 0.3, 0.38)]]:
			var g := BoxMesh.new()
			g.size = d[0]
			_part(c, g, d[1], Color(0.03, 0.03, 0.03))
	return c

func _build_crew() -> void:
	_crew = Node3D.new()
	add_child(_crew)
	_cop(Vector3(-0.4, 1.05, 2.0), false)
	_gunner = _cop(Vector3(0.75, 0.95, 0.1), true)

func _slide_door(i: int, open: bool) -> void:
	if i >= _doors.size():
		return
	var side := signf(_door_home[i].x) if absf(_door_home[i].x) > 0.05 else (1.0 if i == 0 else -1.0)
	var to := _door_home[i] + (Vector3(side * 0.14, 0, -1.35) if open else Vector3.ZERO)
	create_tween().tween_property(_doors[i], "position", to, 0.7).set_trans(Tween.TRANS_CUBIC)

# ---------- посадка игрока ----------
func _build_boarding() -> void:
	_enter_layer = CanvasLayer.new()
	_enter_layer.layer = 6
	add_child(_enter_layer)
	_enter_btn = Button.new()
	_enter_btn.text = "СЕСТЬ В ВЕРТОЛЁТ"
	_enter_btn.add_theme_font_size_override("font_size", 26)
	_enter_btn.visible = false
	_enter_btn.pressed.connect(enter)
	_enter_layer.add_child(_enter_btn)

func enter() -> void:
	if _dead or ai or pilot != null or target == null or target.vehicle != null:
		return
	pilot = target
	pilot.vehicle = self
	pilot.is_fire_held = false
	pilot.is_aiming = false
	pilot.stick_input = Vector2.ZERO
	pilot.velocity = Vector3.ZERO
	_layers = Vector2i(pilot.collision_layer, pilot.collision_mask)
	pilot.collision_layer = 0
	pilot.collision_mask = 0
	_slide_door(1, true)
	await get_tree().create_timer(0.7).timeout
	if _dead or pilot == null:
		return
	pilot.visible = false
	pilot.set_physics_process(false)
	_slide_door(1, false)
	_ui = preload("res://scripts/heli/HeliTouchUI.gd").new()
	_ui.vehicle = self
	add_child(_ui)
	_cam_yaw = rotation.y
	_cam.global_position = global_position + Vector3(0, 5, 0) - global_basis.z * _cam_dist
	_cam.current = true
	AudioManager.play_at("door_close", global_position)

func try_exit() -> void:
	if pilot == null:
		return
	if not is_on_floor() and not _dead:
		_toast("СНАЧАЛА ПОСАДИ ВЕРТОЛЁТ")
		return
	_eject()

func _eject() -> void:
	var p := pilot
	pilot = null
	if p == null:
		return
	p.global_position = global_position + global_basis.x * -2.4 + Vector3.UP * 0.4
	p.collision_layer = _layers.x
	p.collision_mask = _layers.y
	p.visible = true
	p.set_physics_process(true)
	p.vehicle = null
	_cam.current = false
	p.camera_rig.camera.current = true
	input_move = Vector3.ZERO
	if _ui:
		_ui.queue_free()
		_ui = null

func _toast(msg: String) -> void:
	var tc := get_tree().current_scene.get_node_or_null("TouchControls")
	if tc:
		tc.call("_show_toast", msg)

func toggle_siren() -> void:
	siren_on = not siren_on

func toggle_lamp() -> void:
	_lamp.visible = not _lamp.visible

func cycle_camera() -> void:
	_cam_dist = 9.0 if _cam_dist > 18.0 else _cam_dist + 5.0

func cam_drag(rel: Vector2) -> void:
	_cam_drag.x = wrapf(_cam_drag.x - rel.x * 0.006, -PI, PI)
	_cam_drag.y = clampf(_cam_drag.y + rel.y * 0.004, -0.1, 1.2)

func is_wrecked() -> bool:
	return _dead

# ---------- урон ----------
var gunner_hp := 3

func on_shot(at: Vector3, _dir: Vector3) -> void:
	# луч проходит рядом со стрелком — попали в копа
	var to := _gunner.global_position + Vector3.UP * 0.5 - at
	if gunner_hp > 0 and (to - _dir * to.dot(_dir)).length() < 0.7:
		gunner_hp -= 1
		AudioManager.play_at("impact_flesh", at, 4.0)
		if gunner_hp == 0:
			AudioManager.play_at("cop_death", at, 6.0)
			var tw := create_tween()
			tw.tween_property(_gunner, "rotation:z", -1.5, 0.35)
			tw.parallel().tween_property(_gunner, "position", _gunner.position + Vector3(0.5, -0.5, 0.0), 0.35)
		return
	AudioManager.play_at("impact_metal", at, 2.0)
	damage(3.0)

func damage(v: float) -> void:
	if _dead:
		return
	health = maxf(0.0, health - v)
	if health < 40.0 and _smoke == null:
		_smoke = HeliFX.smoke(self, Vector3(0, 2.4, -0.8))
	if health <= 0.0:
		_dead = true
		remove_from_group("police_heli")
		add_to_group("heli_wreck")
		if _enter_btn:
			_enter_btn.visible = false
		_yaw_vel = 4.5

func _explode() -> void:
	_exploded = true
	_eject()
	for p in _snd:
		p.stop()
	for l in _beacons:
		l.visible = false
	_lamp.visible = false
	_disc.visible = false
	if _crew:
		_crew.queue_free()
		_crew = null
	var burnt := StandardMaterial3D.new()
	burnt.albedo_color = Color(0.035, 0.03, 0.028)
	burnt.roughness = 0.9
	burnt.metallic = 0.4
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi != _disc:
			mi.material_override = burnt
	var loose: Array[Node3D] = [_rotor]
	loose.append_array(_doors)
	HeliFX.explode(get_parent(), global_position + Vector3.UP * 1.5, loose, burnt)
	rotation.z = 0.3
	if target and not target.is_dead:
		var d := global_position.distance_to(target.global_position)
		if d < 14.0:
			target.take_damage(110.0 * (1.0 - d / 14.0))
		if d < 60.0:
			target.camera_rig.add_shake(0.9 * (1.0 - d / 60.0))

# ---------- полёт ----------
func _physics_process(delta: float) -> void:
	_t += delta
	if _exploded:
		if not is_on_floor():
			velocity.y -= 14.0 * delta
			move_and_slide()
		return
	if _dead:
		velocity.y -= 9.0 * delta
		rotation.y += _yaw_vel * delta
		rotation.z = lerpf(rotation.z, 0.45, delta)
		_rotor.rotation.y += 20.0 * delta
		move_and_slide()
		if pilot:
			pilot.global_position = global_position
		if get_slide_collision_count() > 0 or global_position.y < -5.0:
			_explode()
		return
	if ai:
		_fly_ai(delta)
	else:
		_fly_player(delta)
	_rotor.rotation.y += _rpm * 38.0 * delta
	_disc.visible = _rpm > 0.75

func _fly_player(delta: float) -> void:
	_rpm = move_toward(_rpm, 1.0 if pilot else 0.0, delta * 0.4)
	var near := pilot == null and target != null and target.vehicle == null and not target.is_dead and target.global_position.distance_to(global_position) < 5.0
	_enter_btn.visible = near
	if near:
		var vs := get_viewport().get_visible_rect().size
		_enter_btn.size = Vector2(340, 72)
		_enter_btn.position = Vector2(vs.x * 0.5 - 170, vs.y * 0.68)
	var lift := input_move.y if _rpm > 0.9 else 0.0
	var spd := 34.0 if boost else 22.0
	_yaw_vel = lerpf(_yaw_vel, input_move.x * 1.3, delta * 3.0)
	rotation.y += _yaw_vel * delta
	var want := global_basis.z * input_move.z * spd
	if is_on_floor() and lift <= 0.0:
		want = Vector3.ZERO
	want.y = 0.0
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(want, delta * (18.0 if hover or boost else 9.0))
	var vy := move_toward(velocity.y, lift * 9.0 if pilot else -6.0, delta * 9.0)
	if global_position.y > 160.0:
		vy = minf(vy, 0.0)
	velocity = Vector3(flat.x, vy, flat.z)
	var before := velocity.length()
	move_and_slide()
	if get_slide_collision_count() > 0 and before - velocity.length() > 9.0:
		damage((before - velocity.length()) * 2.5)
		AudioManager.play_at("car_crash", global_position, 4.0)
	rotation.x = lerpf(rotation.x, 0.0 if is_on_floor() else input_move.z * 0.18, delta * 3.0)
	rotation.z = lerpf(rotation.z, 0.0 if is_on_floor() else -_yaw_vel * 0.2, delta * 3.0)
	if pilot:
		pilot.global_position = global_position
		speed_changed.emit(flat.length() * 3.6, _rpm * 6000.0 + absf(lift) * 1200.0, "%dм" % int(maxf(0.0, global_position.y)))

func _fly_ai(delta: float) -> void:
	if target == null:
		return
	var goal: Vector3
	var face := rotation.y
	if leaving:
		goal = global_position + global_basis.z * 30.0 + Vector3.UP * 8.0
		if _t > 0.0 and global_position.distance_to(target.global_position) > 220.0:
			queue_free()
	else:
		_orbit += delta * 0.22
		goal = target.global_position + Vector3(cos(_orbit) * 20.0, 19.0, sin(_orbit) * 20.0)
		var q := PhysicsRayQueryParameters3D.create(Vector3(goal.x, 250, goal.z), Vector3(goal.x, -5, goal.z), 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			goal.y = maxf(goal.y, hit.position.y + 9.0)
		# боком к цели: стрелок в открытой левой двери
		var d := target.global_position - global_position
		face = atan2(-d.z, d.x)
	var want := (goal - global_position).limit_length(24.0)
	velocity = velocity.lerp(want, 1.0 - exp(-1.4 * delta))
	global_position += velocity * delta
	rotation.y = lerp_angle(rotation.y, face, 1.0 - exp(-2.0 * delta))
	var local := global_basis.inverse() * velocity
	rotation.x = lerpf(rotation.x, clampf(local.z * 0.012, -0.25, 0.25), delta * 2.0)
	rotation.z = lerpf(rotation.z, clampf(-local.x * 0.012, -0.25, 0.25) + sin(_t * 1.7) * 0.02, delta * 2.0)
	if not leaving:
		_lamp.look_at(target.global_position + Vector3.UP)
		_shoot(delta)

func _shoot(delta: float) -> void:
	if gunner_hp <= 0:
		return
	_shot_cd -= delta
	var aim := target.global_position + Vector3.UP * 1.1
	var flat := aim - _gunner.global_position
	_gunner.global_rotation = Vector3(0, atan2(flat.x, flat.z), 0)
	if _shot_cd > 0.0 or target.is_dead or flat.length() > 55.0:
		return
	_burst += 1
	_shot_cd = 0.11 if _burst < 6 else 2.0
	if _burst >= 6:
		_burst = 0
	var from := _gunner.global_position + Vector3.UP * 0.45 + flat.normalized() * 0.9
	var q := PhysicsRayQueryParameters3D.create(from, aim, 1, [get_rid()])
	var wall := get_world_3d().direct_space_state.intersect_ray(q)
	if not wall.is_empty() and wall.position.distance_to(aim) > 1.5:
		return
	var hit := randf() < 0.3
	var end := aim if hit else aim + Vector3(randf_range(-2, 2), -1.1, randf_range(-2, 2))
	_ak_sound(from)
	HeliFX.tracer(get_parent(), from, end)
	if hit:
		target.take_damage(3.0 if target.vehicle == null else 1.5)

func _ak_sound(at: Vector3) -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = load("res://assets/audio/ak74_shot.wav")
	s.unit_size = 20.0
	add_child(s)
	s.global_position = at
	s.finished.connect(s.queue_free)
	s.play()

# ---------- камера, звук, огни ----------
func _process(delta: float) -> void:
	if _exploded:
		return
	var on := siren_on and not _dead
	for i in _beacons.size():
		_beacons[i].visible = on and (int(_t * 7.0) + i) % 2 == 0
	for i in 2:
		_snd[i].volume_db = linear_to_db(maxf(0.001, _rpm * (1.0 if i == 0 else 0.25)))
		_snd[i].pitch_scale = 0.5 + _rpm * 0.5
	_snd[2].volume_db = -4.0 if health < 30.0 and pilot else -60.0
	if pilot and _cam.current == false and get_viewport().get_camera_3d() == pilot.camera_rig.camera:
		_cam.current = true
	if pilot:
		_cam_yaw = lerp_angle(_cam_yaw, rotation.y, 1.0 - exp(-3.0 * delta))
		var yaw := _cam_yaw + _cam_drag.x
		var back := Vector3(-sin(yaw) * cos(_cam_drag.y), sin(_cam_drag.y), -cos(yaw) * cos(_cam_drag.y))
		var look := global_position + Vector3.UP * 2.2
		var pos := look + back * _cam_dist
		var q := PhysicsRayQueryParameters3D.create(look, pos, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			pos = hit.position + hit.normal * 0.4
		_cam.global_position = pos
		_cam.look_at(look)
