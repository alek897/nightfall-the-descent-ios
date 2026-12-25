extends Control

@onready var fade_rect: ColorRect = $FadeOverlay
@onready var start_btn: Button = $BottomLeft/StartBtn
@onready var start_shimmer: ColorRect = $BottomLeft/StartBtn/Shimmer
@onready var match_panel: Panel = $BottomLeft/MatchTimerPanel
@onready var timer_label: Label = $BottomLeft/MatchTimerPanel/TimerLabel
@onready var cancel_btn: Button = $BottomLeft/MatchTimerPanel/CancelBtn
@onready var blast_door: Control = $BlastDoorOverlay
@onready var flash_label: Label = $TopLeft/FlashBar/TickerClip/TickerText
@onready var chat_label: Label = $BottomRight/WorldChat/ChatText
@onready var chicken_banner: Control = $RightPromos/CrazyChickenBtn
@onready var status_line: Label = $BottomLeft/StatusLine
@onready var toast_panel: PanelContainer = $ToastPanel
@onready var toast_label: Label = $ToastPanel/ToastLabel
@onready var g_label: Label = $TopRight/TopBar/GChip/Value
@onready var uc_label: Label = $TopRight/TopBar/UCChip/Value

var _bgm_player: AudioStreamPlayer = null
var _sfx_player: AudioStreamPlayer = null
var _door_player: AudioStreamPlayer = null

var _time: float = 0.0
var _chat_idx: int = 0
var _chat_timer: float = 0.0
var _toast_tween: Tween = null
var _base_chicken_y: float = 0.0

var _is_matching: bool = false
var _is_entering_match: bool = false
var _match_elapsed: float = 0.0
var _last_match_sec: int = -1
const MATCH_READY_TIME: float = 3.8

const CHAT_MESSAGES: Array[String] = [
	"Объединиться в команду [ Vvvvvvvvvvvv ]: [Вербовка]Ultimate Royale",
	"Объединиться в команду [ Shadow_KZ ]: [Вербовка]Классический Эрангель",
	"Объединиться в команду [ DarkPhoenix ]: [Вербовка]Ливик 3-е лицо",
	"Объединиться в команду [ Kristaliya ]: [Вербовка]Рейтинговый отряд"
]

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	toast_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	toast_panel.visible = false
	match_panel.visible = false
	blast_door.visible = false
	blast_door.set("close_progress", 0.0)
	_base_chicken_y = chicken_banner.position.y

	g_label.text = str(GameState.g_currency)
	uc_label.text = str(GameState.uc_currency)
	_update_status_line()

	_setup_audio()

	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE)

	_connect_buttons()

func _setup_audio() -> void:
	# Background lobby music (normalized for iPhone speakers)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.volume_db = 0.5
	var bgm_stream := load("res://assets/audio/lobby_bgm.mp3")
	if bgm_stream is AudioStreamMP3:
		(bgm_stream as AudioStreamMP3).loop = true
	if bgm_stream != null:
		_bgm_player.stream = bgm_stream
	add_child(_bgm_player)
	if GameState.audio_enabled and _bgm_player.stream != null:
		_bgm_player.play()

	# Crisp button click SFX extracted from video
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = 3.0
	var sfx_stream := load("res://assets/audio/btn_click.wav")
	if sfx_stream != null:
		_sfx_player.stream = sfx_stream
	add_child(_sfx_player)

	# Heavy metallic blast-door shutter slam SFX extracted from reference video
	_door_player = AudioStreamPlayer.new()
	_door_player.volume_db = 2.5
	var door_stream := load("res://assets/audio/door_slam.wav")
	if door_stream != null:
		_door_player.stream = door_stream
	add_child(_door_player)

func _play_click() -> void:
	if GameState.audio_enabled and _sfx_player != null and _sfx_player.stream != null:
		_sfx_player.stop()
		_sfx_player.play()

func _bind_btn(btn: Button, msg: String) -> void:
	btn.pressed.connect(func():
		if _is_entering_match:
			return
		_play_click()
		_show_toast(msg)
	)

func _connect_buttons() -> void:
	start_btn.pressed.connect(_on_start_pressed)
	cancel_btn.pressed.connect(_on_cancel_matching)

	_bind_btn($TopLeft/DownloadBtn, "Все ресурсы загружены")
	_bind_btn($TopLeft/FlashBar, "Особенности FLASH активны")
	_bind_btn($TopLeft/SquadPanel/EnergyBtn, "Популярность и энергия")
	_bind_btn($TopLeft/SquadPanel/FlagBtn, "Приглашения в команду")
	_bind_btn($TopRight/TopBar/PrimeBtn, "PRIME подписка")
	_bind_btn($TopRight/TopBar/UCChip/PlusBtn, "Магазин UC")
	_bind_btn($RightPromos/ReturnedBtn, "Награды: Вернувшийся")
	_bind_btn($RightPromos/CrazyChickenBtn, "Событие: CRAZY CHICKEN DAY")
	_bind_btn($RightPromos/ChickoBtn, "Chicko's Loot")
	_bind_btn($RightPromos/GiltBtn, "GILT: Миравикс")
	_bind_btn($RightPromos/RPSaleRow/SaleBtn, "Скидки SALE")
	_bind_btn($RightPromos/RPSaleRow/RPBtn, "Royale Pass — сезон уже здесь")
	_bind_btn($RightPromos/EventsBtn, "События")
	_bind_btn($BottomLeft/LangBtn, "Подбор команды: Согласно языку")
	_bind_btn($BottomLeft/ModeCard, "Режим: Рейтинговый Классический | Эрангель")
	_bind_btn($BottomRight/NavBar/ClanBtn, "КЛАН")
	_bind_btn($BottomRight/NavBar/SeasonBtn, "S33 / СЕЗОН")
	_bind_btn($BottomRight/NavBar/MapsBtn, "КАРТЫ")
	_bind_btn($BottomRight/NavBar/InventoryBtn, "ИНВЕНТАРЬ")
	_bind_btn($BottomRight/NavBar/MailBtn, "Почта: нет новых сообщений")
	_bind_btn($BottomRight/QuickIcons/EmoteBtn, "Эмоции персонажа")
	_bind_btn($BottomRight/QuickIcons/EmojiBtn, "Стикеры и фразы")
	_bind_btn($BottomRight/QuickIcons/ExpandBtn, "Полноэкранный просмотр 3D")

func _on_start_pressed() -> void:
	if _is_matching or _is_entering_match:
		return
	_play_click()
	_is_matching = true
	_match_elapsed = 0.0
	_last_match_sec = 0
	timer_label.text = "00 : 00"
	start_btn.visible = false
	match_panel.visible = true
	match_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(match_panel, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_SINE)

func _on_cancel_matching() -> void:
	if not _is_matching or _is_entering_match:
		return
	_play_click()
	_is_matching = false
	_match_elapsed = 0.0
	match_panel.visible = false
	start_btn.visible = true
	_show_toast("Поиск матча отменен")

func _trigger_match_found_shutter() -> void:
	_is_matching = false
	_is_entering_match = true
	blast_door.visible = true
	blast_door.set("close_progress", 0.0)
	blast_door.mouse_filter = Control.MOUSE_FILTER_STOP

	# Fade out lobby BGM while heavy metallic doors slam shut
	if _bgm_player != null and _bgm_player.playing:
		var bt := create_tween()
		bt.tween_property(_bgm_player, "volume_db", -40.0, 0.45)

	if GameState.audio_enabled and _door_player != null and _door_player.stream != null:
		_door_player.stop()
		_door_player.play()

	var tw := create_tween()
	tw.tween_property(blast_door, "close_progress", 1.0, 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_interval(0.55)
	tw.tween_property(fade_rect, "color:a", 1.0, 0.28).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_go_match_loading)

func _go_match_loading() -> void:
	get_tree().change_scene_to_file("res://scenes/match_loading.tscn")

func _process(delta: float) -> void:
	_time += delta

	if _is_matching and not _is_entering_match:
		_match_elapsed += delta
		var sec := int(floor(_match_elapsed))
		if sec != _last_match_sec:
			_last_match_sec = sec
			timer_label.text = "%02d : %02d" % [sec / 60, sec % 60]
		if _match_elapsed >= MATCH_READY_TIME:
			_trigger_match_found_shutter()

	var sw: float = start_btn.size.x
	if sw > 1.0 and start_btn.visible:
		var t := fmod(_time * 0.55, 1.8)
		start_shimmer.position.x = (t - 0.3) * sw

	chicken_banner.position.y = _base_chicken_y + sin(_time * 2.2) * 3.5

	flash_label.position.x -= delta * 34.0
	if flash_label.position.x < -310.0:
		flash_label.position.x = 240.0

	_chat_timer += delta
	if _chat_timer >= 4.2:
		_chat_timer = 0.0
		_chat_idx = (_chat_idx + 1) % CHAT_MESSAGES.size()
		chat_label.text = CHAT_MESSAGES[_chat_idx]

	if int(_time) % 15 == 0:
		_update_status_line()

func _update_status_line() -> void:
	status_line.text = "%s | %s | %s %s" % [
		GameState.region_text,
		GameState.graphics_text,
		GameState.version_text,
		GameState.get_utc_timestamp()
	]

func _show_toast(msg: String) -> void:
	toast_label.text = msg
	toast_panel.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.28)
	_toast_tween.tween_callback(func(): toast_panel.visible = false)
