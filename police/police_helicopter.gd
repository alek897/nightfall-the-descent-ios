extends Node3D
class_name PoliceHelicopter

## Police helicopter with spinning rotors and a live SpotLight3D searchlight (4-5 stars, Stage 6).

var target_player: Node3D = null
var _main_rotor: Node3D = null
var _searchlight: SpotLight3D = null
var _orbit_angle: float = 0.0
var _height: float = 20.0
var _orbit_r: float = 16.0

func setup(p_target: Node3D) -> void:
	target_player = p_target

func _ready() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.08, 0.10, 0.14)
	body_mat.metallic = 0.45

	var hull := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 1.5, 4.6)
	bm.material = body_mat
	hull.mesh = bm
	add_child(hull)

	var tail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.42, 0.52, 4.2)
	tm.material = body_mat
	tail.mesh = tm
	tail.position = Vector3(0.0, 0.35, -4.1)
	add_child(tail)

	_main_rotor = Node3D.new()
	_main_rotor.position = Vector3(0.0, 1.05, 0.2)
	var blade := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(7.6, 0.08, 0.38)
	rbm.material = body_mat
	blade.mesh = rbm
	_main_rotor.add_child(blade)
	add_child(_main_rotor)

	_searchlight = SpotLight3D.new()
	_searchlight.light_color = Color(0.95, 0.97, 1.0)
	_searchlight.light_energy = 10.0
	_searchlight.spot_range = 42.0
	_searchlight.spot_angle = 20.0
	_searchlight.position = Vector3(0.0, -0.8, 1.9)
	add_child(_searchlight)

func _process(delta: float) -> void:
	if _main_rotor != null:
		_main_rotor.rotation.y += delta * 22.0
	_orbit_angle += delta * 0.48
	if target_player == null or not is_instance_valid(target_player):
		return
	var desired := target_player.global_position + Vector3(cos(_orbit_angle) * _orbit_r, _height, sin(_orbit_angle) * _orbit_r)
	global_position = global_position.lerp(desired, clampf(delta * 2.5, 0.0, 1.0))
	look_at(Vector3(target_player.global_position.x, global_position.y, target_player.global_position.z), Vector3.UP)
	if _searchlight != null:
		_searchlight.look_at(target_player.global_position, Vector3.UP)
