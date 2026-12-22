extends Node3D

## New York Crimes — GTA 6-inspired Mobile Graphics & On-Foot World (Godot 4.3, iPhone 60 FPS).
## Integrates GraphicsManager (day/sunset/night, rain, wet puddles, ACES/glow, LOW/MED/HIGH),
## CityStreamer (block streaming, MultiMesh props, ReflectionProbe, neon, manhole steam),
## AlexController (hero scale 2.05m), GTA6Camera, and TouchHUD.

var settings: CameraSettings = null
var graphics: GraphicsManager = null
var city: CityStreamer = null
var alex: AlexController = null
var cam_rig: GTA6Camera = null
var hud: TouchHUD = null

func _ready() -> void:
	settings = CameraSettings.new()

	graphics = GraphicsManager.new()
	graphics.name = "GraphicsManager"
	add_child(graphics)

	city = CityStreamer.new()
	city.name = "CityStreamer"
	city.setup(null, graphics)
	add_child(city)

	_build_cover_barriers()
	_build_targets()

	cam_rig = GTA6Camera.new()
	cam_rig.name = "GTA6Camera"
	add_child(cam_rig)

	alex = AlexController.new()
	alex.position = Vector3(0.0, 0.1, 4.0)
	add_child(alex)

	cam_rig.setup(alex, settings)
	alex.setup(cam_rig, settings)
	graphics.follow_target = alex
	city.follow_target = alex
	graphics.apply_time_preset(GraphicsManager.TimePreset.SUNSET)

	hud = TouchHUD.new()
	hud.name = "TouchHUD"
	hud.setup(alex, cam_rig, settings)
	hud.set_graphics(graphics)
	add_child(hud)

func _build_cover_barriers() -> void:
	var conc := NYCMaterials.make_concrete()
	for spec in [
		[Vector3(-3.5, 0.55, -2.5), Vector3(3.6, 1.1, 0.55)],
		[Vector3(4.2, 0.55, -6.5), Vector3(3.6, 1.1, 0.55)],
		[Vector3(0.0, 1.25, -14.0), Vector3(6.0, 2.5, 0.65)],
	]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 1
		sb.position = spec[0]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[1]
		bm.material = conc
		mi.mesh = bm
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		sb.add_child(mi)
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = spec[1]
		cs.shape = bx
		sb.add_child(cs)
		add_child(sb)

func _build_targets() -> void:
	for p in [Vector3(-4.0, 0.0, -9.0), Vector3(3.5, 0.0, -11.5), Vector3(0.0, 0.0, -21.0), Vector3(-7.0, 0.0, -18.0)]:
		var t := TargetDummy.new()
		t.position = p
		add_child(t)

class TargetDummy extends StaticBody3D:
	var hp: float = 100.0
	var _mi: MeshInstance3D = null
	var _base_mat: StandardMaterial3D = null

	func _ready() -> void:
		add_to_group("targets")
		collision_layer = 4
		collision_mask = 1

		_mi = MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.38
		cap.height = 1.85
		_base_mat = StandardMaterial3D.new()
		_base_mat.albedo_color = Color(0.92, 0.28, 0.24)
		_base_mat.roughness = 0.45
		cap.material = _base_mat
		_mi.mesh = cap
		_mi.position = Vector3(0.0, 0.92, 0.0)
		add_child(_mi)

		var cs := CollisionShape3D.new()
		var sh := CapsuleShape3D.new()
		sh.radius = 0.38
		sh.height = 1.85
		cs.shape = sh
		cs.position = Vector3(0.0, 0.92, 0.0)
		add_child(cs)

	func take_damage(amount: float) -> bool:
		hp -= amount
		if _mi != null:
			var fm := StandardMaterial3D.new()
			fm.albedo_color = Color(1.0, 0.95, 0.35)
			fm.emission_enabled = true
			fm.emission = Color(1.0, 0.85, 0.2)
			_mi.material_override = fm
			var tw := create_tween()
			tw.tween_interval(0.10)
			tw.tween_callback(func() -> void:
				if is_instance_valid(_mi):
					_mi.material_override = null
			)
		if hp <= 0.0:
			hp = 100.0
			if _mi != null:
				_mi.rotation.x = -PI * 0.45
				var tw2 := create_tween()
				tw2.tween_interval(2.0)
				tw2.tween_callback(func() -> void:
					if is_instance_valid(_mi):
						_mi.rotation.x = 0.0
				)
			return true
		return false
