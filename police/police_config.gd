extends Resource
class_name PoliceConfig

## Single source of truth for all numeric parameters of the New York Crimes police system.

# --- Health & Movement ---
@export var cop_max_hp: float = 100.0
@export var swat_max_hp: float = 160.0
@export var patrol_speed: float = 1.7
@export var pistol_walk_speed: float = 2.7
@export var strafe_speed: float = 2.2
@export var chase_speed_mult: float = 1.6 # Fallback sprint multiplier without Pistol_Run.fbx
@export var jump_obstacle_max_h: float = 1.2
@export var max_active_cops: int = 8

# --- Vision & Hearing ---
@export var vision_cone_deg: float = 110.0
@export var vision_range_m: float = 35.0
@export var hearing_gunshot_m: float = 60.0
@export var hearing_fight_m: float = 12.0
@export var radio_alert_delay_s: float = 1.5
@export var stuck_repath_s: float = 2.0

# --- Spawning & Pooling ---
@export var spawn_min_dist_m: float = 40.0
@export var despawn_dist_m: float = 120.0
@export var ai_tick_near_hz: float = 10.0
@export var ai_tick_far_hz: float = 3.0
@export var ai_far_dist_m: float = 45.0

# --- Weapon & Shooting ---
@export var gun_damage: float = 11.0
@export var mag_size: int = 15
@export var reload_time_s: float = 1.8
@export var draw_time_s: float = 0.3
@export var warn_wait_s: float = 2.0
@export var first_shot_delay_min_s: float = 0.4
@export var first_shot_delay_max_s: float = 0.8
@export var fire_interval_min_s: float = 0.6
@export var fire_interval_max_s: float = 1.2
@export var hit_chance_close: float = 0.65 # <= 8m
@export var hit_chance_mid: float = 0.40   # <= 20m
@export var hit_chance_far: float = 0.20   # > 20m
@export var moving_target_penalty: float = 0.25
@export var muzzle_flash_s: float = 0.05
@export var tracer_duration_s: float = 0.08
@export var recoil_kick_deg: float = 10.0
@export var recoil_recover_s: float = 0.12

# --- Melee ---
@export var melee_range_m: float = 1.8
@export var melee_damage: float = 10.0
@export var melee_pause_min_s: float = 0.8
@export var melee_pause_max_s: float = 1.5
@export var stun_hits_to_fall: int = 3
@export var fallen_duration_s: float = 4.0

# --- Wanted System ---
@export var star_thresholds: PackedInt32Array = PackedInt32Array([10, 50, 120, 250, 450])
@export var escape_times_s: PackedFloat32Array = PackedFloat32Array([20.0, 30.0, 45.0, 60.0, 90.0])
@export var witness_call_time_s: float = 5.0
@export var arrest_hold_time_s: float = 2.0
@export var arrest_fine_per_star: int = 150

# Crime points
@export var pts_hit_civilian: int = 10
@export var pts_steal_car: int = 20
@export var pts_gunshot_city: int = 25
@export var pts_hit_cop: int = 40
@export var pts_kill_civilian: int = 60
@export var pts_kill_cop: int = 120

# --- Vehicles ---
@export var car_stop_dist_m: float = 8.0
@export var car_ram_min_stars: int = 3

# --- Voice ---
@export var voice_phrase_cooldown_s: float = 15.0
@export var voice_cop_cooldown_s: float = 4.0
