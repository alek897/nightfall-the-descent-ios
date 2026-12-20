extends Node3D

@onready var rpd_model: Node3D = $RPDModel
@onready var safety_floor: StaticBody3D = $SafetyFloor
@onready var boundary_walls: StaticBody3D = $BoundaryWalls
@onready var player_spawn: Marker3D = $PlayerSpawn
@onready var player_leon: CharacterBody3D = $PlayerLeon
@onready var status_label: Label = $HUD/TopBar/StatusLabel
@onready var back_btn: Button = $HUD/TopBar/BackBtn

var collisions_built: int = 0
var world_aabb: AABB = AABB()

func _ready() -> void:
    back_btn.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
    )
    _build_mesh_collisions_and_bounds()
    _fit_safety_colliders()
    _snap_player_to_entrance()
    _update_hud()

func _build_mesh_collisions_and_bounds() -> void:
    var has_aabb := false
    var stack: Array[Node] = [rpd_model]
    while stack.size() > 0:
        var node: Node = stack.pop_back()
        for child in node.get_children():
            stack.append(child)
        if node is MeshInstance3D:
            var mi := node as MeshInstance3D
            if mi.mesh == null:
                continue
            mi.create_trimesh_collision()
            for c in mi.get_children():
                if c is StaticBody3D:
                    c.collision_layer = 1
                    c.collision_mask = 1
                    for cs in c.get_children():
                        if cs is CollisionShape3D and cs.shape is ConcavePolygonShape3D:
                            (cs.shape as ConcavePolygonShape3D).backface_collision = true
                    collisions_built += 1
            var mesh_world_aabb := mi.global_transform * mi.mesh.get_aabb()
            if not has_aabb:
                world_aabb = mesh_world_aabb
                has_aabb = true
            else:
                world_aabb = world_aabb.merge(mesh_world_aabb)

    if not has_aabb:
        world_aabb = AABB(Vector3(-95, -9, -80), Vector3(190, 52, 145))

func _fit_safety_colliders() -> void:
    var floor_cs := safety_floor.get_node("FloorShape") as CollisionShape3D
    if floor_cs and floor_cs.shape is BoxShape3D:
        var box := floor_cs.shape as BoxShape3D
        box.size = Vector3(world_aabb.size.x + 40.0, 2.0, world_aabb.size.z + 40.0)
        safety_floor.global_position = Vector3(
            world_aabb.get_center().x,
            world_aabb.position.y - 1.1,
            world_aabb.get_center().z
        )
    var margin := 2.5
    var wall_h: float = maxf(world_aabb.size.y + 12.0, 40.0)
    var mid_y := world_aabb.position.y + wall_h * 0.5 - 2.0
    var cx := world_aabb.get_center().x
    var cz := world_aabb.get_center().z
    var half_x := world_aabb.size.x * 0.5 + margin
    var half_z := world_aabb.size.z * 0.5 + margin
    var t := 2.0
    _set_wall("WallNorth", Vector3(cx, mid_y, cz - half_z), Vector3(world_aabb.size.x + 16.0, wall_h, t))
    _set_wall("WallSouth", Vector3(cx, mid_y, cz + half_z), Vector3(world_aabb.size.x + 16.0, wall_h, t))
    _set_wall("WallWest", Vector3(cx - half_x, mid_y, cz), Vector3(t, wall_h, world_aabb.size.z + 16.0))
    _set_wall("WallEast", Vector3(cx + half_x, mid_y, cz), Vector3(t, wall_h, world_aabb.size.z + 16.0))

func _set_wall(node_name: String, pos: Vector3, sz: Vector3) -> void:
    var cs := boundary_walls.get_node_or_null(node_name) as CollisionShape3D
    if cs and cs.shape is BoxShape3D:
        cs.global_position = pos
        (cs.shape as BoxShape3D).size = sz

func _snap_player_to_entrance() -> void:
    var space := get_world_3d().direct_space_state
    var origin := Vector3(player_spawn.global_position.x, world_aabb.end.y + 15.0, player_spawn.global_position.z)
    var target := Vector3(player_spawn.global_position.x, world_aabb.position.y - 10.0, player_spawn.global_position.z)
    var q := PhysicsRayQueryParameters3D.create(origin, target, 1)
    var hit := space.intersect_ray(q)
    var spawn_pos: Vector3
    if hit.has("position"):
        spawn_pos = hit["position"] + Vector3(0.0, 0.25, 0.0)
    else:
        spawn_pos = Vector3(world_aabb.get_center().x, world_aabb.position.y + 1.0, world_aabb.get_center().z + 10.0)
    player_spawn.global_position = spawn_pos
    player_leon.global_position = spawn_pos
    player_leon.velocity = Vector3.ZERO

func _update_hud() -> void:
    if SettingsManager.language == "ru":
        status_label.text = "R.P.D. — Вход  |  Коллизий: %d" % collisions_built
        back_btn.text = "В МЕНЮ"
    else:
        status_label.text = "R.P.D. — Entrance  |  Colliders: %d" % collisions_built
        back_btn.text = "MENU"
