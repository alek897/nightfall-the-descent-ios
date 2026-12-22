@tool
extends EditorScript

## Builds res://police/cop_animations.tres (single AnimationLibrary) from all FBX clips
## in res://assets/police/, redirects tracks to Skeleton3D, strips horizontal Hips motion
## on locomotion/strafe clips, sets looping, and slices Pistol_Aim.fbx into aim & holster.
##
## Run once in Godot 4.3 Editor after importing assets (Ctrl+Shift+X).

const OUT_LIB_PATH := "res://police/cop_animations.tres"

const CLIPS := [
	["walk", "res://assets/police/Walk_2.fbx", true, true],
	["pistol_walk", "res://assets/police/Pistol_Walk.fbx", true, true],
	["pistol_strafe", "res://assets/police/Pistol_Strafe.fbx", true, true],
	["pistol_idle", "res://assets/police/Pistol_Aim.fbx", true, false],
	["run", "res://assets/police/Running.fbx", true, true],
	["shooting", "res://assets/police/Shooting.fbx", false, false],
	["boxing_1", "res://assets/police/Boxing_1.fbx", false, false],
	["boxing_2", "res://assets/police/Boxing_2.fbx", false, false],
	["boxing_4", "res://assets/police/Boxing_4.fbx", false, false],
	["jump", "res://assets/police/Jumping.fbx", false, false],
	["dying", "res://assets/police/Walking_To_Dying.fbx", false, false],
	["fallen_idle", "res://assets/police/Fallen_Idle.fbx", true, false],
]

func _run() -> void:
	var lib := AnimationLibrary.new()
	var added := 0

	for spec in CLIPS:
		var clip_name: String = spec[0]
		var path: String = spec[1]
		var should_loop: bool = spec[2]
		var strip_xz: bool = spec[3]
		if not ResourceLoader.exists(path):
			push_warning("police_anim_builder: missing " + path)
			continue
		var anim := _extract_first_animation(path)
		if anim == null:
			continue
		var out_a := anim.duplicate(true) as Animation
		_redirect_tracks_to_skeleton(out_a)
		if strip_xz:
			_strip_hips_horizontal(out_a)
		out_a.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
		lib.add_animation(clip_name, out_a)
		added += 1

	# Slice Pistol_Aim.fbx into aim (0..1.2s) and holster (1.5..5.0s)
	if ResourceLoader.exists("res://assets/police/Pistol_Aim.fbx"):
		var aim_src := _extract_first_animation("res://assets/police/Pistol_Aim.fbx")
		if aim_src != null:
			var aim_clip := _slice_animation(aim_src, 0.0, 1.2)
			_redirect_tracks_to_skeleton(aim_clip)
			lib.add_animation("aim", aim_clip)
			var hol_clip := _slice_animation(aim_src, 1.5, 5.0)
			_redirect_tracks_to_skeleton(hol_clip)
			lib.add_animation("holster", hol_clip)
			added += 2

	var err := ResourceSaver.save(lib, OUT_LIB_PATH)
	if err == OK:
		print("police_anim_builder: saved %s (%d clips)" % [OUT_LIB_PATH, added])
	else:
		push_error("police_anim_builder: save failed (err %d)" % err)

func _extract_first_animation(path: String) -> Animation:
	var sc := load(path) as PackedScene
	if sc == null:
		return null
	var inst := sc.instantiate()
	var ap := _find_anim_player(inst)
	var result: Animation = null
	if ap != null:
		var names := ap.get_animation_list()
		if names.size() > 0:
			var a := ap.get_animation(names[0])
			if a != null:
				result = a.duplicate(true) as Animation
	inst.queue_free()
	return result

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var p := _find_anim_player(c)
		if p != null:
			return p
	return null

func _redirect_tracks_to_skeleton(anim: Animation) -> void:
	for i in range(anim.get_track_count()):
		var p := String(anim.track_get_path(i))
		var colon := p.find(":")
		if colon >= 0:
			var bone := p.substr(colon + 1)
			anim.track_set_path(i, NodePath("Skeleton3D:" + bone))

func _strip_hips_horizontal(anim: Animation) -> void:
	for i in range(anim.get_track_count()):
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var p := String(anim.track_get_path(i))
		if "Hips" in p:
			var kcount := anim.track_get_key_count(i)
			if kcount == 0:
				continue
			var first_v: Vector3 = anim.track_get_key_value(i, 0)
			for k in range(kcount):
				var v: Vector3 = anim.track_get_key_value(i, k)
				anim.track_set_key_value(i, k, Vector3(first_v.x, v.y, first_v.z))

func _slice_animation(src: Animation, t_start: float, t_end: float) -> Animation:
	var out := Animation.new()
	out.length = maxf(0.1, t_end - t_start)
	for i in range(src.get_track_count()):
		var tt := src.track_get_type(i)
		var nt := out.add_track(tt)
		out.track_set_path(nt, src.track_get_path(i))
		for k in range(src.track_get_key_count(i)):
			var kt := src.track_get_key_time(i, k)
			if kt >= t_start and kt <= t_end:
				out.track_insert_key(nt, kt - t_start, src.track_get_key_value(i, k))
	return out
