class_name SpikyMonster
extends CharacterBody3D

## Halloween × RE4 Boss Monster (Spiky from spiky_fps_creator.glb)
## Segments the single 37.80s 'spikyanim' clip into idle, walk, run,
## all 4 attack stages, knockdown death, rise/revive, and final death.
## After 4 knockdown stages it finally dies permanently!

signal stage_changed(stage: int, max_stages: int, hp: float, max_hp: float)
signal monster_downed(stage: int)
signal monster_revived(stage: int)
signal monster_defeated()

enum State { IDLE, WALK, RUN, ATTACK, DOWN, RISE, FINAL_DEAD }

const MAX_STAGES := 4
const STAGE_MAX_HP := [140.0, 165.0, 190.0, 220.0]
const DOWN_LIE_TIME := 4.2
const ATTACK_RANGE := 2.45
const RUN_RANGE := 18.0
const GRAVITY := 18.0

# Exact segments discovered from motion-energy analysis of spikyanim (0.0 .. 37.80s)
const ANIM_SEGMENTS := {
	"idle":      {"start": 0.00,  "end": 4.00,  "loop": true},
	"run":       {"start": 4.00,  "end": 8.00,  "loop": true},
	"attack_1":  {"start": 8.00,  "end": 11.20, "loop": false},
	"idle_look": {"start": 11.20, "end": 14.00, "loop": true},
	"attack_2":  {"start": 14.00, "end": 16.50, "loop": false},
	"attack_3":  {"start": 16.50, "end": 20.00, "loop": false},
	"die_down":  {"start": 20.00, "end": 23.00, "loop": false},
	"rise":      {"start": 23.00, "end": 25.00, "loop": false},
	"attack_4":  {"start": 25.00, "end": 28.00, "loop": false},
	"walk":      {"start": 28.00, "end": 35.50, "loop": true},
	"die_final": {"start": 35.50, "end": 37.80, "loop": false},
}

var target_player: Node3D = null
var stage := 1
var max_hp := 140.0
var hp := 140.0
var state: State = State.WALK
var _state_timer := 0.0
var _step_timer := 0.0
var _scream_timer := 4.5
var _hit_applied := false
var _attack_stage_idx := 0
var _flash_timer := 0.0

var _model_root: Node3D = null
var _anim: AnimationPlayer = null
var _aura_light: OmniLight3D = null
var _step_sfx: AudioStreamPlayer3D = null
var _voice_sfx: AudioStreamPlayer3D = null
var _atk_sfx: AudioStreamPlayer3D = null
var _stream_scream_1: AudioStream = null
var _stream_scream_2: AudioStream = null
var _stream_death: AudioStream = null
var _stream_attack: AudioStream = null

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	_build_collider()
	_load_audio()
	_load_model_and_slice_anims()
	_emit_stage()
	_play_anim("walk")

func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.55
	cap.height = 1.95
	cs.shape = cap
	cs.position = Vector3(0.0, 1.0, 0.0)
	add_child(cs)

func _load_audio() -> void:
	if ResourceLoader.exists("res://assets/audio/horror/monster_scream_1.wav"):
		_stream_scream_1 = load("res://assets/audio/horror/monster_scream_1.wav")
	if ResourceLoader.exists("res://assets/audio/horror/monster_scream_2.wav"):
		_stream_scream_2 = load("res://assets/audio/horror/monster_scream_2.wav")
	if ResourceLoader.exists("res://assets/audio/horror/monster_death.wav"):
		_stream_death = load("res://assets/audio/horror/monster_death.wav")
	if ResourceLoader.exists("res://assets/audio/horror/monster_attack.wav"):
		_stream_attack = load("res://assets/audio/horror/monster_attack.wav")

	_step_sfx = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/horror/monster_step.wav"):
		_step_sfx.stream = load("res://assets/audio/horror/monster_step.wav")
	_step_sfx.volume_db = 4.0
	_step_sfx.unit_size = 6.5
	_step_sfx.max_distance = 38.0
	_step_sfx.position = Vector3(0.0, 0.25, 0.0)
	add_child(_step_sfx)

	_voice_sfx = AudioStreamPlayer3D.new()
	_voice_sfx.volume_db = 6.0
	_voice_sfx.unit_size = 9.0
	_voice_sfx.max_distance = 55.0
	_voice_sfx.position = Vector3(0.0, 1.85, 0.0)
	add_child(_voice_sfx)

	_atk_sfx = AudioStreamPlayer3D.new()
	_atk_sfx.stream = _stream_attack
	_atk_sfx.volume_db = 5.0
	_atk_sfx.unit_size = 6.0
	_atk_sfx.max_distance = 32.0
	_atk_sfx.position = Vector3(0.0, 1.4, 0.0)
	add_child(_atk_sfx)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var f := _find_anim_player(c)
		if f != null:
			return f
	return null

func _load_model_and_slice_anims() -> void:
	_model_root = Node3D.new()
	_model_root.name = "MonsterModel"
	add_child(_model_root)

	var path := "res://assets/models/spiky_monster.glb"
	if ResourceLoader.exists(path):
		var sc := load(path) as PackedScene
		if sc != null:
			var inst := sc.instantiate() as Node3D
			# Raw height ~92.85 -> scale to menacing 2.25m monster
			inst.scale = Vector3.ONE * 0.0242
			_model_root.add_child(inst)
			_anim = _find_anim_player(inst)
			if _anim != null:
				_slice_spikyanim()

	# Eerie crimson monster aura light so you see it emerging from the fog
	_aura_light = OmniLight3D.new()
	_aura_light.position = Vector3(0.0, 1.65, 0.45)
	_aura_light.light_color = Color(1.0, 0.16, 0.10)
	_aura_light.light_energy = 1.15
	_aura_light.omni_range = 6.5
	_aura_light.shadow_enabled = false
	add_child(_aura_light)

func _slice_spikyanim() -> void:
	var src_name := ""
	for n in _anim.get_animation_list():
		if n != "RESET":
			src_name = n
			break
	if src_name == "":
		return
	var src: Animation = _anim.get_animation(src_name)
	if src == null:
		return

	var lib := AnimationLibrary.new()
	var t_count: int = src.get_track_count()

	for seg_name in ANIM_SEGMENTS.keys():
		var info: Dictionary = ANIM_SEGMENTS[seg_name]
		var t_start: float = info["start"]
		var t_end: float = info["end"]
		var dur: float = maxf(0.05, t_end - t_start)

		var dst := Animation.new()
		dst.length = dur
		dst.loop_mode = Animation.LOOP_LINEAR if info["loop"] else Animation.LOOP_NONE

		for ti in range(t_count):
			var ttype := src.track_get_type(ti)
			var dst_ti := dst.add_track(ttype)
			dst.track_set_path(dst_ti, src.track_get_path(ti))
			dst.track_set_interpolation_type(dst_ti, src.track_get_interpolation_type(ti))

			var kc := src.track_get_key_count(ti)
			var copied := 0
			for ki in range(kc):
				var kt := src.track_get_key_time(ti, ki)
				if kt >= t_start - 0.001 and kt <= t_end + 0.001:
					var val = src.track_get_key_value(ti, ki)
					if ttype == Animation.TYPE_POSITION_3D or ttype == Animation.TYPE_ROTATION_3D or ttype == Animation.TYPE_SCALE_3D:
						dst.track_insert_key(dst_ti, clampf(kt - t_start, 0.0, dur), val)
					else:
						dst.track_insert_key(dst_ti, clampf(kt - t_start, 0.0, dur), val)
					copied += 1

			# Guarantee valid boundary keyframes if segment fell between sparse keys
			if copied == 0 and kc > 0:
				var k0 := src.track_get_key_value(ti, 0)
				dst.track_insert_key(dst_ti, 0.0, k0)
				dst.track_insert_key(dst_ti, dur, k0)

		lib.add_animation(seg_name, dst)

	_anim.add_animation_library("horror", lib)

func _play_anim(anim_short: String, blend := 0.18, speed := 1.0) -> void:
	if _anim == null:
		return
	var full := "horror/" + anim_short
	if _anim.has_animation(full):
		if _anim.current_animation != full or not _anim.is_playing():
			_anim.play(full, blend, speed)

func _emit_stage() -> void:
	stage_changed.emit(stage, MAX_STAGES, hp, max_hp)

func _play_voice(stream: AudioStream, pitch := 1.0) -> void:
	if _voice_sfx != null and stream != null:
		_voice_sfx.stream = stream
		_voice_sfx.pitch_scale = pitch
		_voice_sfx.play()

func reset_boss(spawn_pos: Vector3) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	stage = 1
	max_hp = STAGE_MAX_HP[0]
	hp = max_hp
	state = State.WALK
	_state_timer = 0.0
	_attack_stage_idx = 0
	if _aura_light != null:
		_aura_light.light_energy = 1.15
	_play_anim("walk", 0.1)
	_play_voice(_stream_scream_1, 0.95)
	_emit_stage()

func take_damage(amount: float, hit_pos: Vector3, _is_bullet: bool = true) -> void:
	if state == State.FINAL_DEAD or state == State.DOWN or state == State.RISE:
		return
	hp -= amount
	_flash_timer = 0.12
	if get_tree() != null:
		CombatVFX.spawn_blood_impact(get_tree().current_scene, hit_pos, Vector3.UP)
	if hp <= 0.0:
		hp = 0.0
		_enter_down_or_death()
	else:
		# Occasional pain shriek when hit hard
		if randf() < 0.25 and _voice_sfx != null and not _voice_sfx.playing:
			_play_voice(_stream_scream_1, randf_range(1.05, 1.28))
	_emit_stage()

func _enter_down_or_death() -> void:
	velocity = Vector3.ZERO
	if stage >= MAX_STAGES:
		state = State.FINAL_DEAD
		_state_timer = 0.0
		_play_anim("die_final", 0.12, 1.0)
		_play_voice(_stream_death, 0.85)
		if _aura_light != null:
			_aura_light.light_energy = 0.0
		monster_defeated.emit()
		_emit_stage()
	else:
		state = State.DOWN
		_state_timer = DOWN_LIE_TIME + 2.6 # fall anim (~2.6s) + lie motionless (~4.2s)
		_play_anim("die_down", 0.12, 1.0)
		_play_voice(_stream_death, 1.0)
		if _aura_light != null:
			_aura_light.light_energy = 0.25
		monster_downed.emit(stage)
		_emit_stage()

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	# Brief red damage flash on monster light
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _aura_light != null:
			_aura_light.light_energy = 3.2
	elif _aura_light != null and state != State.DOWN and state != State.FINAL_DEAD:
		var pulse := sin(Time.get_ticks_msec() * 0.008) * 0.25
		_aura_light.light_energy = (1.1 + float(stage) * 0.35) + pulse

	if state == State.FINAL_DEAD:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	if state == State.DOWN:
		velocity.x = 0.0
		velocity.z = 0.0
		_state_timer -= delta
		if _state_timer <= 0.0:
			# Rise back up into the next stronger stage!
			stage += 1
			max_hp = STAGE_MAX_HP[clampi(stage - 1, 0, MAX_STAGES - 1)]
			hp = max_hp
			state = State.RISE
			_state_timer = 2.0
			_play_anim("rise", 0.18, 1.05)
			_play_voice(_stream_scream_2, 0.90 - float(stage) * 0.04)
			monster_revived.emit(stage)
			_emit_stage()
		move_and_slide()
		return

	if state == State.RISE:
		velocity.x = 0.0
		velocity.z = 0.0
		_state_timer -= delta
		if _state_timer <= 0.0:
			state = State.RUN
			_play_anim("run", 0.2, 1.05 + float(stage) * 0.06)
		move_and_slide()
		return

	if target_player == null or not is_instance_valid(target_player):
		move_and_slide()
		return

	var to_p := target_player.global_position - global_position
	var horiz := Vector3(to_p.x, 0.0, to_p.z)
	var dist := horiz.length()
	var dir := horiz.normalized() if dist > 0.05 else Vector3.FORWARD

	# Smoothly face Jason
	if state != State.ATTACK:
		var target_yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 5.2))

	# Creepy random screams while stalking/chasing
	_scream_timer -= delta
	if _scream_timer <= 0.0 and state != State.ATTACK:
		_scream_timer = randf_range(7.0, 12.5)
		if randf() < 0.55:
			_play_voice(_stream_scream_1, randf_range(0.88, 1.08))
		else:
			_play_voice(_stream_scream_2, randf_range(0.82, 1.0))

	if state == State.ATTACK:
		velocity.x = 0.0
		velocity.z = 0.0
		_state_timer -= delta
		# Apply slash damage mid-swing
		if not _hit_applied and _state_timer < 0.95:
			_hit_applied = true
			if _atk_sfx != null and _stream_attack != null:
				_atk_sfx.pitch_scale = randf_range(0.88, 1.12)
				_atk_sfx.play()
			if dist < ATTACK_RANGE + 0.85 and target_player.has_method("take_damage"):
				var dmg := 12.0 + float(stage) * 4.5
				target_player.take_damage(dmg)
		if _state_timer <= 0.0:
			state = State.WALK if dist > RUN_RANGE else State.RUN
		move_and_slide()
		return

	# Choose attack / run / walk
	if dist <= ATTACK_RANGE:
		state = State.ATTACK
		_hit_applied = false
		_attack_stage_idx = (_attack_stage_idx + 1) % 4
		var atk_name := "attack_%d" % (_attack_stage_idx + 1)
		_state_timer = 1.65
		_play_anim(atk_name, 0.14, 1.15)
		_play_voice(_stream_scream_1, randf_range(0.92, 1.18))
	elif dist <= RUN_RANGE or stage >= 3:
		state = State.RUN
		var run_spd := 3.55 + float(stage - 1) * 0.42
		velocity.x = dir.x * run_spd
		velocity.z = dir.z * run_spd
		_play_anim("run", 0.22, 1.0 + float(stage - 1) * 0.08)
		_tick_footsteps(delta, 0.38)
	else:
		state = State.WALK
		var walk_spd := 2.05 + float(stage - 1) * 0.22
		velocity.x = dir.x * walk_spd
		velocity.z = dir.z * walk_spd
		_play_anim("walk", 0.25, 1.0)
		_tick_footsteps(delta, 0.68)

	move_and_slide()

func _tick_footsteps(delta: float, interval: float) -> void:
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = interval
		if _step_sfx != null and _step_sfx.stream != null:
			_step_sfx.pitch_scale = randf_range(0.82, 1.06)
			_step_sfx.play()
