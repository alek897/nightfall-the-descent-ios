extends CharacterBody3D

@export var player_path: NodePath
var player: Node3D = null
var stun_timer := 0.0
var speed := 2.65
var anim_player: AnimationPlayer = null
var visual_pivot: Node3D = null
var model_root: Node3D = null
var _aligned := false

func _ready() -> void:
	collision_layer = 2
	visual_pivot = Node3D.new()
	add_child(visual_pivot)

	var s_scene: PackedScene = load("res://assets/models/stranger.glb")
	if s_scene:
		model_root = s_scene.instantiate()
		model_root.rotation_degrees.y = 180.0
		visual_pivot.add_child(model_root)
		anim_player = model_root.find_child("AnimationPlayer", true, false)
		if anim_player:
			var anims := anim_player.get_animation_list()
			for aname in anims:
				var anim := anim_player.get_animation(aname)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
			if "enemy_tonnel_walk" in anims:
				anim_player.play("enemy_tonnel_walk")
			elif anims.size() > 0:
				anim_player.play(anims[0])

	var eerie := OmniLight3D.new()
	eerie.light_color = Color(0.85, 0.28, 0.28)
	eerie.light_energy = 0.75
	eerie.omni_range = 5.5
	eerie.position = Vector3(0, 1.5, 0)
	add_child(eerie)

	if player_path:
		player = get_node_or_null(player_path)

func _align_monster_mesh() -> void:
	if _aligned or model_root == null:
		return
	var sk := model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk:
		var root_b := sk.find_bone("berry_00")
		if root_b == -1 and sk.get_bone_count() > 0:
			root_b = 0
		if root_b != -1:
			var b_global := sk.global_transform * sk.get_bone_global_pose(root_b)
			var delta := global_position - b_global.origin
			visual_pivot.global_position += Vector3(delta.x, delta.y + 0.95, delta.z)
			_aligned = true
			return
	var mi := model_root.find_child("Object_33", true, false) as MeshInstance3D
	if mi:
		var aabb := mi.global_transform * mi.get_aabb()
		var center := aabb.get_center()
		visual_pivot.global_position += Vector3(global_position.x - center.x, global_position.y - aabb.position.y, global_position.z - center.z)
		_aligned = true

func on_shot() -> void:
	stun_timer = 1.8
	GameManager.play_sfx("scare.wav", -3.0)

func _physics_process(delta: float) -> void:
	if not _aligned:
		_align_monster_mesh()

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	if GameManager.is_paused or player == null:
		move_and_slide()
		return

	if stun_timer > 0.0:
		stun_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 1.45 and dist < 55.0:
		var dir := to_p.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		var target_y := atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, target_y, delta * 6.0)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		if dist <= 1.45:
			GameManager.hp = max(0.0, GameManager.hp - 14.0 * delta)
	move_and_slide()
