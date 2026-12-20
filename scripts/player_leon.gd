extends CharacterBody3D

@export var walk_speed: float = 2.65
@export var run_speed: float = 4.95
@export var accel: float = 11.0
@export var decel: float = 14.0
@export var look_sensitivity: float = 0.0042
@export var turn_speed: float = 9.0
@export var gravity: float = 18.0

@onready var model_pivot: Node3D = $ModelPivot
@onready var leon_model: Node3D = $ModelPivot/LeonModel
@onready var cam_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var flashlight: SpotLight3D = $CameraPivot/Flashlight

# Mobile Touch HUD
@onready var joy_base: Control = $TouchHUD/JoystickBase
@onready var joy_knob: Control = $TouchHUD/JoystickBase/Knob
@onready var btn_run: Button = $TouchHUD/Actions/BtnRun
@onready var btn_light: Button = $TouchHUD/Actions/BtnLight

var yaw: float = 0.0
var pitch: float = -0.06
var is_running: bool = false
var flashlight_on: bool = true

# Multi-touch tracking (independent left joystick + right camera look)
var joy_touch_id: int = -1
var look_touch_id: int = -1
var joy_origin: Vector2 = Vector2.ZERO
var joy_vector: Vector2 = Vector2.ZERO
const JOY_MAX_RADIUS: float = 68.0

# Procedural gait animation (used when Leon GLB has no embedded Skeleton3D/AnimationPlayer)
var anim_player: AnimationPlayer = null
var anim_walk_name: String = ""
var anim_idle_name: String = ""
var walk_phase: float = 0.0
var base_model_pos: Vector3 = Vector3.ZERO
var base_model_rot: Vector3 = Vector3.ZERO

func _ready() -> void:
    base_model_pos = model_pivot.position
    base_model_rot = model_pivot.rotation
    yaw = rotation.y
    cam_pivot.rotation.x = pitch
    flashlight.visible = flashlight_on
    joy_base.modulate.a = 0.42
    _setup_hud_buttons()
    _detect_skeletal_animations()

func _setup_hud_buttons() -> void:
    if SettingsManager.language == "ru":
        btn_run.text = "БЕГ"
        btn_light.text = "СВЕТ"
    else:
        btn_run.text = "RUN"
        btn_light.text = "LIGHT"

    btn_run.pressed.connect(func():
        is_running = not is_running
        btn_run.modulate = Color(1.0, 0.35, 0.45, 1.0) if is_running else Color(1, 1, 1, 0.85)
    )
    btn_light.pressed.connect(func():
        flashlight_on = not flashlight_on
        flashlight.visible = flashlight_on
        btn_light.modulate = Color(1.0, 0.96, 0.72, 1.0) if flashlight_on else Color(0.65, 0.68, 0.72, 0.7)
    )

func _detect_skeletal_animations() -> void:
    # Auto-detect AnimationPlayer if user later replaces leon_kennedy.glb with a Mixamo/rigged GLB
    var stack: Array[Node] = [leon_model]
    while stack.size() > 0:
        var n: Node = stack.pop_back()
        if n is AnimationPlayer:
            anim_player = n as AnimationPlayer
            for a_name in anim_player.get_animation_list():
                var low := a_name.to_lower()
                if "walk" in low or "run" in low or "mixamo" in low:
                    anim_walk_name = a_name
                elif "idle" in low or "stand" in low:
                    anim_idle_name = a_name
            if anim_walk_name != "":
                anim_player.play(anim_walk_name)
            return
        for c in n.get_children():
            stack.append(c)

func _input(event: InputEvent) -> void:
    # Touch input (iPhone multi-touch)
    if event is InputEventScreenTouch:
        var e := event as InputEventScreenTouch
        var vp_w := get_viewport().get_visible_rect().size.x
        if e.pressed:
            if e.position.x < vp_w * 0.48 and joy_touch_id == -1:
                joy_touch_id = e.index
                joy_origin = e.position
                joy_base.position = e.position - joy_base.size * 0.5
                joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5
                joy_base.modulate.a = 0.88
            elif e.position.x >= vp_w * 0.48 and look_touch_id == -1:
                # Avoid hijacking touches over action buttons bottom-right
                var btn_zone := Rect2(vp_w - 280, get_viewport().get_visible_rect().size.y - 240, 280, 240)
                if not btn_zone.has_point(e.position):
                    look_touch_id = e.index
        else:
            if e.index == joy_touch_id:
                joy_touch_id = -1
                joy_vector = Vector2.ZERO
                joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5
                joy_base.modulate.a = 0.42
            elif e.index == look_touch_id:
                look_touch_id = -1

    elif event is InputEventScreenDrag:
        var d := event as InputEventScreenDrag
        if d.index == joy_touch_id:
            var delta_v := d.position - joy_origin
            if delta_v.length() > JOY_MAX_RADIUS:
                delta_v = delta_v.normalized() * JOY_MAX_RADIUS
            joy_vector = delta_v / JOY_MAX_RADIUS
            joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5 + delta_v
        elif d.index == look_touch_id:
            _apply_look(d.relative)

    # Mouse look fallback in desktop preview
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _apply_look(event.relative)

    # Keyboard shortcuts
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_F:
            flashlight_on = not flashlight_on
            flashlight.visible = flashlight_on

func _apply_look(rel: Vector2) -> void:
    yaw -= rel.x * look_sensitivity
    pitch = clamp(pitch - rel.y * look_sensitivity, deg_to_rad(-34.0), deg_to_rad(42.0))
    rotation.y = yaw
    cam_pivot.rotation.x = pitch

func _physics_process(delta: float) -> void:
    # Combine virtual joystick + keyboard WASD
    var input_dir := joy_vector
    var kb_x := Input.get_axis("ui_left", "ui_right")
    var kb_y := Input.get_axis("ui_up", "ui_down")
    if abs(kb_x) > 0.01 or abs(kb_y) > 0.01:
        input_dir = Vector2(kb_x, kb_y).limit_length(1.0)

    # Gravity
    if not is_on_floor():
        velocity.y -= gravity * delta
    elif velocity.y < 0.0:
        velocity.y = 0.0

    # Movement relative to camera yaw
    var forward := -global_transform.basis.z
    forward.y = 0.0
    forward = forward.normalized()
    var right := global_transform.basis.x
    right.y = 0.0
    right = right.normalized()

    var move_vec := (right * input_dir.x - forward * input_dir.y)
    var sprinting := is_running or Input.is_key_pressed(KEY_SHIFT)
    var target_spd := run_speed if sprinting else walk_speed
    var target_vel := move_vec * target_spd

    var rate := accel if move_vec.length() > 0.05 else decel
    velocity.x = move_toward(velocity.x, target_vel.x, rate * delta)
    velocity.z = move_toward(velocity.z, target_vel.z, rate * delta)

    move_and_slide()

    # Safety clamp: if ever falls far below floor, snap back smoothly
    if global_position.y < -15.0:
        global_position.y = 2.0
        velocity = Vector3.ZERO

    _animate_leon(delta, Vector2(velocity.x, velocity.z).length(), input_dir, sprinting)

func _animate_leon(delta: float, horiz_speed: float, input_dir: Vector2, sprinting: bool) -> void:
    # If a rigged skeletal animation exists, drive it directly
    if anim_player != null:
        if horiz_speed > 0.18:
            if anim_walk_name != "" and anim_player.current_animation != anim_walk_name:
                anim_player.play(anim_walk_name)
            anim_player.speed_scale = clamp(horiz_speed / walk_speed, 0.7, 1.85)
        else:
            if anim_idle_name != "" and anim_player.current_animation != anim_idle_name:
                anim_player.play(anim_idle_name)
                anim_player.speed_scale = 1.0
            else:
                anim_player.pause()
        return

    # Realistic procedural RE2 walk / run / idle motion for static mesh (zero jitter)
    if horiz_speed > 0.18:
        var freq := 11.2 if sprinting else 7.4
        walk_phase += delta * freq * clamp(horiz_speed / (run_speed if sprinting else walk_speed), 0.55, 1.25)
        var bob_y: float = absf(sin(walk_phase)) * (0.068 if sprinting else 0.042)
        var sway_z := sin(walk_phase) * (0.048 if sprinting else 0.028)
        var lean_x: float = (-0.095 if sprinting else -0.042) * clampf(horiz_speed / walk_speed, 0.0, 1.0)
        var yaw_turn: float = clampf(-input_dir.x * 0.28, -0.32, 0.32)

        model_pivot.position.y = lerp(model_pivot.position.y, base_model_pos.y + bob_y, delta * 14.0)
        model_pivot.rotation.z = lerp(model_pivot.rotation.z, base_model_rot.z + sway_z, delta * 10.0)
        model_pivot.rotation.x = lerp(model_pivot.rotation.x, base_model_rot.x + lean_x, delta * 10.0)
        model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, base_model_rot.y + yaw_turn, delta * turn_speed)
    else:
        walk_phase += delta * 1.85
        var breath_y := sin(walk_phase) * 0.012
        model_pivot.position.y = lerp(model_pivot.position.y, base_model_pos.y + breath_y, delta * 6.0)
        model_pivot.rotation.z = lerp(model_pivot.rotation.z, base_model_rot.z, delta * 8.0)
        model_pivot.rotation.x = lerp(model_pivot.rotation.x, base_model_rot.x, delta * 8.0)
        model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, base_model_rot.y, delta * 6.0)
