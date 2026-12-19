extends Control

@onready var progress_bar: ProgressBar = $VBox/ProgressBar
@onready var status_label: Label = $VBox/StatusLabel
@onready var tip_label: Label = $TipLabel
@onready var spinner: Label = $Spinner
@onready var return_btn: Button = $ReturnBtn

var progress: float = 0.0
var done: bool = false

var tips_en := [
    "Tip: Headshots slow enemies down, but leg shots can stagger them reliably.",
    "Tip: Keep a Green Herb combined with a Red Herb for a full health restore.",
    "Tip: Saving at typewriters in Hardcore mode requires an Ink Ribbon.",
    "Tip: Optimized for iPhone (A12–A16): switch to 30 FPS mode in Options to reduce heat.",
]

var tips_ru := [
    "Совет: выстрелы в ноги надёжно останавливают врагов и экономят патроны.",
    "Совет: комбинируйте зелёную и красную траву для полного восстановления здоровья.",
    "Совет: в режиме Hardcore для сохранения у печатной машинки нужна чернильная лента.",
    "Совет: на iPhone ниже 15 Pro включите режим 30 FPS в настройках для экономии заряда.",
]

func _ready() -> void:
    status_label.text = "LOADING  —  " + SaveManager.pending_load_label.to_upper()
    var tips := tips_ru if SettingsManager.language == "ru" else tips_en
    tip_label.text = tips[randi() % tips.size()]
    return_btn.visible = false
    return_btn.text = "RETURN TO MAIN MENU" if SettingsManager.language == "en" else "ВЕРНУТЬСЯ В МЕНЮ"
    return_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

func _process(delta: float) -> void:
    spinner.rotation += delta * 2.8
    if done:
        return
    progress = min(progress + delta * 0.42, 1.0)
    progress_bar.value = progress * 100.0
    if progress >= 1.0:
        done = true
        status_label.text = ("READY  —  " if SettingsManager.language == "en" else "ГОТОВО  —  ") + SaveManager.pending_load_label.to_upper()
        return_btn.visible = true
