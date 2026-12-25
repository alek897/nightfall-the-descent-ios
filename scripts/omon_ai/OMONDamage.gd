class_name OMONDamage
extends Node

enum HitZone { HEAD, TORSO, LIMB }

signal hit_taken(zone: HitZone, final_damage: float, shooter: Node3D, from_pos: Vector3)
signal shield_hit(remaining_durability: float, broken: bool)
signal armor_broken(zone: HitZone)
signal downed(shooter: Node3D)
signal revived(by_medic: Node3D)
signal died(shooter: Node3D)

@export var max_hp: float = 120.0
@export var bleedout_time: float = 35.0
@export var shield_half_angle_deg: float = 60.0

var hp: float = 120.0
var helmet_class: int = 2
var vest_class: int = 4
var helmet_hp: float = 90.0
var vest_hp: float = 160.0
var has_shield: bool = false
var shield_hp: float = 0.0
var limb_injury_level: float = 0.0
var is_downed: bool = false
var is_dead: bool = false
var bleedout_timer: float = 0.0
var _owner_unit: Node3D = null

func setup(unit: Node3D, loadout: OMONLoadout) -> void:
	_owner_unit = unit
	hp = max_hp
	helmet_class = loadout.helmet_class
	vest_class = loadout.vest_class
	helmet_hp = loadout.helmet_max_hp
	vest_hp = loadout.vest_max_hp
	has_shield = loadout.has_ballistic_shield
	shield_hp = loadout.shield_max_durability if has_shield else 0.0
	is_downed = false
	is_dead = false
	limb_injury_level = 0.0

func tick(delta: float) -> void:
	if is_dead or not is_downed:
		return
	bleedout_timer -= delta
	if bleedout_timer <= 0.0:
		is_dead = true
		died.emit(null)

func apply_damage(raw_damage: float, zone: HitZone, shooter: Node3D, from_pos: Vector3, armor_pen: float = 0.25) -> float:
	if is_dead or not is_instance_valid(_owner_unit):
		return 0.0

	if has_shield and shield_hp > 0.0:
		var fwd: Vector3 = _owner_unit.global_transform.basis.z.normalized()
		var to_shooter: Vector3 = from_pos - _owner_unit.global_position
		to_shooter.y = 0.0
		if to_shooter.length_squared() > 0.01:
			var ang: float = rad_to_deg(fwd.angle_to(to_shooter.normalized()))
			if ang <= shield_half_angle_deg:
				shield_hp = maxf(0.0, shield_hp - raw_damage)
				var broken: bool = shield_hp <= 0.0
				if broken:
					has_shield = false
				shield_hit.emit(shield_hp, broken)
				return 0.0

	var final_dmg: float = raw_damage
	match zone:
		HitZone.HEAD:
			if helmet_hp > 0.0 and armor_pen < 0.75:
				var red: float = clampf(0.18 * helmet_class - armor_pen * 0.4, 0.1, 0.65)
				helmet_hp = maxf(0.0, helmet_hp - raw_damage * 0.85)
				final_dmg = raw_damage * (1.0 - red) * 1.55
				if helmet_hp <= 0.0:
					armor_broken.emit(HitZone.HEAD)
			else:
				final_dmg = raw_damage * 2.1
		HitZone.TORSO:
			if vest_hp > 0.0:
				var red: float = clampf(0.16 * vest_class - armor_pen * 0.30, 0.15, 0.72)
				vest_hp = maxf(0.0, vest_hp - raw_damage * (0.75 + armor_pen * 0.4))
				final_dmg = raw_damage * (1.0 - red)
				if vest_hp <= 0.0:
					armor_broken.emit(HitZone.TORSO)
		HitZone.LIMB:
			final_dmg = raw_damage * 0.62
			limb_injury_level = minf(1.0, limb_injury_level + 0.25)

	hp -= final_dmg
	hit_taken.emit(zone, final_dmg, shooter, from_pos)

	if hp <= 0.0:
		if not is_downed:
			if zone == HitZone.HEAD and helmet_hp <= 0.0 and raw_damage >= 55.0:
				is_dead = true
				died.emit(shooter)
			else:
				is_downed = true
				hp = 20.0
				bleedout_timer = bleedout_time
				downed.emit(shooter)
		else:
			is_dead = true
			died.emit(shooter)
	return final_dmg

func revive_by_medic(medic: Node3D) -> void:
	if is_dead or not is_downed:
		return
	is_downed = false
	hp = max_hp * 0.55
	limb_injury_level = maxf(0.0, limb_injury_level - 0.5)
	revived.emit(medic)

func get_speed_multiplier() -> float:
	if is_downed:
		return 0.22
	return lerpf(1.0, 0.68, limb_injury_level)

func get_accuracy_penalty() -> float:
	if is_downed:
		return 0.70
	return limb_injury_level * 0.40
