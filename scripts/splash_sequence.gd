extends Control

@onready var logo_rect: TextureRect = $LogoRect
@onready var fade_rect: ColorRect = $FadeRect
@onready var skip_hint: Label = $SkipHint

var slides: Array[Dictionary] = [
    {"tex": preload("res://assets/ui/logo_capcom.png"), "hold": 1.9},
    {"tex": preload("res://assets/ui/logo_re_engine.png"), "hold": 1.8},
    {"tex": preload("res://assets/ui/logo_godot.png"), "hold": 1.7},
    {"tex": preload("res://assets/ui/warning_screen.png"), "hold": 3.0},
]

var idx: int = 0
var tween: Tween
var advancing: bool = false

func _ready() -> void:
    fade_rect.color = Color(0, 0, 0, 1)
    skip_hint.modulate.a = 0.0
    _show_slide(0)

func _show_slide(i: int) -> void:
    if i >= slides.size():
        _go_to_main_menu()
        return
    idx = i
    advancing = false
    logo_rect.texture = slides[i]["tex"]
    var hold: float = slides[i]["hold"]

    if tween and tween.is_valid():
        tween.kill()
    tween = create_tween()
    tween.tween_property(fade_rect, "color:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE)
    if i == slides.size() - 1:
        tween.parallel().tween_property(skip_hint, "modulate:a", 0.0, 0.2)
    else:
        tween.parallel().tween_property(skip_hint, "modulate:a", 0.45, 0.5)
    tween.tween_interval(hold)
    tween.tween_property(fade_rect, "color:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
    tween.tween_callback(func(): _show_slide(idx + 1))

func _input(event: InputEvent) -> void:
    if advancing:
        return
    var tapped: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
    var pressed_key: bool = event is InputEventKey and event.pressed and not event.echo
    if tapped or pressed_key:
        advancing = true
        if tween and tween.is_valid():
            tween.kill()
        tween = create_tween()
        tween.tween_property(fade_rect, "color:a", 1.0, 0.25)
        tween.tween_callback(func(): _show_slide(idx + 1))

func _go_to_main_menu() -> void:
    SaveManager.pending_load_target = "res://scenes/rpd_station.tscn"
    SaveManager.pending_load_label = "R.P.D. Police Station"
    get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
