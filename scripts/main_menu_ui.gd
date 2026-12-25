extends Control

@onready var fade_rect: ColorRect = $FadeOverlay
@onready var start_btn: Button = $BottomLeft/StartBtn
@onready var start_shimmer: ColorRect = $BottomLeft/StartBtn/Shimmer
@onready var flash_label: Label = $TopLeft/FlashBar/TickerClip/TickerText
@onready var chat_label: Label = $BottomRight/WorldChat/ChatText
@onready var chicken_banner: Control = $RightPromos/CrazyChickenBtn
@onready var status_line: Label = $BottomLeft/StatusLine
@onready var toast_panel: PanelContainer = $ToastPanel
@onready var toast_label: Label = $ToastPanel/ToastLabel
@onready var g_label: Label = $TopRight/TopBar/GChip/Value
@onready var uc_label: Label = $TopRight/TopBar/UCChip/Value

var _time: float = 0.0
var _chat_idx: int = 0
var _chat_timer: float = 0.0
var _toast_tween: Tween = null
var _base_chicken_y: float = 0.0
var _flash_start_x: float = 0.0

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
	_base_chicken_y = chicken_banner.position.y
	_flash_start_x = flash_label.position.x

	g_label.text = str(GameState.g_currency)
	uc_label.text = str(GameState.uc_currency)
	_update_status_line()

	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE)

	_connect_buttons()

func _connect_buttons() -> void:
	start_btn.pressed.connect(func(): _show_toast("Поиск матча: %s | %s..." % [GameState.selected_mode, GameState.selected_map]))
	$TopLeft/DownloadBtn.pressed.connect(func(): _show_toast("Все ресурсы загружены"))
	$TopLeft/FlashBar.pressed.connect(func(): _show_toast("Особенности FLASH активны"))
	$TopLeft/SquadPanel/EnergyBtn.pressed.connect(func(): _show_toast("Популярность и энергия"))
	$TopLeft/SquadPanel/FlagBtn.pressed.connect(func(): _show_toast("Приглашения в команду"))
	$TopRight/TopBar/PrimeBtn.pressed.connect(func(): _show_toast("PRIME подписка"))
	$TopRight/TopBar/UCChip/PlusBtn.pressed.connect(func(): _show_toast("Магазин UC"))
	$RightPromos/ReturnedBtn.pressed.connect(func(): _show_toast("Награды: Вернувшийся"))
	$RightPromos/CrazyChickenBtn.pressed.connect(func(): _show_toast("Событие: CRAZY CHICKEN DAY"))
	$RightPromos/ChickoBtn.pressed.connect(func(): _show_toast("Chicko's Loot"))
	$RightPromos/GiltBtn.pressed.connect(func(): _show_toast("GILT: Миравикс"))
	$RightPromos/RPSaleRow/SaleBtn.pressed.connect(func(): _show_toast("Скидки SALE"))
	$RightPromos/RPSaleRow/RPBtn.pressed.connect(func(): _show_toast("Royale Pass — сезон уже здесь"))
	$RightPromos/EventsBtn.pressed.connect(func(): _show_toast("События"))
	$BottomLeft/LangBtn.pressed.connect(func(): _show_toast("Подбор команды: Согласно языку"))
	$BottomLeft/ModeCard.pressed.connect(func(): _show_toast("Режим: Рейтинговый Классический | Эрангель"))
	$BottomRight/NavBar/ClanBtn.pressed.connect(func(): _show_toast("КЛАН"))
	$BottomRight/NavBar/SeasonBtn.pressed.connect(func(): _show_toast("S33 / СЕЗОН"))
	$BottomRight/NavBar/MapsBtn.pressed.connect(func(): _show_toast("КАРТЫ"))
	$BottomRight/NavBar/InventoryBtn.pressed.connect(func(): _show_toast("ИНВЕНТАРЬ"))
	$BottomRight/NavBar/MailBtn.pressed.connect(func(): _show_toast("Почта: нет новых сообщений"))
	$BottomRight/QuickIcons/EmoteBtn.pressed.connect(func(): _show_toast("Эмоции персонажа"))
	$BottomRight/QuickIcons/EmojiBtn.pressed.connect(func(): _show_toast("Стикеры и фразы"))
	$BottomRight/QuickIcons/ExpandBtn.pressed.connect(func(): _show_toast("Полноэкранный просмотр 3D"))

func _process(delta: float) -> void:
	_time += delta

	# Yellow START button shimmer sweep like the video
	var sw: float = start_btn.size.x
	if sw > 1.0:
		var t := fmod(_time * 0.55, 1.8)
		start_shimmer.position.x = (t - 0.3) * sw

	# Gentle float on CRAZY CHICKEN DAY banner
	chicken_banner.position.y = _base_chicken_y + sin(_time * 2.2) * 3.5

	# Smooth marquee scroll on FLASH ticker
	flash_label.position.x -= delta * 34.0
	if flash_label.position.x < -310.0:
		flash_label.position.x = 240.0

	# World chat ticker rotation every 4.2 seconds
	_chat_timer += delta
	if _chat_timer >= 4.2:
		_chat_timer = 0.0
		_chat_idx = (_chat_idx + 1) % CHAT_MESSAGES.size()
		chat_label.text = CHAT_MESSAGES[_chat_idx]

	# Update UTC status clock every ~15 seconds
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
