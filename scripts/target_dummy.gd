extends StaticBody3D

@onready var mesh: MeshInstance3D = $MeshInstance3D
var mat: StandardMaterial3D

func _ready() -> void:
    mat = StandardMaterial3D.new()
    mat.albedo_texture = preload("res://assets/textures/tex_target.png")
    mat.albedo_color = Color(0.92, 0.90, 0.88)
    mat.roughness = 0.78
    mesh.material_override = mat

func on_hit(flash_col: Color) -> void:
    mat.albedo_color = flash_col
    mat.emission_enabled = true
    mat.emission = flash_col
    mat.emission_energy_multiplier = 2.0
    var tw: Tween = create_tween()
    tw.tween_property(self, "rotation:x", -0.26, 0.05)
    tw.tween_property(self, "rotation:x", 0.0, 0.34)
    tw.parallel().tween_property(mat, "albedo_color", Color(0.92, 0.90, 0.88), 0.32)
    tw.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, 0.32)
