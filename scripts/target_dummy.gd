extends StaticBody3D

@onready var mesh: MeshInstance3D = $MeshInstance3D
var mat: StandardMaterial3D

func _ready() -> void:
    mat = StandardMaterial3D.new()
    mat.albedo_color = Color(0.75, 0.78, 0.82)
    mat.emission_enabled = true
    mat.emission = Color(0.08, 0.02, 0.02)
    mesh.material_override = mat

func on_hit(flash_col: Color) -> void:
    mat.albedo_color = flash_col
    mat.emission = flash_col
    mat.emission_energy_multiplier = 2.5
    var tw: Tween = create_tween()
    tw.tween_property(self, "rotation:x", -0.22, 0.06)
    tw.tween_property(self, "rotation:x", 0.0, 0.30)
    tw.parallel().tween_property(mat, "albedo_color", Color(0.75, 0.78, 0.82), 0.30)
    tw.parallel().tween_property(mat, "emission", Color(0.08, 0.02, 0.02), 0.30)
    tw.parallel().tween_property(mat, "emission_energy_multiplier", 1.0, 0.30)
