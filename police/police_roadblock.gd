extends Node3D
class_name PoliceRoadblock

## Tactical police roadblock with striped barricades, StaticBody3D collisions, and amber beacons (4+ stars).

func _ready() -> void:
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(0.86, 0.22, 0.18)
	bar_mat.roughness = 0.72

	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.emission_enabled = true
	beacon_mat.emission = Color(1.0, 0.56, 0.12)
	beacon_mat.emission_energy_multiplier = 3.5

	for bx in [-2.8, 0.0, 2.8]:
		var block := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.2, 1.1, 0.65)
		bm.material = bar_mat
		block.mesh = bm
		block.position = Vector3(bx, 0.55, 0.0)
		add_child(block)

		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bm.size
		cs.shape = sh
		cs.position = block.position
		sb.add_child(cs)
		add_child(sb)

		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.material = beacon_mat
		lamp.mesh = sm
		lamp.position = Vector3(bx, 1.22, 0.0)
		add_child(lamp)
