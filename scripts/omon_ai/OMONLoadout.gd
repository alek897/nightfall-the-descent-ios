class_name OMONLoadout
extends Resource

enum Role {
	SQUAD_LEADER,
	ASSAULTER,
	SHIELD,
	MARKSMAN,
	GRENADIER,
	MEDIC,
	BREACHER,
	NEGOTIATOR,
}

enum Experience {
	ROOKIE,
	EXPERIENCED,
	VETERAN,
}

@export_group("Роль и опыт")
@export var role: Role = Role.ASSAULTER
@export var role_display_name: String = "Штурмовик"
@export var experience: Experience = Experience.EXPERIENCED

@export_group("Оружие и снаряжение")
@export var primary_weapon_id: String = "ak12"
@export var secondary_weapon_id: String = "pm"
@export var max_mag_ammo: int = 30
@export var reserve_ammo: int = 180
@export var weapon_damage: float = 10.0
@export var burst_size_min: int = 3
@export var burst_size_max: int = 5
@export var effective_range: float = 95.0
@export var fire_interval: float = 0.14

@export var has_ballistic_shield: bool = false
@export var shield_max_durability: float = 420.0
@export var frag_grenades: int = 0
@export var smoke_grenades: int = 1
@export var flash_grenades: int = 1
@export var has_medkit: bool = false
@export var has_breach_charge: bool = false
@export var has_megaphone: bool = false
@export var has_nvg_thermal: bool = true

@export_group("Броня")
@export_range(0, 5) var helmet_class: int = 2
@export_range(0, 5) var vest_class: int = 4
@export var helmet_max_hp: float = 90.0
@export var vest_max_hp: float = 160.0

@export_group("Характеристики")
@export_range(0.15, 1.5) var reaction_time: float = 0.28
@export_range(0.1, 1.0) var base_accuracy: float = 0.78
@export_range(0.0, 1.0) var coolness: float = 0.85
@export_range(20.0, 150.0) var max_stamina: float = 100.0
@export_range(0.0, 1.0) var base_morale: float = 0.95
@export var vision_range: float = 65.0
@export var vision_fov_deg: float = 105.0
@export var hearing_range: float = 48.0
@export var move_speed_walk: float = 2.2
@export var move_speed_tactical: float = 3.6
@export var move_speed_sprint: float = 5.2

static func create_preset(p_role: Role, p_exp: Experience = Experience.EXPERIENCED) -> OMONLoadout:
	var l := OMONLoadout.new()
	l.role = p_role
	l.experience = p_exp
	match p_role:
		Role.SQUAD_LEADER:
			l.role_display_name = "Командир"
			l.primary_weapon_id = "ak12"
			l.smoke_grenades = 2
			l.flash_grenades = 1
			l.coolness = 0.95
			l.base_accuracy = 0.82
			l.reaction_time = 0.22
			l.vision_range = 75.0
		Role.ASSAULTER:
			l.role_display_name = "Штурмовик"
			l.primary_weapon_id = "as_val"
			l.weapon_damage = 11.0
			l.smoke_grenades = 1
			l.flash_grenades = 2
			l.base_accuracy = 0.80
			l.reaction_time = 0.24
		Role.SHIELD:
			l.role_display_name = "Щитовик"
			l.primary_weapon_id = "pp19_vityaz"
			l.weapon_damage = 8.0
			l.has_ballistic_shield = true
			l.shield_max_durability = 480.0
			l.vest_class = 4
			l.vest_max_hp = 200.0
			l.move_speed_tactical = 2.7
			l.move_speed_sprint = 4.0
			l.base_accuracy = 0.68
		Role.MARKSMAN:
			l.role_display_name = "Снайпер"
			l.primary_weapon_id = "svd"
			l.max_mag_ammo = 10
			l.reserve_ammo = 60
			l.weapon_damage = 28.0
			l.burst_size_min = 1
			l.burst_size_max = 1
			l.fire_interval = 1.15
			l.effective_range = 240.0
			l.vision_range = 175.0
			l.vision_fov_deg = 62.0
			l.base_accuracy = 0.88
			l.vest_class = 3
		Role.GRENADIER:
			l.role_display_name = "Гранатомётчик"
			l.primary_weapon_id = "ak12_gp"
			l.frag_grenades = 2
			l.smoke_grenades = 3
			l.flash_grenades = 2
			l.base_accuracy = 0.74
		Role.MEDIC:
			l.role_display_name = "Медик"
			l.primary_weapon_id = "pp19_vityaz"
			l.weapon_damage = 7.5
			l.has_medkit = true
			l.smoke_grenades = 3
			l.coolness = 0.90
		Role.BREACHER:
			l.role_display_name = "Взломщик"
			l.primary_weapon_id = "saiga12"
			l.max_mag_ammo = 8
			l.reserve_ammo = 48
			l.weapon_damage = 16.0
			l.burst_size_min = 1
			l.burst_size_max = 2
			l.effective_range = 28.0
			l.has_breach_charge = true
			l.flash_grenades = 2
		Role.NEGOTIATOR:
			l.role_display_name = "Переговорщик"
			l.primary_weapon_id = "pm"
			l.max_mag_ammo = 8
			l.reserve_ammo = 32
			l.weapon_damage = 6.0
			l.has_megaphone = true
			l.vest_class = 2
			l.coolness = 0.98

	match p_exp:
		Experience.ROOKIE:
			l.reaction_time *= 1.25
			l.base_accuracy *= 0.88
			l.coolness *= 0.85
		Experience.VETERAN:
			l.reaction_time *= 0.80
			l.base_accuracy = minf(l.base_accuracy * 1.09, 0.95)
			l.coolness = minf(l.coolness * 1.12, 1.0)
	return l
