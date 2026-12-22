extends Node
class_name PoliceMelee

## Police melee combat using boxing_1 / boxing_2 / boxing_4 clips,
## timed hit window, pause between attacks, and player stun/knockdown counter.

var config: PoliceConfig = null
var owner_cop: PoliceAI = null
var _cooldown: float = 0.0
var _pending_hit_timer: float = 0.0
var _pending_target: Node3D = null
var _stun_hits: int = 0
var _fallen_timer: float = 0.0

func setup(p_cop: PoliceAI, p_config: PoliceConfig) -> void:
	owner_cop = p_cop
	config = p_config

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	if _fallen_timer > 0.0:
		_fallen_timer -= delta
		if _fallen_timer <= 0.0 and owner_cop != null and not owner_cop.is_dead and owner_cop.state == PoliceAI.State.STUNNED:
			owner_cop.set_state(PoliceAI.State.COMBAT)
	if _pending_hit_timer > 0.0:
		_pending_hit_timer -= delta
		if _pending_hit_timer <= 0.0 and _pending_target != null and is_instance_valid(_pending_target):
			if owner_cop != null and not owner_cop.is_dead and owner_cop.state != PoliceAI.State.STUNNED:
				var dist := owner_cop.global_position.distance_to(_pending_target.global_position)
				if dist <= config.melee_range_m + 0.55 and _pending_target.has_method("take_damage"):
					_pending_target.take_damage(config.melee_damage)
					Input.vibrate_handheld(55)
			_pending_target = null

func try_attack(target: Node3D) -> bool:
	if owner_cop == null or owner_cop.is_dead or target == null or _cooldown > 0.0 or owner_cop.state == PoliceAI.State.STUNNED:
		return false
	if owner_cop.global_position.distance_to(target.global_position) > config.melee_range_m + 0.35:
		return false
	var clips := ["boxing_1", "boxing_2", "boxing_4"]
	var chosen: String = clips[randi() % clips.size()]
	owner_cop.play_clip(chosen, 0.15)
	_cooldown = randf_range(config.melee_pause_min_s, config.melee_pause_max_s)
	_pending_target = target
	_pending_hit_timer = 0.25
	return true

func register_player_hit() -> bool:
	_stun_hits += 1
	if _stun_hits >= config.stun_hits_to_fall:
		_stun_hits = 0
		_fallen_timer = config.fallen_duration_s
		if owner_cop != null and not owner_cop.is_dead:
			owner_cop.set_state(PoliceAI.State.STUNNED)
		return true
	return false
