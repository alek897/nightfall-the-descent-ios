extends Control

enum State { TITLE, MAIN_MENU, STORY_MENU, MODAL }
var state: State = State.TITLE
var active_modal: String = ""

@onready var bg_city: TextureRect = $BgCity
@onready var bg_gas: TextureRect = $BgGasStation
@onready var rain_rect: ColorRect = $RainOverlay
@onready var fog_rect: ColorRect = $FogOverlay
@onready var grain_rect: ColorRect = $GrainVignette
@onready var flash_rect: ColorRect = $FlashOverlay
@onready var fade_rect: ColorRect = $FadeOverlay

@onready var title_layer: Control = $SafeArea/TitleLayer
@onready var logo_re2: TextureRect = $SafeArea/TitleLayer/LogoRE2
@onready var start_btn: Button = $SafeArea/TitleLayer/StartButton
@onready var copyright_label: Label = $SafeArea/TitleLayer/CopyrightLabel

@onready var main_menu_layer: Control = $SafeArea/MainMenuLayer
@onready var main_buttons: Array[Button] = [
    $SafeArea/MainMenuLayer/MenuList/BtnStory,
    $SafeArea/MainMenuLayer/MenuList/BtnBonuses,
    $SafeArea/MainMenuLayer/MenuList/BtnStore,
    $SafeArea/MainMenuLayer/MenuList/BtnOptions,
]

@onready var story_layer: Control = $SafeArea/StoryLayer
@onready var story_header: Label = $SafeArea/StoryLayer/StoryHeader
@onready var story_line: ColorRect = $SafeArea/StoryLayer/AccentLine
@onready var story_buttons: Array[Button] = [
    $SafeArea/StoryLayer/StoryList/BtnContinue,
    $SafeArea/StoryLayer/StoryList/BtnLoadGame,
    $SafeArea/StoryLayer/StoryList/BtnNewGame,
    $SafeArea/StoryLayer/StoryList/BtnCostumes,
]

@onready var bottom_bar: Control = $SafeArea/BottomBar
@onready var desc_label: Label = $SafeArea/BottomBar/DescLabel
@onready var btn_confirm_hint: Button = $SafeArea/BottomBar/Hints/BtnConfirmHint
@onready var btn_back_hint: Button = $SafeArea/BottomBar/Hints/BtnBackHint

@onready var modal_overlay: ColorRect = $SafeArea/ModalOverlay
@onready var modal_title: Label = $SafeArea/ModalOverlay/Panel/VBox/ModalTitle
@onready var modal_body: VBoxContainer = $SafeArea/ModalOverlay/Panel/VBox/Scroll/ModalBody
@onready var modal_close: Button = $SafeArea/ModalOverlay/Panel/VBox/BtnModalClose

@onready var sfx_rain: AudioStreamPlayer = $Audio/RainPlayer
@onready var sfx_drone: AudioStreamPlayer = $Audio/DronePlayer
@onready var sfx_impact: AudioStreamPlayer = $Audio/ImpactPlayer
@onready var sfx_hover: AudioStreamPlayer = $Audio/HoverPlayer
@onready var sfx_confirm: AudioStreamPlayer = $Audio/ConfirmPlayer
@onready var sfx_back: AudioStreamPlayer = $Audio/BackPlayer

var bg_time: float = 0.0
var selected_main: int = 0
var selected_story: int = 0

var LOC := {
    "en": {
        "start_game": "START GAME",
        "story": "Story",
        "bonuses": "Bonuses",
        "store": "Store",
        "options": "Options",
        "story_header": "•  STORY",
        "continue": "Continue",
        "load_game": "Load Game",
        "new_game": "New Game",
        "costumes": "Costumes",
        "confirm": "Confirm",
        "return": "Return",
        "close": "Close",
        "desc_story": "Play through the story and experience the nightmare.",
        "desc_bonuses": "View concept art, records, and unlockable bonus modes.",
        "desc_store": "Browse iOS add-on packs and extra content.",
        "desc_options": "Adjust audio, iPhone performance preset, and language.",
        "desc_continue": "Continue playing from your last save.",
        "desc_no_save": "No save data found. Start a New Game first.",
        "desc_load": "Choose a saved game slot to resume.",
        "desc_new": "Start a new campaign as Leon or Claire.",
        "desc_costumes": "Change character costumes.",
    },
    "ru": {
        "start_game": "НАЧАТЬ ИГРУ",
        "story": "Сюжет",
        "bonuses": "Бонусы",
        "store": "Магазин",
        "options": "Настройки",
        "story_header": "•  СЮЖЕТ",
        "continue": "Продолжить",
        "load_game": "Загрузить",
        "new_game": "Новая игра",
        "costumes": "Костюмы",
        "confirm": "Выбрать",
        "return": "Назад",
        "close": "Закрыть",
        "desc_story": "Пройдите сюжетную кампанию и переживите кошмар.",
        "desc_bonuses": "Концепт-арты, рекорды и дополнительные режимы.",
        "desc_store": "Дополнения и бонусный контент для iOS.",
        "desc_options": "Звук, пресет производительности для iPhone и язык.",
        "desc_continue": "Продолжить с последнего сохранения.",
        "desc_no_save": "Сохранения не найдены. Начните новую игру.",
        "desc_load": "Выберите ячейку сохранения для загрузки.",
        "desc_new": "Начать кампанию за Леона или Клэр.",
        "desc_costumes": "Сменить костюмы персонажей.",
    }
}

func t(key: String) -> String:
    var lang := SettingsManager.language
    if not LOC.has(lang):
        lang = "en"
    return LOC[lang].get(key, key)

func _ready() -> void:
    bg_city.modulate = Color(1, 1, 1, 1)
    bg_gas.modulate = Color(1, 1, 1, 0)
    title_layer.visible = true
    main_menu_layer.visible = false
    story_layer.visible = false
    bottom_bar.visible = false
    modal_overlay.visible = false
    fade_rect.color = Color(0, 0, 0, 1)
    flash_rect.color = Color(1, 1, 1, 0)

    _setup_button_signals()
    SettingsManager.settings_changed.connect(_apply_visual_settings)
    _apply_visual_settings()
    _apply_localization()
    _start_audio()

    # Smooth opening fade-in
    var tw := create_tween()
    tw.tween_property(fade_rect, "color:a", 0.0, 1.1).set_trans(Tween.TRANS_SINE)

    # Subtle START GAME breathing animation
    var pulse := create_tween().set_loops()
    pulse.tween_property(start_btn, "modulate:a", 0.55, 1.15).set_trans(Tween.TRANS_SINE)
    pulse.tween_property(start_btn, "modulate:a", 1.0, 1.15).set_trans(Tween.TRANS_SINE)

func _start_audio() -> void:
    if sfx_rain.stream:
        sfx_rain.finished.connect(func(): sfx_rain.play())
        sfx_rain.volume_db = linear_to_db(max(SettingsManager.music_volume * 0.8, 0.001))
        sfx_rain.play()
    if sfx_drone.stream:
        sfx_drone.finished.connect(func(): sfx_drone.play())
        sfx_drone.volume_db = linear_to_db(max(SettingsManager.music_volume * 0.65, 0.001))
        sfx_drone.play()

func _apply_visual_settings() -> void:
    rain_rect.visible = SettingsManager.rain_enabled
    grain_rect.visible = SettingsManager.grain_enabled
    var rain_mat := rain_rect.material as ShaderMaterial
    if rain_mat:
        var density := 0.42 if SettingsManager.graphics_preset == 0 else (0.65 if SettingsManager.graphics_preset == 1 else 0.90)
        rain_mat.set_shader_parameter("density", density)
    if sfx_rain:
        sfx_rain.volume_db = linear_to_db(max(SettingsManager.music_volume * 0.8, 0.001))
    if sfx_drone:
        sfx_drone.volume_db = linear_to_db(max(SettingsManager.music_volume * 0.65, 0.001))
    _apply_localization()

func _apply_localization() -> void:
    start_btn.text = t("start_game")
    main_buttons[0].text = t("story")
    main_buttons[1].text = t("bonuses")
    main_buttons[2].text = t("store")
    main_buttons[3].text = t("options")
    story_header.text = t("story_header")
    story_buttons[0].text = t("continue")
    story_buttons[1].text = t("load_game")
    story_buttons[2].text = t("new_game")
    story_buttons[3].text = t("costumes")
    btn_confirm_hint.text = "✕  " + t("confirm")
    btn_back_hint.text = "○  " + t("return")
    modal_close.text = t("close")
    story_buttons[0].disabled = not SaveManager.has_any_save()
    _refresh_description()

func _process(delta: float) -> void:
    bg_time += delta
    # Subtle cinematic Ken Burns camera drift
    var drift_x := sin(bg_time * 0.14) * 14.0
    var drift_y := cos(bg_time * 0.10) * 8.0
    bg_city.position = Vector2(-24 + drift_x, -16 + drift_y)
    bg_gas.position = Vector2(-24 - drift_x * 0.7, -16 + drift_y * 0.7)

func _setup_button_signals() -> void:
    start_btn.pressed.connect(_on_start_pressed)
    modal_close.pressed.connect(_close_modal)
    btn_back_hint.pressed.connect(_on_back_pressed)
    btn_confirm_hint.pressed.connect(_on_confirm_pressed)

    for i in range(main_buttons.size()):
        var btn := main_buttons[i]
        btn.mouse_entered.connect(func(): _highlight_main(i))
        btn.focus_entered.connect(func(): _highlight_main(i))
        btn.pressed.connect(func(): _activate_main(i))

    for i in range(story_buttons.size()):
        var btn := story_buttons[i]
        btn.mouse_entered.connect(func(): _highlight_story(i))
        btn.focus_entered.connect(func(): _highlight_story(i))
        btn.pressed.connect(func(): _activate_story(i))

func _play_sfx(player: AudioStreamPlayer, mult: float = 1.0) -> void:
    if player and player.stream:
        player.volume_db = linear_to_db(max(SettingsManager.sfx_volume * mult, 0.001))
        player.play()

func _on_start_pressed() -> void:
    if state != State.TITLE:
        return
    state = State.MAIN_MENU
    _play_sfx(sfx_impact, 1.0)

    # Subtle flash & dissolve matching RE2 Remake video
    var tw := create_tween()
    tw.tween_property(flash_rect, "color:a", 0.28, 0.08)
    tw.tween_property(flash_rect, "color:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE)
    tw.parallel().tween_property(title_layer, "modulate:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE)
    tw.parallel().tween_property(logo_re2, "scale", Vector2(1.04, 1.04), 0.75)
    tw.tween_callback(func():
        title_layer.visible = false
        main_menu_layer.visible = true
        main_menu_layer.modulate.a = 0.0
        bottom_bar.visible = true
        bottom_bar.modulate.a = 0.0
        btn_back_hint.visible = false
        _highlight_main(0, false)
        var tw2 := create_tween()
        tw2.tween_property(main_menu_layer, "modulate:a", 1.0, 0.55)
        tw2.parallel().tween_property(bottom_bar, "modulate:a", 1.0, 0.55)
    )

func _highlight_main(idx: int, play_sound: bool = true) -> void:
    if selected_main != idx and play_sound and state == State.MAIN_MENU:
        _play_sfx(sfx_hover, 0.5)
    selected_main = idx
    for i in range(main_buttons.size()):
        var is_sel := (i == idx)
        main_buttons[i].modulate = Color(1, 1, 1, 1.0) if is_sel else Color(0.68, 0.72, 0.75, 0.78)
    _refresh_description()

func _highlight_story(idx: int, play_sound: bool = true) -> void:
    if selected_story != idx and play_sound and state == State.STORY_MENU:
        _play_sfx(sfx_hover, 0.5)
    selected_story = idx
    for i in range(story_buttons.size()):
        var is_sel := (i == idx)
        if story_buttons[i].disabled:
            story_buttons[i].modulate = Color(0.42, 0.44, 0.46, 0.5)
        else:
            story_buttons[i].modulate = Color(1, 1, 1, 1.0) if is_sel else Color(0.68, 0.72, 0.75, 0.78)
    _refresh_description()

func _refresh_description() -> void:
    if state == State.MAIN_MENU:
        var keys := ["desc_story", "desc_bonuses", "desc_store", "desc_options"]
        desc_label.text = t(keys[selected_main])
    elif state == State.STORY_MENU:
        if selected_story == 0 and not SaveManager.has_any_save():
            desc_label.text = t("desc_no_save")
        else:
            var keys := ["desc_continue", "desc_load", "desc_new", "desc_costumes"]
            desc_label.text = t(keys[selected_story])

func _activate_main(idx: int) -> void:
    selected_main = idx
    _play_sfx(sfx_confirm, 0.85)
    match idx:
        0: _enter_story_menu()
        1: _open_bonuses_modal()
        2: _open_store_modal()
        3: _open_options_modal()

func _enter_story_menu() -> void:
    state = State.STORY_MENU
    story_buttons[0].disabled = not SaveManager.has_any_save()
    selected_story = 0 if SaveManager.has_any_save() else 2

    story_layer.visible = true
    story_layer.modulate.a = 0.0
    story_line.scale.x = 0.0
    btn_back_hint.visible = true

    var tw := create_tween()
    tw.tween_property(main_menu_layer, "modulate:a", 0.0, 0.30)
    tw.parallel().tween_property(bg_city, "modulate:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE)
    tw.parallel().tween_property(bg_gas, "modulate:a", 1.0, 0.75).set_trans(Tween.TRANS_SINE)
    tw.tween_callback(func():
        main_menu_layer.visible = false
        _highlight_story(selected_story, false)
    )
    tw.tween_property(story_layer, "modulate:a", 1.0, 0.38)
    tw.parallel().tween_property(story_line, "scale:x", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _on_back_pressed() -> void:
    if state == State.MODAL:
        _close_modal()
        return
    if state == State.STORY_MENU:
        _play_sfx(sfx_back, 0.8)
        state = State.MAIN_MENU
        btn_back_hint.visible = false
        main_menu_layer.visible = true
        main_menu_layer.modulate.a = 0.0
        var tw := create_tween()
        tw.tween_property(story_layer, "modulate:a", 0.0, 0.28)
        tw.parallel().tween_property(bg_gas, "modulate:a", 0.0, 0.65)
        tw.parallel().tween_property(bg_city, "modulate:a", 1.0, 0.65)
        tw.tween_callback(func():
            story_layer.visible = false
            _highlight_main(0, false)
        )
        tw.tween_property(main_menu_layer, "modulate:a", 1.0, 0.35)

func _on_confirm_pressed() -> void:
    if state == State.MAIN_MENU:
        _activate_main(selected_main)
    elif state == State.STORY_MENU:
        _activate_story(selected_story)

func _activate_story(idx: int) -> void:
    selected_story = idx
    match idx:
        0:
            if SaveManager.has_any_save():
                var s := SaveManager.get_latest_save()
                _play_sfx(sfx_confirm, 0.9)
                _launch_loading("%s — %s" % [s["character"], s["location"]])
        1:
            _play_sfx(sfx_confirm, 0.85)
            _open_load_modal()
        2:
            _play_sfx(sfx_confirm, 0.85)
            _open_new_game_modal()
        3:
            _play_sfx(sfx_confirm, 0.85)
            _open_costumes_modal()

func _launch_loading(label: String) -> void:
    SaveManager.pending_load_label = label
    var tw := create_tween()
    tw.tween_property(fade_rect, "color:a", 1.0, 0.55)
    tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/loading_screen.tscn"))

# ---------------------------------------------------------
# Interactive Modals (Load / New Game / Costumes / Bonuses / Store / Options)
# ---------------------------------------------------------
func _clear_modal(title: String) -> void:
    for c in modal_body.get_children():
        c.queue_free()
    modal_title.text = title
    modal_overlay.visible = true
    state = State.MODAL

func _close_modal() -> void:
    _play_sfx(sfx_back, 0.75)
    modal_overlay.visible = false
    state = State.STORY_MENU if story_layer.visible else State.MAIN_MENU
    _refresh_description()

func _add_modal_label(text: String, color: Color = Color(0.86, 0.88, 0.90), size: int = 24) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    modal_body.add_child(l)
    return l

func _add_modal_button(text: String, cb: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(0, 58)
    b.add_theme_font_size_override("font_size", 24)
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    b.pressed.connect(cb)
    modal_body.add_child(b)
    return b

func _open_load_modal() -> void:
    _clear_modal(t("load_game").to_upper())
    for i in range(SaveManager.slots.size()):
        var s := SaveManager.slots[i]
        if s.get("exists", false):
            var info := "SLOT %d  |  %s  —  %s  (%s, %s)" % [i + 1, s["character"], s["location"], s["difficulty"], s["time"]]
            _add_modal_button(info, func():
                _play_sfx(sfx_confirm, 0.9)
                _launch_loading("%s — %s" % [s["character"], s["location"]])
            )
        else:
            var btn := _add_modal_button("SLOT %d  |  — EMPTY —" % (i + 1), func(): pass)
            btn.disabled = true

func _open_new_game_modal() -> void:
    _clear_modal(t("new_game").to_upper())
    _add_modal_label("SELECT CAMPAIGN & DIFFICULTY", Color(0.91, 0.10, 0.29), 22)
    for camp in ["Leon S. Kennedy [1st Run]", "Claire Redfield [1st Run]"]:
        _add_modal_button(camp + "  —  Assisted", func():
            SaveManager.create_new_save(camp, "Assisted")
            _launch_loading(camp + " (Assisted)")
        )
        _add_modal_button(camp + "  —  Standard", func():
            SaveManager.create_new_save(camp, "Standard")
            _launch_loading(camp + " (Standard)")
        )
        _add_modal_button(camp + "  —  Hardcore", func():
            SaveManager.create_new_save(camp, "Hardcore")
            _launch_loading(camp + " (Hardcore)")
        )

func _open_costumes_modal() -> void:
    _clear_modal(t("costumes").to_upper())
    _add_modal_label("LEON S. KENNEDY  (Current: %s)" % SaveManager.selected_costume_leon, Color(0.91, 0.10, 0.29), 22)
    for c in ["R.P.D.", "Casual", "Noir", "Arklay Sheriff"]:
        _add_modal_button("Leon — " + c, func():
            SaveManager.selected_costume_leon = c
            SaveManager.persist()
            _play_sfx(sfx_confirm, 0.8)
            _open_costumes_modal()
        )
    _add_modal_label("CLAIRE REDFIELD  (Current: %s)" % SaveManager.selected_costume_claire, Color(0.91, 0.10, 0.29), 22)
    for c in ["Jacket", "Tank Top", "Military", "Elza Walker"]:
        _add_modal_button("Claire — " + c, func():
            SaveManager.selected_costume_claire = c
            SaveManager.persist()
            _play_sfx(sfx_confirm, 0.8)
            _open_costumes_modal()
        )

func _open_bonuses_modal() -> void:
    _clear_modal(t("bonuses").to_upper())
    _add_modal_label("•  The 4th Survivor — Locked (Complete 2nd Run)", Color(0.82, 0.85, 0.88))
    _add_modal_label("•  The Tofu Survivor — Locked (Complete 4th Survivor)", Color(0.82, 0.85, 0.88))
    _add_modal_label("•  Records: 0 / 74 Challenges Completed", Color(0.75, 0.78, 0.82))
    _add_modal_label("•  Concept Art Gallery: Ready to plug in images", Color(0.75, 0.78, 0.82))
    _add_modal_label("•  3D Character Models: Ready to plug in .glb/.tscn scenes", Color(0.75, 0.78, 0.82))

func _open_store_modal() -> void:
    _clear_modal(t("store").to_upper())
    _add_modal_label("iOS ADD-ON PACKS (DEMO CATALOG)", Color(0.91, 0.10, 0.29), 22)
    _add_modal_label("•  Original Ver. Soundtrack Swap — Included")
    _add_modal_label("•  Classic Costumes Pack (Leon & Claire) — Included")
    _add_modal_label("•  All In-Game Rewards Unlock — Available in full build")

func _open_options_modal() -> void:
    _clear_modal(t("options").to_upper())
    _add_modal_label("AUDIO", Color(0.91, 0.10, 0.29), 22)
    _add_slider("Master Volume", SettingsManager.master_volume, func(v): SettingsManager.master_volume = v; SettingsManager.save_settings())
    _add_slider("Music & Rain", SettingsManager.music_volume, func(v): SettingsManager.music_volume = v; SettingsManager.save_settings())
    _add_slider("UI & SFX", SettingsManager.sfx_volume, func(v): SettingsManager.sfx_volume = v; SettingsManager.save_settings())

    _add_modal_label("IPHONE PERFORMANCE (< 15 PRO OPTIMIZED)", Color(0.91, 0.10, 0.29), 22)
    var preset_names := ["Performance (iPhone 11/12)", "Balanced (iPhone 13/14)", "High Quality"]
    _add_modal_button("Preset: " + preset_names[SettingsManager.graphics_preset], func():
        SettingsManager.graphics_preset = (SettingsManager.graphics_preset + 1) % 3
        SettingsManager.save_settings()
        _open_options_modal()
    )
    _add_modal_button("Frame Rate Cap: %d FPS" % SettingsManager.target_fps, func():
        SettingsManager.target_fps = 30 if SettingsManager.target_fps == 60 else 60
        SettingsManager.save_settings()
        _open_options_modal()
    )
    _add_modal_button("Rain Shader FX: %s" % ("ON" if SettingsManager.rain_enabled else "OFF"), func():
        SettingsManager.rain_enabled = not SettingsManager.rain_enabled
        SettingsManager.save_settings()
        _open_options_modal()
    )
    _add_modal_button("Film Grain & Vignette: %s" % ("ON" if SettingsManager.grain_enabled else "OFF"), func():
        SettingsManager.grain_enabled = not SettingsManager.grain_enabled
        SettingsManager.save_settings()
        _open_options_modal()
    )
    _add_modal_button("Language: %s" % ("Русский" if SettingsManager.language == "ru" else "English"), func():
        SettingsManager.language = "en" if SettingsManager.language == "ru" else "ru"
        SettingsManager.save_settings()
        _open_options_modal()
    )

func _add_slider(label_text: String, val: float, on_change: Callable) -> void:
    var row := HBoxContainer.new()
    var l := Label.new()
    l.text = label_text
    l.custom_minimum_size = Vector2(280, 36)
    l.add_theme_font_size_override("font_size", 22)
    row.add_child(l)
    var s := HSlider.new()
    s.min_value = 0.0
    s.max_value = 1.0
    s.step = 0.05
    s.value = val
    s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    s.value_changed.connect(on_change)
    row.add_child(s)
    modal_body.add_child(row)
