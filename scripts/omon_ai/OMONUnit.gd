class_name OMONUnit
extends CharacterBody3D

@export var loadout: OMONLoadout
@export_range(0.5, 1.5) var difficulty: float = 1.0
@export var lod_far_distance: float = 100.0
@export var near_think_interval: float = 0.14
@export var far_think_interval: float = 1.50

var perception: OMONPerception
var threat_eval: OMONThreatEvaluator
var cover_sys: OMONCoverSystem
var bullet_avoid: OMONBulletAvoidance
var arrest_sys: OMONArrest
var damage_sys: OMONDamage
var fsm: OMONStateMachine
var bt: OMONBehaviorTree
var comms: OMONComms
var debug_draw: OMONDebug

var _think_timer: float = 0.0
var _player_ref: Node3D = null
var current_target: Node3D = null
var assigned_cover: Vector3 = Vector3.INF
var ammo_in_mag: int = 30
var stress: float = 0.0

func _ready() -> void:
	add_to_group("police")
	add_to_group("omon")
	if loadout == null:
		loadout = OMONLoadout.create_preset(OMONLoadout.Role.ASSAULTER)
	ammo_in_mag = loadout.max_mag_ammo

	perception = OMONPerception.new()
	threat_eval = OMONThreatEvaluator.new()
	cover_sys = OMONCoverSystem.new()
	bullet_avoid = OMONBulletAvoidance.new()
	arrest_sys = OMONArrest.new()
	damage_sys = OMONDamage.new()
	fsm = OMONStateMachine.new()
	bt = OMONBehaviorTree.new()
	for n in [perception, threat_eval, cover_sys, bullet_avoid, arrest_sys, damage_sys, fsm, bt]:
		add_child(n)

	perception.setup(self, loadout)
	damage_sys.setup(self, loadout)

func bind_squad_context(p_comms: OMONComms, p_player: Node3D) -> void:
	comms = p_comms
	_player_ref = p_player

func _physics_process(delta: float) -> void:
	if damage_sys.is_dead:
		return
	damage_sys.tick(delta)
	bullet_avoid.tick(delta)
	fsm.tick(delta)
	stress = maxf(0.0, stress - delta * 0.14)

	var dist_to_player: float = global_position.distance_to(_player_ref.global_position) if is_instance_valid(_player_ref) else 999.0
	var interval: float = near_think_interval if dist_to_player < lod_far_distance else far_think_interval
	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = interval
		_run_ai_tick()

func _run_ai_tick() -> void:
	if comms == null:
		return
	var candidates: Array[Node3D] = []
	if is_instance_valid(_player_ref):
		candidates.append(_player_ref)
	var visible_targets: Array[Node3D] = perception.scan_targets(candidates)
	current_target = threat_eval.evaluate_best_target(self, visible_targets, [])
	if is_instance_valid(current_target):
		var armed: bool = current_target.get("equipped_weapon") != null and str(current_target.get("equipped_weapon")) != "fist"
		comms.report_target(self, current_target, armed, false, false)

	var intel: OMONComms.TargetIntel = comms.get_primary_intel(14.0)
	var ctx := {
		"is_dead": damage_sys.is_dead,
		"is_downed": damage_sys.is_downed,
		"grenade_threat": comms.is_in_danger_zone(global_position),
		"needs_reload": ammo_in_mag <= 0,
		"can_arrest": is_instance_valid(current_target) and arrest_sys.is_suspect_surrendered(current_target),
		"has_visual": is_instance_valid(current_target),
		"target_dist": global_position.distance_to(current_target.global_position) if is_instance_valid(current_target) else 999.0,
		"should_suppress": is_instance_valid(current_target) and loadout.role == OMONLoadout.Role.GRENADIER,
		"can_peek": bullet_avoid.is_peeking() or bullet_avoid.start_peek(),
		"has_lkp": intel != null,
		"target_in_vehicle": intel != null and intel.is_in_vehicle,
	}
	fsm.request_state(bt.decide_state(ctx))
