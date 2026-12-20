extends CharacterBody3D

@export var walk_speed: float = 4.2
@export var crouch_speed: float = 2.1
@export var jump_velocity: float = 5.4
@export var gravity: float = 16.0
@export var look_sensitivity: float = 0.0040
@export var mag_size: int = 30
@export var fire_rate: float = 0.085   # ~705 RPM crisp HK416 A7 auto

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var col_shape: CollisionShape3D = $CollisionShape3D
@onready var weapon_pivot: Node3D = $Head/Camera3D/WeaponPivot
@onready var weapon_model: Node3D = $Head/Camera3D/WeaponPivot/HK416Model
@onready var muzzle_light: OmniLight3D = $Head/Camera3D/WeaponPivot/MuzzleFlash

# HUD
@onready var joy_base: Control = $HUD/JoystickBase
@onready var joy_knob: Control = $HUD/JoystickBase/Knob
@onready var btn_fire: TextureButton = $HUD/BtnFire
@onready var btn_reload: TextureButton = $HUD/BtnReload
@onready var btn_ads: TextureButton = $HUD/BtnADS
@onready var btn_switch: TextureButton = $HUD/BtnSwitch
@onready var btn_grenade: TextureButton = $HUD/BtnGrenade
@onready var btn_knife: TextureButton = $HUD/BtnKnife
@onready var btn_jump: TextureButton = $HUD/BtnJump
@onready var btn_crouch: TextureButton = $HUD/BtnCrouch
@onready var btn_pause: TextureButton = $HUD/BtnPause

@onready var ammo_mag_lbl: Label = $HUD/AmmoPanel/HBox/MagLabel
@onready var ammo_res_lbl: Label = $HUD/AmmoPanel/HBox/ResLabel
@onready var pip_row: HBoxContainer = $HUD/AmmoPanel/PipRow
@onready var status_toast: Label = $HUD/StatusToast

@onready var cross_top: ColorRect = $HUD/Crosshair/Top
@onready var cross_bot: ColorRect = $HUD/Crosshair/Bottom
@onready var cross_left: ColorRect = $HUD/Crosshair/Left
@onready var cross_right: ColorRect = $HUD/Crosshair/Right

@onready var pause_overlay: ColorRect = $HUD/PauseOverlay
@onready var btn_resume: Button = $HUD/PauseOverlay/Panel/VBox/BtnResume
@onready var btn_refill: Button = $HUD/PauseOverlay/Panel/VBox/BtnRefill
@onready var btn_fps: Button = $HUD/PauseOverlay/Panel/VBox/BtnFPS
@onready var sens_slider: HSlider = $HUD/PauseOverlay/Panel/VBox/SensSlider
@onready var vol_slider: HSlider = $HUD/PauseOverlay/Panel/VBox/VolSlider

# Audio players
@onready var sfx_shots: Array[AudioStreamPlayer] = [
    $Audio/Shot1,
    $Audio/Shot2,
    $Audio/Shot3,
]
@onready var sfx_dry: AudioStreamPlayer = $Audio/DryFire
@onready var sfx_mag_out: AudioStreamPlayer = $Audio/MagOut
@onready var sfx_mag_in: AudioStreamPlayer = $Audio/MagIn
@onready var sfx_bolt: AudioStreamPlayer = $Audio/BoltRack
@onready var sfx_ads_in: AudioStreamPlayer = $Audio/AdsIn
@onready var sfx_ads_out: AudioStreamPlayer = $Audio/AdsOut
@onready var sfx_knife: AudioStreamPlayer = $Audio/Knife
@onready var sfx_grenade: AudioStreamPlayer = $Audio/Grenade
@onready var sfx_steps: Array[AudioStreamPlayer] = [$Audio/Step1, $Audio/Step2]
@onready var sfx_ambience: AudioStreamPlayer = $Audio/Ambience

# State
var ammo_in_mag: int = 30
var ammo_reserve: int = 120
var is_firing: bool = false
var is_reloading: bool = false
var is_ads: bool = false
var is_crouching: bool = false
var is_busy_action: bool = false
var is_paused_menu: bool = false

var yaw: float = 0.0
var pitch: float = 0.0
var fire_cd: float = 0.0
var muzzle_timer: float = 0.0
var step_timer: float = 0.0
var step_idx: int = 0
var shot_idx: int = 0
var bob_phase: float = 0.0
var recoil_offset: Vector3 = Vector3.ZERO
var recoil_pitch: float = 0.0
var cross_spread: float = 10.0

var base_weapon_pos: Vector3 = Vector3(0.02, -0.06, -0.10)
var ads_weapon_pos: Vector3 = Vector3(-0.08, -0.025, -0.06)

# Multi-touch tracking
var joy_touch_id: int = -1
var look_touch_id: int = -1
var joy_origin: Vector2 = Vector2.ZERO
var joy_vec: Vector2 = Vector2.ZERO
const JOY_MAX_R: float = 78.0

# HK416 A7 GLB AnimationPlayer timeline ("Scene" = 25.333s)
var anim_player: AnimationPlayer = null
var anim_name: String = ""
var seg_end_time: float = -1.0
var inspect_cycle: int = 0
var timeline_segments: Array[Dictionary] = [
    {"label": "DRAW / READY", "start": 0.0, "end": 2.0},
    {"label": "FIRE / RECOIL", "start": 2.0, "end": 3.8},
    {"label": "BURST / CHECK", "start": 4.0, "end": 6.6},
    {"label": "TACTICAL RELOAD", "start": 7.0, "end": 10.2},
    {"label": "EMPTY RELOAD", "start": 10.5, "end": 14.3},
    {"label": "INSPECT RIFLE", "start": 15.0, "end": 18.4},
    {"label": "FULL CHECK", "start": 19.0, "end": 23.0},
    {"label": "LOWER / HOLSTER", "start": 23.4, "end": 25.2},
]

func _ready() -> void:
    base_weapon_pos = weapon_pivot.position
    ads_weapon_pos = base_weapon_pos + Vector3(-0.09, 0.04, 0.04)
    muzzle_light.visible = false
    pause_overlay.visible = false
    status_toast.modulate.a = 0.0
    Engine.max_fps = 60

    _find_animation_player()
    _connect_hud()
    _update_ammo_hud()
    _start_ambience()
    _play_segment(0)  # Draw animation on spawn!

func _find_animation_player() -> void:
    var stack: Array[Node] = [weapon_model]
    while stack.size() > 0:
        var n: Node = stack.pop_back()
        if n is AnimationPlayer:
            anim_player = n as AnimationPlayer
            var list: PackedStringArray = anim_player.get_animation_list()
            if list.size() > 0:
                anim_name = list[0]
            return
        for c in n.get_children():
            stack.append(c)

func _play_segment(idx: int) -> void:
    if anim_player == null or anim_name == "":
        return
    var seg: Dictionary = timeline_segments[idx % timeline_segments.size()]
    anim_player.play(anim_name)
    anim_player.seek(float(seg["start"]), true)
    anim_player.speed_scale = 1.0
    seg_end_time = float(seg["end"])

func _show_toast(msg: String) -> void:
    status_toast.text = msg
    var tw: Tween = create_tween()
    status_toast.modulate.a = 1.0
    tw.tween_interval(1.1)
    tw.tween_property(status_toast, "modulate:a", 0.0, 0.45)

func _start_ambience() -> void:
    if sfx_ambience.stream:
        sfx_ambience.finished.connect(func(): sfx_ambience.play())
        sfx_ambience.play()

func _connect_hud() -> void:
    btn_fire.button_down.connect(func(): is_firing = true)
    btn_fire.button_up.connect(func(): is_firing = false)
    btn_reload.pressed.connect(_start_reload)
    btn_ads.pressed.connect(_toggle_ads)
    btn_switch.pressed.connect(_cycle_inspect_animation)
    btn_grenade.pressed.connect(_throw_grenade)
    btn_knife.pressed.connect(_knife_slash)
    btn_jump.pressed.connect(_do_jump)
    btn_crouch.pressed.connect(_toggle_crouch)
    btn_pause.pressed.connect(_toggle_pause)
    btn_resume.pressed.connect(_toggle_pause)
    btn_refill.pressed.connect(func():
        ammo_in_mag = mag_size
        ammo_reserve = 120
        _update_ammo_hud()
        _show_toast("БОЕЗАПАС ПОПОЛНЕН")
        _toggle_pause()
    )
    btn_fps.pressed.connect(func():
        Engine.max_fps = 30 if Engine.max_fps == 60 else 60
        btn_fps.text = "FPS: %d" % Engine.max_fps
    )
    sens_slider.value = look_sensitivity * 1000.0
    sens_slider.value_changed.connect(func(v: float): look_sensitivity = v / 1000.0)
    vol_slider.value = 0.88
    vol_slider.value_changed.connect(func(v: float):
        var bi: int = AudioServer.get_bus_index("Master")
        if bi >= 0:
            AudioServer.set_bus_volume_db(bi, linear_to_db(maxf(v, 0.001)))
    )

func _toggle_pause() -> void:
    is_paused_menu = not is_paused_menu
    pause_overlay.visible = is_paused_menu
    is_firing = false

func _toggle_ads() -> void:
    if is_reloading:
        return
    is_ads = not is_ads
    if is_ads:
        sfx_ads_in.play()
        btn_ads.modulate = Color(1.0, 0.86, 0.45, 1.0)
    else:
        sfx_ads_out.play()
        btn_ads.modulate = Color(1, 1, 1, 1)

func _cycle_inspect_animation() -> void:
    if is_reloading or is_paused_menu:
        return
    inspect_cycle = (inspect_cycle + 1) % timeline_segments.size()
    var seg: Dictionary = timeline_segments[inspect_cycle]
    _play_segment(inspect_cycle)
    _show_toast("ANIM: " + str(seg["label"]))
    sfx_ads_in.play()

func _do_jump() -> void:
    if is_on_floor() and not is_paused_menu:
        velocity.y = jump_velocity
        if is_crouching:
            is_crouching = false

func _toggle_crouch() -> void:
    is_crouching = not is_crouching
    btn_crouch.modulate = Color(0.55, 0.85, 1.0, 1.0) if is_crouching else Color(1, 1, 1, 1)

func _knife_slash() -> void:
    if is_busy_action or is_paused_menu:
        return
    is_busy_action = true
    is_firing = false
    sfx_knife.play()
    _show_toast("НОЖ")
    var tw: Tween = create_tween()
    tw.tween_property(weapon_pivot, "rotation:z", -0.35, 0.10)
    tw.parallel().tween_property(weapon_pivot, "position:x", base_weapon_pos.x - 0.14, 0.10)
    tw.tween_property(weapon_pivot, "rotation:z", 0.0, 0.22)
    tw.parallel().tween_property(weapon_pivot, "position:x", base_weapon_pos.x, 0.22)
    tw.tween_callback(func(): is_busy_action = false)
    _do_raycast_hit(2.8, Color(1.0, 0.35, 0.2))

func _throw_grenade() -> void:
    if is_busy_action or is_paused_menu:
        return
    is_busy_action = true
    is_firing = false
    sfx_grenade.play()
    _show_toast("ГРАНАТА")
    var tw: Tween = create_tween()
    tw.tween_property(weapon_pivot, "position:y", base_weapon_pos.y - 0.16, 0.18)
    tw.tween_property(weapon_pivot, "position:y", base_weapon_pos.y, 0.36)
    tw.tween_callback(func(): is_busy_action = false)

func _start_reload() -> void:
    if is_reloading or is_paused_menu:
        return
    if ammo_in_mag >= mag_size or ammo_reserve <= 0:
        return
    is_reloading = true
    is_firing = false
    var was_empty: bool = (ammo_in_mag == 0)
    is_ads = false
    btn_ads.modulate = Color(1, 1, 1, 1)

    # Play matching reload segment from the HK416 A7 GLB timeline
    if was_empty:
        _play_segment(4)  # Empty reload
    else:
        _play_segment(3)  # Tactical reload

    _show_toast("ПЕРЕЗАРЯДКА...")
    var tw: Tween = create_tween()
    tw.tween_callback(func(): sfx_mag_out.play())
    tw.tween_interval(0.75)
    tw.tween_callback(func(): sfx_mag_in.play())
    if was_empty:
        tw.tween_interval(0.62)
        tw.tween_callback(func(): sfx_bolt.play())
        tw.tween_interval(0.55)
    else:
        tw.tween_interval(0.60)
    tw.tween_callback(func():
        var needed: int = mag_size - ammo_in_mag
        var take: int = mini(needed, ammo_reserve)
        ammo_in_mag += take
        ammo_reserve -= take
        is_reloading = false
        _update_ammo_hud()
    )

func _fire_shot() -> void:
    if ammo_in_mag <= 0:
        sfx_dry.play()
        fire_cd = 0.28
        _start_reload()
        return

    ammo_in_mag -= 1
    fire_cd = fire_rate
    muzzle_timer = 0.045
    muzzle_light.visible = true
    _update_ammo_hud()

    # Realistic layered HK416 A7 shot sound (3 variations)
    var s: AudioStreamPlayer = sfx_shots[shot_idx % sfx_shots.size()]
    shot_idx += 1
    s.pitch_scale = randf_range(0.96, 1.05)
    s.play()

    # Recoil kick & crosshair bloom
    recoil_offset += Vector3(randf_range(-0.008, 0.008), 0.014, 0.042)
    recoil_pitch += deg_to_rad(1.35 if not is_ads else 0.72)
    cross_spread = minf(cross_spread + (10.0 if not is_ads else 5.0), 34.0)

    # Play short fire kick frame in GLB if idle
    if not is_reloading and anim_player != null and seg_end_time < 0.0:
        _play_segment(1)

    _do_raycast_hit(90.0, Color(1.0, 0.25, 0.15))

func _do_raycast_hit(dist: float, flash_col: Color) -> void:
    var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    var origin: Vector3 = camera.global_position
    var target: Vector3 = origin - camera.global_transform.basis.z * dist
    var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, target)
    var hit: Dictionary = space.intersect_ray(q)
    if hit.has("collider"):
        var body: Node = hit["collider"] as Node
        if body != null and body.has_method("on_hit"):
            body.call("on_hit", flash_col)

func _update_ammo_hud() -> void:
    ammo_mag_lbl.text = str(ammo_in_mag)
    ammo_res_lbl.text = "/ %d" % ammo_reserve
    ammo_mag_lbl.modulate = Color(1.0, 0.35, 0.30) if ammo_in_mag <= 6 else Color(1, 1, 1)

    var pips: Array[Node] = pip_row.get_children()
    var active_count: int = int(ceil(float(ammo_in_mag) / float(mag_size) * float(pips.size())))
    for i in range(pips.size()):
        var pip: ColorRect = pips[i] as ColorRect
        if pip:
            pip.color = Color(0.98, 0.74, 0.22, 0.95) if i < active_count else Color(0.55, 0.58, 0.62, 0.45)

func _input(event: InputEvent) -> void:
    if is_paused_menu:
        return
    if event is InputEventScreenTouch:
        var e: InputEventScreenTouch = event as InputEventScreenTouch
        var vp_size: Vector2 = get_viewport().get_visible_rect().size
        if e.pressed:
            if e.position.x < vp_size.x * 0.42 and joy_touch_id == -1:
                joy_touch_id = e.index
                joy_origin = joy_base.position + joy_base.size * 0.5
            elif e.position.x >= vp_size.x * 0.42 and e.position.x < vp_size.x * 0.80 and look_touch_id == -1:
                look_touch_id = e.index
        else:
            if e.index == joy_touch_id:
                joy_touch_id = -1
                joy_vec = Vector2.ZERO
                joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5
            elif e.index == look_touch_id:
                look_touch_id = -1

    elif event is InputEventScreenDrag:
        var d: InputEventScreenDrag = event as InputEventScreenDrag
        if d.index == joy_touch_id:
            var dv: Vector2 = d.position - joy_origin
            if dv.length() > JOY_MAX_R:
                dv = dv.normalized() * JOY_MAX_R
            joy_vec = dv / JOY_MAX_R
            joy_knob.position = joy_base.size * 0.5 - joy_knob.size * 0.5 + dv
        elif d.index == look_touch_id:
            _apply_look(d.relative)

    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _apply_look(event.relative)

    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_R:
            _start_reload()
        elif event.keycode == KEY_SPACE:
            _do_jump()
        elif event.keycode == KEY_C:
            _toggle_crouch()

func _apply_look(rel: Vector2) -> void:
    var sens: float = look_sensitivity * (0.62 if is_ads else 1.0)
    yaw -= rel.x * sens
    pitch = clampf(pitch - rel.y * sens, deg_to_rad(-72.0), deg_to_rad(72.0))
    rotation.y = yaw

func _physics_process(delta: float) -> void:
    if is_paused_menu:
        return

    # Stop GLB segment cleanly at its end timestamp
    if anim_player != null and seg_end_time > 0.0:
        if anim_player.current_animation_position >= seg_end_time:
            anim_player.pause()
            seg_end_time = -1.0

    # Movement input (joystick + keyboard fallback)
    var move_in: Vector2 = joy_vec
    var kb_x: float = Input.get_axis("ui_left", "ui_right")
    var kb_y: float = Input.get_axis("ui_up", "ui_down")
    if absf(kb_x) > 0.01 or absf(kb_y) > 0.01:
        move_in = Vector2(kb_x, kb_y).limit_length(1.0)

    if not is_on_floor():
        velocity.y -= gravity * delta
    elif velocity.y < 0.0:
        velocity.y = 0.0

    var fwd: Vector3 = -global_transform.basis.z
    var right: Vector3 = global_transform.basis.x
    var wish: Vector3 = (right * move_in.x - fwd * move_in.y)
    var spd: float = crouch_speed if is_crouching else (walk_speed * (0.68 if is_ads else 1.0))
    velocity.x = move_toward(velocity.x, wish.x * spd, 16.0 * delta)
    velocity.z = move_toward(velocity.z, wish.z * spd, 16.0 * delta)
    move_and_slide()

    # Smooth crouch height transition
    var target_head_y: float = 1.05 if is_crouching else 1.62
    head.position.y = lerpf(head.position.y, target_head_y, delta * 10.0)
    var cap: CapsuleShape3D = col_shape.shape as CapsuleShape3D
    if cap:
        cap.height = lerpf(cap.height, 1.15 if is_crouching else 1.78, delta * 10.0)

    # Firing loop (auto fire while holding red button or Left Mouse)
    if fire_cd > 0.0:
        fire_cd -= delta
    if (is_firing or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) and not is_reloading and not is_busy_action and fire_cd <= 0.0:
        _fire_shot()

    # Muzzle flash timer
    if muzzle_timer > 0.0:
        muzzle_timer -= delta
        if muzzle_timer <= 0.0:
            muzzle_light.visible = false

    # Smooth recoil recovery, ADS FOV zoom, and walking bob
    recoil_offset = recoil_offset.lerp(Vector3.ZERO, delta * 14.0)
    recoil_pitch = lerpf(recoil_pitch, 0.0, delta * 12.0)
    head.rotation.x = clampf(pitch + recoil_pitch, deg_to_rad(-76.0), deg_to_rad(76.0))
    camera.fov = lerpf(camera.fov, 48.0 if is_ads else 72.0, delta * 12.0)

    var horiz: float = Vector2(velocity.x, velocity.z).length()
    var bob_vec: Vector3 = Vector3.ZERO
    if horiz > 0.25 and is_on_floor():
        bob_phase += delta * (8.5 if not is_crouching else 5.5)
        bob_vec = Vector3(sin(bob_phase) * 0.009, absf(cos(bob_phase)) * 0.011, 0.0)
        step_timer -= delta
        if step_timer <= 0.0:
            step_timer = 0.56 if is_crouching else 0.40
            sfx_steps[step_idx % sfx_steps.size()].play()
            step_idx += 1
    else:
        bob_phase += delta * 1.4
        bob_vec = Vector3(0.0, sin(bob_phase) * 0.003, 0.0)

    var target_wp: Vector3 = ads_weapon_pos if is_ads else base_weapon_pos
    weapon_pivot.position = weapon_pivot.position.lerp(target_wp + bob_vec + recoil_offset, delta * 14.0)

    # Dynamic crosshair spread
    var base_spread: float = 5.0 if is_ads else (11.0 if horiz < 0.25 else 18.0)
    cross_spread = lerpf(cross_spread, base_spread, delta * 11.0)
    cross_top.position = Vector2(-1, -cross_spread - 10)
    cross_bot.position = Vector2(-1, cross_spread)
    cross_left.position = Vector2(-cross_spread - 10, -1)
    cross_right.position = Vector2(cross_spread, -1)
