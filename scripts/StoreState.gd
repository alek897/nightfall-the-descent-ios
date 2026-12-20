extends Node

signal app_state_changed(app_id: String)
signal app_progress_changed(app_id: String, progress: float)
signal theme_changed(is_dark: bool)

enum AppStatus { NOT_INSTALLED, CLOUD, DOWNLOADING, INSTALLED, UPDATE_AVAILABLE }

const SAVE_PATH := "user://kingstor_state.cfg"

# Pure OLED Dark Mode by default matching the reference screenshots
var is_dark_mode: bool = true
var app_statuses: Dictionary = {}
var app_progress: Dictionary = {}
var _download_speeds: Dictionary = {}
var badge_count: int = 34

var apps: Array[Dictionary] = [
	{
		"id": "shadow_blade",
		"name": "Shadow Blade X",
		"subtitle": "Экшен-RPG нового поколения",
		"developer": "Vortex Interactive",
		"kind": "game",
		"category": "Экшен",
		"rank": 1,
		"rating": 4.9,
		"rating_count": "124 тыс.",
		"age": "16+",
		"size": "2,4 ГБ",
		"version": "3.4.1",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/shadow_blade.png",
		"c1": Color("#0B3E1C"),
		"c2": Color("#2E8B3D"),
		"description": "Погрузитесь в яркий мир событий и битв, где каждый ход требует точности и скорости. Поддержка 120 Гц ProMotion и тактильной отдачи.",
		"whats_new": "• Специальное событие «Праздник подарков»\n• Поддержка контроллеров DualSense и Xbox\n• Оптимизация расхода батареи на iPhone",
		"reviews": [
			{"user": "Артем К.", "stars": 5, "title": "Лучший экшен года", "body": "Графика уровня консоли, ни одного лага на 120 Гц. Боевая система просто восторг!"},
			{"user": "Мария В.", "stars": 5, "title": "Невероятная атмосфера", "body": "Саундтрек и анимации проработаны до мелочей. Прошла за выходные."}
		]
	},
	{
		"id": "nova_drift",
		"name": "Nova Drift Pro",
		"subtitle": "Гонки, тюнинг, дрифт",
		"developer": "Apex Motorsport Lab",
		"kind": "game",
		"category": "Гонки",
		"rank": 2,
		"rating": 4.8,
		"rating_count": "89 тыс.",
		"age": "12+",
		"size": "1,8 ГБ",
		"version": "2.1.0",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/nova_drift.png",
		"c1": Color("#0E4A24"),
		"c2": Color("#4AD66D"),
		"description": "Реалистичная физика дрифта, 60 лицензированных спорткаров и ночные трассы Токио, Дубая и Альп.",
		"whats_new": "• Добавлено 4 новых гиперкара\n• Ночная трасса «Порт Йокогамы»",
		"reviews": [
			{"user": "Дмитрий С.", "stars": 5, "title": "Физика топ", "body": "Наконец-то аркадный дрифт, который ощущается живо и предсказуемо."}
		]
	},
	{
		"id": "cosmo_craft",
		"name": "Cosmo Craft Intro",
		"subtitle": "Казуальные",
		"developer": "Nebula Forge",
		"kind": "game",
		"category": "Стратегии",
		"rank": 3,
		"rating": 4.9,
		"rating_count": "54 тыс.",
		"age": "4+",
		"size": "890 МБ",
		"version": "1.9.4",
		"in_app": false,
		"arcade": true,
		"is_ad": false,
		"icon": "res://assets/icons/cosmo_craft.png",
		"c1": Color("#121C5F"),
		"c2": Color("#5F2DDC"),
		"description": "Эксклюзив KingStor+. Исследуйте процедурные галактики, стройте орбитальные станции без рекламы и встроенных покупок.",
		"whats_new": "• Новый биом: ледяные спутники\n• Кооператив до 8 игроков",
		"reviews": [
			{"user": "Елена Т.", "stars": 5, "title": "Релакс после работы", "body": "Никакой рекламы и доната — просто чистый космос и творчество."}
		]
	},
	{
		"id": "royal_chess",
		"name": "Royal Chess",
		"subtitle": "Уроки гроссмейстеров",
		"developer": "CrownMind Games",
		"kind": "game",
		"category": "Настольные",
		"rank": 4,
		"rating": 4.7,
		"rating_count": "41 тыс.",
		"age": "4+",
		"size": "145 МБ",
		"version": "5.0.2",
		"in_app": true,
		"arcade": true,
		"is_ad": false,
		"icon": "res://assets/icons/royal_chess.png",
		"c1": Color("#F0A51E"),
		"c2": Color("#73320F"),
		"description": "Классические шахматы с адаптивным тренером, тактическими задачами на каждый день и минималистичными 3D-досками.",
		"whats_new": "• Анализ партий за 1 секунду\n• Новая тема «Мрамор и золото»",
		"reviews": [
			{"user": "Игорь Л.", "stars": 5, "title": "Отличный разбор ошибок", "body": "За месяц поднял рейтинг на 200 пунктов благодаря ежедневным задачам."}
		]
	},
	{
		"id": "voxel_world",
		"name": "Voxel World",
		"subtitle": "Играйте в миллионы миров",
		"developer": "BlockCraft Studio",
		"kind": "game",
		"category": "Семейные",
		"rank": 5,
		"rating": 4.8,
		"rating_count": "210 тыс.",
		"age": "4+",
		"size": "640 МБ",
		"version": "4.2.0",
		"in_app": true,
		"arcade": true,
		"is_ad": false,
		"icon": "res://assets/icons/voxel_world.png",
		"c1": Color("#1A6EF5"),
		"c2": Color("#0A84FF"),
		"description": "Бесконечный мир блоков с динамическим освещением, строительством замков и выживанием вместе с друзьями.",
		"whats_new": "• Улучшены тени и отражения воды\n• Добавлены летающие острова",
		"reviews": [
			{"user": "Саша М.", "stars": 5, "title": "Любимая песочница", "body": "Очень плавно работает и удобно управлять одной рукой."}
		]
	},
	{
		"id": "flash_notes",
		"name": "Flash Notes AI",
		"subtitle": "Производительность",
		"developer": "Minimal Tools",
		"kind": "app",
		"category": "Продуктивность",
		"rank": 1,
		"rating": 4.9,
		"rating_count": "63 тыс.",
		"age": "4+",
		"size": "48 МБ",
		"version": "3.0.5",
		"in_app": true,
		"arcade": false,
		"is_ad": true,
		"icon": "res://assets/icons/flash_notes.png",
		"c1": Color("#0D1528"),
		"c2": Color("#1D335D"),
		"description": "Мгновенная фиксация идей с поддержкой Markdown, голосового ввода, тегов и шифрования на устройстве.",
		"whats_new": "• Мгновенный поиск по рукописным сканам\n• Интерактивные виджеты для рабочего стола",
		"reviews": [
			{"user": "Анна Г.", "stars": 5, "title": "Ничего лишнего", "body": "Открывается за долю секунды, идеально для учебы и работы."}
		]
	},
	{
		"id": "orbit_chat",
		"name": "Orbit AI",
		"subtitle": "Ваш ИИ-помощник",
		"developer": "Orbit Secure",
		"kind": "app",
		"category": "Продуктивность",
		"rank": 2,
		"rating": 4.9,
		"rating_count": "312 тыс.",
		"age": "12+",
		"size": "134 МБ",
		"version": "9.4.2",
		"in_app": false,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/orbit_chat.png",
		"c1": Color("#00D2FF"),
		"c2": Color("#0069FF"),
		"description": "Умный повседневный ИИ-ассистент: ответы на вопросы, перевод текста, работа с кодом и документами в один тап.",
		"whats_new": "• Новый голосовой режим\n• Мгновенный разбор фотографий",
		"reviews": [
			{"user": "Кирилл Д.", "stars": 5, "title": "Быстрый и удобный", "body": "Использую каждый день для учёбы, работы и идей."}
		]
	},
	{
		"id": "lumina_cam",
		"name": "Lumina Cam",
		"subtitle": "Редактор видео и фото",
		"developer": "Optic Labs Inc.",
		"kind": "app",
		"category": "Фото и видео",
		"rank": 3,
		"rating": 4.9,
		"rating_count": "96 тыс.",
		"age": "4+",
		"size": "112 МБ",
		"version": "6.1.3",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/lumina_cam.png",
		"c1": Color("#FFB428"),
		"c2": Color("#F5503C"),
		"description": "Ручной контроль выдержки, ISO и фокуса, а также 40 аутентичных пресетов 35-мм плёнки.",
		"whats_new": "• Новый профиль «Tokyo Night 800»\n• Быстрый запуск из виджета экрана блокировки",
		"reviews": [
			{"user": "Ольга Н.", "stars": 5, "title": "Кадры как на плёнку", "body": "Цветопередача невероятная, заменила стандартную камеру."}
		]
	},
	{
		"id": "pulse_music",
		"name": "Pulse Music",
		"subtitle": "Встречи, музыка и чат",
		"developer": "SoundCraft Audio",
		"kind": "app",
		"category": "Музыка",
		"rank": 4,
		"rating": 4.8,
		"rating_count": "178 тыс.",
		"age": "12+",
		"size": "98 МБ",
		"version": "7.8.0",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/pulse_music.png",
		"c1": Color("#FF2D6E"),
		"c2": Color("#8219D2"),
		"description": "Пространственное звучание, Lossless-стриминг, умные плейлисты по настроению и синхронизированные тексты песен.",
		"whats_new": "• Эквалайзер с 10 полосами\n• Офлайн-кэш в качестве Lossless",
		"reviews": [
			{"user": "Макс Р.", "stars": 5, "title": "Звук чистейший", "body": "Интерфейс летает, рекомендации попадают точно в мой вкус."}
		]
	},
	{
		"id": "zen_tasks",
		"name": "Zen Tasks",
		"subtitle": "Производительность",
		"developer": "Calm Flow Apps",
		"kind": "app",
		"category": "Продуктивность",
		"rank": 5,
		"rating": 4.8,
		"rating_count": "44 тыс.",
		"age": "4+",
		"size": "62 МБ",
		"version": "2.6.1",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/zen_tasks.png",
		"c1": Color("#34D778"),
		"c2": Color("#0E916E"),
		"description": "Планируйте день без стресса: таймер Помодоро, гибкие привычки и наглядная статистика прогресса.",
		"whats_new": "• Новые звуки природы для фокуса\n• Синхронизация календаря",
		"reviews": [
			{"user": "Виктория Ш.", "stars": 5, "title": "Помогает держать ритм", "body": "Очень приятный дизайн, хочется заходить каждый день."}
		]
	},
	{
		"id": "sonic_wave",
		"name": "Sonic Wave",
		"subtitle": "Make Your Day",
		"developer": "WaveForm Studio",
		"kind": "app",
		"category": "Музыка",
		"rank": 6,
		"rating": 4.8,
		"rating_count": "29 тыс.",
		"age": "4+",
		"size": "220 МБ",
		"version": "1.5.0",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/sonic_wave.png",
		"c1": Color("#7341FF"),
		"c2": Color("#2D128C"),
		"description": "Карманная студия для создания битов, лупов и саунд-дизайна с ультранизкой задержкой на iOS.",
		"whats_new": "• Библиотека из 300 новых сэмплов\n• Экспорт в WAV и FLAC",
		"reviews": [
			{"user": "Роман Ф.", "stars": 5, "title": "Карманный Ableton", "body": "Набрасываю идеи прямо в метро, всё звучит мощно."}
		]
	},
	{
		"id": "aegis_vpn",
		"name": "Aegis Shield",
		"subtitle": "Приватность и защита",
		"developer": "CyberSafe Lab",
		"kind": "app",
		"category": "Утилиты",
		"rank": 7,
		"rating": 4.9,
		"rating_count": "152 тыс.",
		"age": "4+",
		"size": "41 МБ",
		"version": "4.1.0",
		"in_app": true,
		"arcade": false,
		"is_ad": false,
		"icon": "res://assets/icons/aegis_vpn.png",
		"c1": Color("#10B9C3"),
		"c2": Color("#1455A5"),
		"description": "Защита Wi-Fi соединений, блокировка трекеров и проверка утечек паролей в один тап.",
		"whats_new": "• Ускорен протокол подключения\n• Мониторинг безопасности сети",
		"reviews": [
			{"user": "Павел К.", "stars": 5, "title": "Работает незаметно", "body": "Не садит батарею и подключается мгновенно."}
		]
	}
]

var browse_categories: Array[Dictionary] = [
	{"title": "Топ\nприложений\nпо загрузкам", "c1": Color("#9EC5FF"), "c2": Color("#5A9EFF"), "art": "podium_star", "filter": "app"},
	{"title": "Топ игр по\nзагрузкам", "c1": Color("#FFD19C"), "c2": Color("#FF9D6E"), "art": "podium_star", "filter": "game"},
	{"title": "Топ платных\nприложений", "c1": Color("#8CE89A"), "c2": Color("#45C45F"), "art": "podium_coin", "filter": "app"},
	{"title": "Топ платных\nигр", "c1": Color("#C6A6FF"), "c2": Color("#8C6AFF"), "art": "podium_coin", "filter": "game"},
	{"title": "Фото и видео", "c1": Color("#FFB8F0"), "c2": Color("#F676C6"), "art": "cards", "filter": "Фото и видео"},
	{"title": "Социальные\nсети", "c1": Color("#C2B8FF"), "c2": Color("#7F7CFF"), "art": "bubbles", "filter": "Музыка"}
]

func _ready() -> void:
	for a in apps:
		var id: String = a["id"]
		app_statuses[id] = AppStatus.NOT_INSTALLED
		app_progress[id] = 0.0
	# Authentic initial mix matching the screenshots (Update, Cloud, Open, Get)
	app_statuses["orbit_chat"] = AppStatus.UPDATE_AVAILABLE
	app_statuses["voxel_world"] = AppStatus.CLOUD
	app_statuses["sonic_wave"] = AppStatus.CLOUD
	app_statuses["lumina_cam"] = AppStatus.CLOUD
	app_statuses["royal_chess"] = AppStatus.CLOUD
	app_statuses["zen_tasks"] = AppStatus.INSTALLED
	load_state()

func _process(delta: float) -> void:
	var finished_ids: Array[String] = []
	for id in app_statuses.keys():
		if app_statuses[id] == AppStatus.DOWNLOADING:
			var speed: float = float(_download_speeds.get(id, 0.42))
			var p: float = float(app_progress.get(id, 0.0)) + delta * speed
			if p >= 1.0:
				p = 1.0
				finished_ids.append(id)
			app_progress[id] = p
			emit_signal("app_progress_changed", id, p)
	for id in finished_ids:
		app_statuses[id] = AppStatus.INSTALLED
		app_progress[id] = 1.0
		_download_speeds.erase(id)
		if OS.has_feature("mobile"):
			Input.vibrate_handheld(25)
		emit_signal("app_state_changed", id)
		save_state()

func get_app(app_id: String) -> Dictionary:
	for a in apps:
		if a["id"] == app_id:
			return a
	return {}

func get_apps_by_kind(kind: String) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for a in apps:
		if a["kind"] == kind:
			res.append(a)
	return res

func get_arcade_apps() -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for a in apps:
		if a.get("arcade", false):
			res.append(a)
	return res

func get_status(app_id: String) -> int:
	return int(app_statuses.get(app_id, AppStatus.NOT_INSTALLED))

func get_progress(app_id: String) -> float:
	return float(app_progress.get(app_id, 0.0))

func start_download(app_id: String) -> void:
	app_statuses[app_id] = AppStatus.DOWNLOADING
	app_progress[app_id] = 0.03
	_download_speeds[app_id] = randf_range(0.32, 0.56)
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(12)
	emit_signal("app_state_changed", app_id)

func cancel_download(app_id: String) -> void:
	if app_statuses.get(app_id, AppStatus.NOT_INSTALLED) == AppStatus.DOWNLOADING:
		app_statuses[app_id] = AppStatus.NOT_INSTALLED
		app_progress[app_id] = 0.0
		_download_speeds.erase(app_id)
		emit_signal("app_state_changed", app_id)

func update_all_pending() -> void:
	for a in apps:
		var id: String = a["id"]
		if get_status(id) == AppStatus.UPDATE_AVAILABLE:
			start_download(id)

func toggle_theme() -> void:
	is_dark_mode = not is_dark_mode
	save_state()
	emit_signal("theme_changed", is_dark_mode)

func reset_demo_state() -> void:
	for a in apps:
		var id: String = a["id"]
		app_statuses[id] = AppStatus.NOT_INSTALLED
		app_progress[id] = 0.0
	app_statuses["orbit_chat"] = AppStatus.UPDATE_AVAILABLE
	app_statuses["voxel_world"] = AppStatus.CLOUD
	app_statuses["sonic_wave"] = AppStatus.CLOUD
	app_statuses["lumina_cam"] = AppStatus.CLOUD
	app_statuses["royal_chess"] = AppStatus.CLOUD
	app_statuses["zen_tasks"] = AppStatus.INSTALLED
	_download_speeds.clear()
	save_state()
	for a in apps:
		emit_signal("app_state_changed", a["id"])

func palette() -> Dictionary:
	if is_dark_mode:
		return {
			"bg": Color("#000000"),
			"surface": Color("#1C1C1E"),
			"surface_alt": Color("#2C2C2E"),
			"ad_card": Color("#1B212C"),
			"text": Color("#FFFFFF"),
			"text_secondary": Color("#8E8E93"),
			"separator": Color(1, 1, 1, 0.14),
			"accent": Color("#0A84FF"),
			"pill_bg": Color("#1C222C"),
			"pill_bg_solid": Color("#2C2C2E"),
			"tab_bg": Color(0.11, 0.11, 0.13, 0.88),
			"tab_active_bg": Color(0.28, 0.30, 0.36, 0.56),
			"tab_border": Color(1, 1, 1, 0.22),
			"overlay": Color(0, 0, 0, 0.65),
			"card_shadow": Color(0, 0, 0, 0.45),
			"star": Color("#FF9F0A"),
			"red_badge": Color("#FF3B30")
		}
	return {
		"bg": Color("#FFFFFF"),
		"surface": Color("#F2F2F7"),
		"surface_alt": Color("#FFFFFF"),
		"ad_card": Color("#EEF4FF"),
		"text": Color("#1C1C1E"),
		"text_secondary": Color("#6E6E73"),
		"separator": Color(0, 0, 0, 0.10),
		"accent": Color("#007AFF"),
		"pill_bg": Color("#EFEFF4"),
		"pill_bg_solid": Color("#E5E5EA"),
		"tab_bg": Color(0.95, 0.95, 0.97, 0.92),
		"tab_active_bg": Color(0.0, 0.48, 1.0, 0.14),
		"tab_border": Color(0, 0, 0, 0.12),
		"overlay": Color(0, 0, 0, 0.38),
		"card_shadow": Color(0, 0, 0, 0.14),
		"star": Color("#FF9500"),
		"red_badge": Color("#FF3B30")
	}

func save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("prefs", "dark_mode", is_dark_mode)
	for id in app_statuses.keys():
		var st: int = int(app_statuses[id])
		if st == AppStatus.DOWNLOADING:
			st = AppStatus.NOT_INSTALLED
		cfg.set_value("apps", id, st)
	cfg.save(SAVE_PATH)

func load_state() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	is_dark_mode = bool(cfg.get_value("prefs", "dark_mode", true))
	if cfg.has_section("apps"):
		for id in cfg.get_section_keys("apps"):
			if app_statuses.has(id):
				app_statuses[id] = int(cfg.get_value("apps", id, AppStatus.NOT_INSTALLED))
