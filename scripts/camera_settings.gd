extends Resource
class_name CameraSettings

## All tunable camera & aim-assist settings exposed in the in-game settings panel.
@export var sensitivity: float = 0.34          # Swipe look sensitivity (deg/px)
@export var camera_height: float = 1.68        # Pivot height above Alex's feet (m)
@export var follow_speed: float = 9.0          # Smooth follow & auto-return speed
@export var shake_enabled: bool = true         # Camera recoil/impact shake
@export var bob_enabled: bool = true           # Walk/run camera bobbing
@export var invert_y: bool = false             # Invert vertical swipe look
@export var invert_x: bool = false             # Invert horizontal swipe look
@export var aim_assist: bool = true            # Soft aim assist toward targets in reticle cone
@export var distance_index: int = 1            # 0=Close, 1=Medium, 2=Far
