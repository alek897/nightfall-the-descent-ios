extends Node3D

## Вступительная 3D воксельная катсцена KINGCRAFT (7 сцен).
## Отдельный модуль: не меняет игровой мир и сохранения, выгружает сцены после показа.

const NEXT_SCENE: String = "res://scenes/LoadingScreen.tscn"
const CUTSCENE_DIR: String = "res://cutscene/"

var _cam: Camera3D
var _stage_holder: Node3D
var _cur_stage: Dictionary = {}
var _cur_stage_id: String = ""

var _music_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _radio_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _loop_sfx_player: AudioStreamPlayer

var _ui: CanvasLayer
var _fade_rect: ColorRect
var _flash_rect: ColorRect
var _date_lbl: Label
var _sub_lbl: Label
var _timer_lbl: Label
var _title_lbl: Label
var _skip_btn: Button
var _glitch_rect: ColorRect
var _inv_overlay: Control
var _inv_slots: Array[PanelContainer] = []
var _clock_lbl: Label

var _skip_requested: bool = false
var _radio_bus_name: String = "CutsceneRadio"
var _click_sfx: AudioStreamWAV
var _portal_sfx: AudioStreamWAV
var _flash_sfx: AudioStreamWAV
var _static_sfx: AudioStreamWAV
var _heart_sfx: AudioStreamWAV
var _alarm_sfx: AudioStreamWAV

var _music_duck_db: float = -11.5 # ~30% под голосом
var _music_norm_db: float = -2.5
var _scene_time: float = 0.0
var _active_scene_num: int = 0
var _cam_base_pos: Vector3 = Vector3.ZERO
var _cam_base_look: Vector3 = Vector3.ZERO
var _shake_amp: float = 0.0


func _ready() -> void:
	GameSettings.ensure_loaded()
	_setup_audio()
	_setup_ui()

	_stage_holder = Node3D.new()
	add_child(_stage_holder)

	_cam = Camera3D.new()
	_cam.fov = 56.0
	_cam.near = 0.1
	_cam.far = 160.0
	add_child(_cam)

	call_deferred("_run_cutscene")


func _setup_audio() -> void:
	# Создаём отдельную шину с полосовым фильтром для рации (voice5a)
	if AudioServer.get_bus_index(_radio_bus_name) < 0:
		AudioServer.add_bus()
		var idx: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, _radio_bus_name)
		var bp: AudioEffectBandPassFilter = AudioEffectBandPassFilter.new()
		bp.cutoff_hz = 1350.0
		bp.resonance = 0.9
		AudioServer.add_bus_effect(idx, bp)
		var dist: AudioEffectDistortion = AudioEffectDistortion.new()
		dist.drive = 0.25
		dist.mode = AudioEffectDistortion.MODE_CLIP
		AudioServer.add_bus_effect(idx, dist)

	_click_sfx = CutsceneSFX.make_terminal_click()
	_portal_sfx = CutsceneSFX.make_portal_hum()
	_flash_sfx = CutsceneSFX.make_flash_boom()
	_static_sfx = CutsceneSFX.make_radio_static()
	_heart_sfx = CutsceneSFX.make_heartbeat()
	_alarm_sfx = CutsceneSFX.make_alarm_beep()

	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = _music_norm_db
	var m_path: String = CUTSCENE_DIR + "music.wav"
	if not ResourceLoader.exists(m_path):
		m_path = CUTSCENE_DIR + "music.mp3"
	if ResourceLoader.exists(m_path):
		var mr: Resource = load(m_path)
		if mr is AudioStreamWAV:
			var mw: AudioStreamWAV = (mr as AudioStreamWAV).duplicate()
			mw.loop_mode = AudioStreamWAV.LOOP_FORWARD
			mw.loop_begin = 0
			var bps: int = 2 if mw.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var ch: int = 2 if mw.stereo else 1
			mw.loop_end = int(mw.data.size() / maxi(1, bps * ch))
			_music_player.stream = mw
		elif mr is AudioStreamMP3:
			var mp: AudioStreamMP3 = (mr as AudioStreamMP3).duplicate()
			mp.loop = true
			_music_player.stream = mp
	add_child(_music_player)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.volume_db = 2.0
	add_child(_voice_player)

	_radio_player = AudioStreamPlayer.new()
	_radio_player.bus = _radio_bus_name
	_radio_player.volume_db = 3.5
	add_child(_radio_player)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = 0.0
	add_child(_sfx_player)

	_loop_sfx_player = AudioStreamPlayer.new()
	_loop_sfx_player.volume_db = -8.0
	add_child(_loop_sfx_player)


func _setup_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)

	# Лёгкая виньетка/глитч
	_glitch_rect = ColorRect.new()
	_glitch_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glitch_rect.color = Color(0.8, 0.1, 0.1, 0.0)
	_glitch_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_glitch_rect)

	# Нижняя полоса под субтитры (кинематографичный контраст)
	var sub_bar: ColorRect = ColorRect.new()
	sub_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sub_bar.offset_top = -96
	sub_bar.color = Color(0.0, 0.0, 0.0, 0.62)
	sub_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(sub_bar)

	# Дата в начале сцены (терминал)
	_date_lbl = Label.new()
	_date_lbl.position = Vector2(36, 28)
	_date_lbl.size = Vector2(560, 34)
	_date_lbl.add_theme_font_size_override("font_size", 20)
	_date_lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 0.88, 1.0))
	_date_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_date_lbl.add_theme_constant_override("outline_size", 4)
	_ui.add_child(_date_lbl)

	# Крупный таймер (сцена 4)
	_timer_lbl = Label.new()
	_timer_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_timer_lbl.offset_left = -220
	_timer_lbl.offset_right = 220
	_timer_lbl.offset_top = -50
	_timer_lbl.offset_bottom = 50
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_lbl.add_theme_font_size_override("font_size", 58)
	_timer_lbl.add_theme_color_override("font_color", Color(1.0, 0.25, 0.20, 1.0))
	_timer_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_timer_lbl.add_theme_constant_override("outline_size", 6)
	_timer_lbl.visible = false
	_ui.add_child(_timer_lbl)

	# Часы 16:15 (сцена 7a)
	_clock_lbl = Label.new()
	_clock_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_clock_lbl.offset_left = -160
	_clock_lbl.offset_right = -24
	_clock_lbl.offset_top = 64
	_clock_lbl.offset_bottom = 100
	_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_lbl.add_theme_font_size_override("font_size", 26)
	_clock_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45, 1.0))
	_clock_lbl.visible = false
	_ui.add_child(_clock_lbl)

	# Субтитры
	_sub_lbl = Label.new()
	_sub_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_sub_lbl.offset_left = 48
	_sub_lbl.offset_right = -48
	_sub_lbl.offset_top = -86
	_sub_lbl.offset_bottom = -12
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_size_override("font_size", 18)
	_sub_lbl.add_theme_color_override("font_color", Color(0.97, 0.95, 0.89, 1.0))
	_sub_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_sub_lbl.add_theme_constant_override("outline_size", 4)
	_ui.add_child(_sub_lbl)

	# Оверлей предметов инвентаря (сцена 7a)
	_inv_overlay = Control.new()
	_inv_overlay.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_inv_overlay.offset_left = -330
	_inv_overlay.offset_right = 330
	_inv_overlay.offset_top = 40
	_inv_overlay.offset_bottom = 128
	_inv_overlay.visible = false
	_ui.add_child(_inv_overlay)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	_inv_overlay.add_child(hbox)

	var items: Array[String] = ["Броня", "MP5", "2×Маг", "Нож", "Фляга", "Сигар.", "Зажиг.", "Аптеч.", "3×Пайк"]
	for it in items:
		var pc: PanelContainer = PanelContainer.new()
		pc.custom_minimum_size = Vector2(66, 62)
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.bg_color = Color(0.10, 0.12, 0.14, 0.88)
		st.border_color = Color(0.86, 0.72, 0.36, 0.95)
		st.set_border_width_all(2)
		st.set_corner_radius_all(4)
		pc.add_theme_stylebox_override("panel", st)
		var l: Label = Label.new()
		l.text = it
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color(0.96, 0.93, 0.84))
		pc.add_child(l)
		pc.modulate.a = 0.0
		hbox.add_child(pc)
		_inv_slots.append(pc)

	# Финальное название [KINGCRAFT]
	_title_lbl = Label.new()
	_title_lbl.text = "KINGCRAFT"
	_title_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_title_lbl.offset_left = -300
	_title_lbl.offset_right = 300
	_title_lbl.offset_top = -120
	_title_lbl.offset_bottom = -10
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 64)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.38, 1.0))
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.10, 0.06, 0.02, 0.96))
	_title_lbl.add_theme_constant_override("outline_size", 8)
	_title_lbl.modulate.a = 0.0
	_ui.add_child(_title_lbl)

	# Белая вспышка и чёрное затемнение
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_flash_rect)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade_rect)

	# Кнопка «Пропустить»
	_skip_btn = Button.new()
	_skip_btn.text = "ПРОПУСТИТЬ ▸"
	_skip_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_skip_btn.offset_left = -168
	_skip_btn.offset_right = -20
	_skip_btn.offset_top = 18
	_skip_btn.offset_bottom = 52
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.add_theme_font_size_override("font_size", 13)
	_skip_btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	var sk_st: StyleBoxFlat = StyleBoxFlat.new()
	sk_st.bg_color = Color(0.08, 0.08, 0.10, 0.72)
	sk_st.border_color = Color(0.76, 0.62, 0.34, 0.88)
	sk_st.set_border_width_all(1)
	sk_st.set_corner_radius_all(4)
	_skip_btn.add_theme_stylebox_override("normal", sk_st)
	_skip_btn.add_theme_stylebox_override("hover", sk_st)
	_skip_btn.pressed.connect(_request_skip)
	_ui.add_child(_skip_btn)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_request_skip()


func _request_skip() -> void:
	if _skip_requested:
		return
	_skip_requested = true
	if _voice_player.playing: _voice_player.stop()
	if _radio_player.playing: _radio_player.stop()
	if _loop_sfx_player.playing: _loop_sfx_player.stop()
	if _music_player.playing:
		var tw: Tween = create_tween()
		tw.tween_property(_music_player, "volume_db", -50.0, 0.4)
	await _fade_to(1.0, 0.45)
	_unload_stage()
	if GameState.is_wasteland() and ResourceLoader.exists(GameState.SCENE_WASTELAND):
		get_tree().change_scene_to_file(GameState.SCENE_WASTELAND)
	else:
		get_tree().change_scene_to_file(NEXT_SCENE)


func _load_voice(file_stem: String) -> AudioStream:
	var p: String = CUTSCENE_DIR + file_stem + ".mp3"
	if ResourceLoader.exists(p):
		return load(p)
	p = CUTSCENE_DIR + file_stem + ".wav"
	if ResourceLoader.exists(p):
		return load(p)
	return null


func _load_stage(stage_id: String) -> void:
	_unload_stage()
	_cur_stage = CutsceneStages.build_stage(stage_id)
	_cur_stage_id = stage_id
	_stage_holder.add_child(_cur_stage["root"])


func _unload_stage() -> void:
	if _cur_stage.has("root") and is_instance_valid(_cur_stage["root"]):
		_cur_stage["root"].queue_free()
	_cur_stage.clear()
	_cur_stage_id = ""


func _fade_to(target_a: float, dur: float) -> void:
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", target_a, dur)
	await tw.finished


func _flash_white(hold: float = 0.08, fade: float = 0.55) -> void:
	_sfx_player.stream = _flash_sfx
	_sfx_player.play()
	_flash_rect.color.a = 0.96
	await get_tree().create_timer(hold).timeout
	var tw: Tween = create_tween()
	tw.tween_property(_flash_rect, "color:a", 0.0, fade)
	await tw.finished


func _type_date(text: String) -> void:
	_date_lbl.text = ""
	for i in range(text.length()):
		if _skip_requested:
			return
		_date_lbl.text += text[i]
		if text[i] != " ":
			_sfx_player.stream = _click_sfx
			_sfx_player.play()
		await get_tree().create_timer(0.055).timeout


func _play_voice_with_subs(stem: String, full_text: String, use_radio: bool = false, fallback_dur: float = 5.0) -> void:
	if _skip_requested:
		return
	var st: AudioStream = _load_voice(stem)
	var dur: float = st.get_length() if st != null else fallback_dur
	if st != null:
		var pl: AudioStreamPlayer = _radio_player if use_radio else _voice_player
		pl.stream = st
		pl.play()

	if _music_player.playing:
		create_tween().tween_property(_music_player, "volume_db", _music_duck_db, 0.25)

	# Показ субтитров по фразам в такт голосу
	var chunks: Array[String] = _split_phrases(full_text)
	var per_chunk: float = maxf(1.2, dur / float(maxi(1, chunks.size())))
	var elapsed: float = 0.0
	for i in range(chunks.size()):
		if _skip_requested:
			return
		_sub_lbl.text = chunks[i]
		var wait_t: float = per_chunk if i < chunks.size() - 1 else maxf(0.1, dur - elapsed)
		await get_tree().create_timer(wait_t).timeout
		elapsed += wait_t

	if _music_player.playing:
		create_tween().tween_property(_music_player, "volume_db", _music_norm_db, 0.35)


func _split_phrases(txt: String) -> Array[String]:
	var out: Array[String] = []
	var cur: String = ""
	for ch in txt:
		cur += ch
		if (ch == "." or ch == "!" or ch == "?" or ch == "…") and cur.length() > 26:
			out.append(cur.strip_edges())
			cur = ""
	if not cur.strip_edges().is_empty():
		out.append(cur.strip_edges())
	if out.is_empty():
		out.append(txt)
	return out


func _set_cam(pos: Vector3, look: Vector3) -> void:
	_cam_base_pos = pos
	_cam_base_look = look
	_cam.position = pos
	_cam.look_at(look, Vector3.UP)


func _process(delta: float) -> void:
	if _skip_requested:
		return
	_scene_time += delta
	var shake: Vector3 = Vector3.ZERO
	if _shake_amp > 0.001:
		shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake_amp
		_shake_amp = maxf(0.0, _shake_amp - delta * 0.45)

	# Всегда плавное живое движение камеры и локальные анимации сцен
	match _active_scene_num:
		1:
			# Медленный отъезд над мегаполисом
			var p := Vector3(sin(_scene_time * 0.14) * 2.5, 13.5 + _scene_time * 0.18, 12.0 + _scene_time * 0.55)
			_cam.position = p + shake
			_cam.look_at(Vector3(0, 8.0, -18.0), Vector3.UP)
		2:
			if _scene_time < 7.0:
				var t := clampf(_scene_time / 7.0, 0.0, 1.0)
				_cam.position = Vector3(-3.0, 4.2, lerpf(6.5, 2.2, t)) + shake
				_cam.look_at(Vector3(-3.0, 3.2, -4.5), Vector3.UP)
			else:
				var t2 := clampf((_scene_time - 7.0) / 7.0, 0.0, 1.0)
				_cam.position = Vector3(lerpf(-1.0, 11.5, t2), 4.0, 5.2) + shake
				_cam.look_at(Vector3(lerpf(2.0, 11.5, t2), 2.2, -3.5), Vector3.UP)
		3:
			var t3 := clampf(_scene_time / 12.0, 0.0, 1.0)
			_cam.position = Vector3(lerpf(-5.0, 2.6, t3), 2.6, lerpf(3.2, 0.4, t3)) + shake
			_cam.look_at(Vector3(lerpf(-3.0, 2.8, t3), 2.2, -4.6), Vector3.UP)
			if _cur_stage.has("scan_line"):
				var sl: MeshInstance3D = _cur_stage["scan_line"]
				sl.position.y = 1.6 + fmod(_scene_time * 1.4, 2.8)
		4:
			var t4 := clampf(_scene_time / 11.0, 0.0, 1.0)
			_cam.position = Vector3(lerpf(-4.2, 4.2, t4), 2.5, 2.4) + shake
			_cam.look_at(Vector3(0.0, 2.2, -3.2), Vector3.UP)
		5:
			_cam.position = Vector3(sin(_scene_time * 0.25) * 0.8, 2.4, 4.6) + shake
			_cam.look_at(Vector3(0.0, 2.1, -3.5), Vector3.UP)
		6:
			if _cur_stage.has("lamps"):
				for i in range(_cur_stage["lamps"].size()):
					_cur_stage["lamps"][i].rotation.z = sin(_scene_time * 1.4 + float(i)) * 0.05
			var cut_t := fmod(_scene_time, 6.0)
			if cut_t < 2.5:
				_cam.position = Vector3(-0.6, 2.3, 4.8) + shake
				_cam.look_at(Vector3(0.0, 1.5, -1.6), Vector3.UP)
			elif cut_t < 4.2:
				_cam.position = Vector3(-1.8, 1.9, 1.4) + shake
				_cam.look_at(Vector3(-2.6, 1.5, -1.6), Vector3.UP)
			else:
				_cam.position = Vector3(1.8, 1.9, 1.4) + shake
				_cam.look_at(Vector3(2.6, 1.5, -1.6), Vector3.UP)
		7:
			if _cur_stage_id == "bg7a":
				_cam.position = Vector3(sin(_scene_time * 0.3) * 0.6, 2.3, 2.8) + shake
				_cam.look_at(Vector3(0.0, 1.3, -1.8), Vector3.UP)
			elif _cur_stage_id == "bg7c":
				_cam.position = Vector3(0.0, 2.4, lerpf(4.8, 1.8, clampf(_scene_time / 4.5, 0.0, 1.0))) + shake
				_cam.look_at(Vector3(0.0, 2.2, -3.4), Vector3.UP)
			elif _cur_stage_id == "bg7b":
				var tb := clampf(_scene_time / 6.5, 0.0, 1.0)
				_cam.position = Vector3(0.0, lerpf(1.9, 4.2, tb), lerpf(2.2, 4.5, tb)) + shake
				_cam.look_at(Vector3(0.0, lerpf(1.8, 14.0, tb), -28.0), Vector3.UP)
				if _cur_stage.has("float_rocks"):
					for i in range(_cur_stage["float_rocks"].size()):
						_cur_stage["float_rocks"][i].position.y += sin(_scene_time * 0.8 + float(i)) * delta * 0.3


func _run_cutscene() -> void:
	if _music_player.stream:
		_music_player.play()

	# --- СЦЕНА 1: 2067 год ---
	_active_scene_num = 1; _scene_time = 0.0
	_load_stage("bg1")
	_type_date("2067 год")
	await _fade_to(0.0, 0.8)
	_extinguish_city_windows()
	await _play_voice_with_subs("voice1", "К 2067 году человечество подошло к черте. Топливо, энергия, жизненно важные ресурсы — всё, на чём держался мир, подходило к концу. Тогда лучшие физики объединились в проекте «Порог». Их задача звучала как вызов самой природе: с помощью квантовой физики найти источник, который не иссякнет никогда.")
	if _skip_requested: return
	await _flash_white(0.12, 0.65)
	await _fade_to(1.0, 0.8)

	# --- СЦЕНА 2: 16 августа 2069 года ---
	_active_scene_num = 2; _scene_time = 0.0
	_load_stage("bg2")
	_type_date("16 августа 2069 года")
	_loop_sfx_player.stream = _portal_sfx
	_loop_sfx_player.play()
	await _fade_to(0.0, 0.8)
	_trigger_bg2_teleport()
	await _play_voice_with_subs("voice2", "Два года работы — и одна секунда, изменившая всё. Предмет исчез в одной точке и появился в другой. Первый этап был пройден. Учёные ещё не знали, где побывал куб по пути. Но приборы показали: между двумя платформами есть что-то ещё.")
	_loop_sfx_player.stop()
	if _skip_requested: return
	await _fade_to(1.0, 0.8)

	# --- СЦЕНА 3: 24 июня 2070 года ---
	_active_scene_num = 3; _scene_time = 0.0
	_load_stage("bg3")
	_type_date("24 июня 2070 года")
	await _fade_to(0.0, 0.8)
	await _play_voice_with_subs("voice3a", "Позади были десятки удачных экспериментов. Зонды возвращались с тем, чего не могло быть: пробами пригодного для дыхания воздуха и следами колоссальной энергии.")
	await get_tree().create_timer(0.5).timeout
	await _play_voice_with_subs("voice3b", "Профессор Левин: Приборы рассказали всё, что могли. Дальше должен идти человек.")
	if _skip_requested: return
	await _fade_to(1.0, 0.8)

	# --- СЦЕНА 4: 30 сентября 2070 года ---
	_active_scene_num = 4; _scene_time = 0.0
	_load_stage("bg4")
	_type_date("30 сентября 2070 года")
	await _fade_to(0.0, 0.8)
	await _play_voice_with_subs("voice4", "Доктор Ирина Вольская, доктор Марк Рейн и трое специально подготовленных бойцов сопровождения. Первые люди, шагнувшие в другое измерение. Приказ был прост: осмотреться, собрать данные и через трое суток вернуться на базу с докладом.")
	if _skip_requested: return
	await _flash_white(0.08, 0.35)
	_load_stage("bg4b")
	if _cur_stage.has("hall_light"):
		_cur_stage["hall_light"].light_energy = 0.25
	_timer_lbl.visible = true
	for sec in [0, 1, 2]:
		_timer_lbl.text = "71:59:%02d" % (59 - sec)
		await get_tree().create_timer(1.0).timeout
	_timer_lbl.visible = false
	await _fade_to(1.0, 0.8)

	# --- СЦЕНА 5: 2 октября 2070 года (радио + тишина + 3 октября) ---
	_active_scene_num = 5; _scene_time = 0.0
	_load_stage("bg5")
	_type_date("2 октября 2070 года")
	await _fade_to(0.0, 0.8)
	_trigger_bg5_alarm()
	_loop_sfx_player.stream = _static_sfx
	_loop_sfx_player.volume_db = -14.0
	_loop_sfx_player.play()
	_glitch_rect.color.a = 0.14
	await _play_voice_with_subs("voice5a", "Вольская (радио): База… этот мир не пуст. Повторяю, здесь кто-то… Не открывайте кольцо, пока…", true)
	_loop_sfx_player.stop()
	_glitch_rect.color.a = 0.0
	if _skip_requested: return
	# 2 секунды полной тишины (музыка тоже молчит)
	_sub_lbl.text = ""
	_music_player.stream_paused = true
	await get_tree().create_timer(2.0).timeout
	_music_player.stream_paused = false
	_load_stage("bg4b")
	_open_portal_anim()
	_type_date("3 октября 2070 года")
	await _play_voice_with_subs("voice5b", "3 октября, в назначенный час, кольцо всё же открыли. Из него никто не вышел.")
	if _skip_requested: return
	await _fade_to(1.0, 0.8)

	# --- СЦЕНА 6: 4 октября 2070 года ---
	_active_scene_num = 6; _scene_time = 0.0
	_load_stage("bg6")
	_type_date("4 октября 2070 года")
	await _fade_to(0.0, 0.8)
	await _play_voice_with_subs("voice6a", "«Мы не имеем права рисковать новыми людьми!»")
	await get_tree().create_timer(0.5).timeout
	await _play_voice_with_subs("voice6b", "«Мы не имеем права их там бросить.»")
	await get_tree().create_timer(0.5).timeout
	await _play_voice_with_subs("voice6c", "Вторую группу собирать не стали. Решено было отправить одного — того, кто привык действовать в одиночку и выживать там, где другие не могут. Наёмника.")
	if _skip_requested: return
	await _fade_to(1.0, 0.8)

	# --- СЦЕНА 7: 5 октября 2070 года, 16:15 ---
	_active_scene_num = 7; _scene_time = 0.0
	_load_stage("bg7a")
	_type_date("5 октября 2070 года, 16:15")
	_clock_lbl.text = "16:15"
	_clock_lbl.visible = true
	_inv_overlay.visible = true
	_loop_sfx_player.stream = _heart_sfx
	_loop_sfx_player.volume_db = -10.0
	_loop_sfx_player.play()
	await _fade_to(0.0, 0.8)
	_fly_in_inventory()
	await _play_voice_with_subs("voice7a", "Позывной — Саирес. Двадцать пять лет. Профессиональный боец, знающий науку выживания. Задание: найти экспедицию, выяснить, что случилось, и вернуться.")
	_inv_overlay.visible = false
	_clock_lbl.visible = false
	_loop_sfx_player.stop()
	if _skip_requested: return

	_scene_time = 0.0
	_load_stage("bg7c")
	_open_portal_anim()
	await _play_voice_with_subs("voice7b", "Левин: Пайка у вас на три дня.")
	await get_tree().create_timer(0.5).timeout
	await _play_voice_with_subs("voice7c", "Саирес: Значит, и времени у меня столько же.")
	if _skip_requested: return
	await _flash_white(0.10, 0.35)
	_load_stage("bg4b")
	await _fade_to(0.0, 0.15)
	await _flash_white(0.18, 0.7)

	# Финальный кадр: чужой мир + название KINGCRAFT
	_scene_time = 0.0
	_load_stage("bg7b")
	_sub_lbl.text = ""
	_date_lbl.text = ""
	await _fade_to(0.0, 0.9)
	await get_tree().create_timer(1.8).timeout
	var t_tw: Tween = create_tween()
	t_tw.tween_property(_title_lbl, "modulate:a", 1.0, 1.4)
	await get_tree().create_timer(3.8).timeout
	_request_skip()


func _extinguish_city_windows() -> void:
	if not _cur_stage.has("windows"):
		return
	var wins: Array = _cur_stage["windows"]
	for i in range(wins.size()):
		if _skip_requested or _active_scene_num != 1:
			return
		var wm: StandardMaterial3D = wins[i]
		if is_instance_valid(wm):
			var tw: Tween = create_tween()
			tw.tween_property(wm, "emission_energy_multiplier", 0.0, 0.25)
			tw.parallel().tween_property(wm, "albedo_color", Color(0.08, 0.09, 0.11), 0.25)
		await get_tree().create_timer(0.42).timeout


func _trigger_bg2_teleport() -> void:
	await get_tree().create_timer(4.2).timeout
	if _skip_requested or _active_scene_num != 2:
		return
	_open_portal_anim()
	_shake_amp = 0.16
	await get_tree().create_timer(1.8).timeout
	if _skip_requested or _active_scene_num != 2:
		return
	await _flash_white(0.08, 0.45)
	if _cur_stage.has("cube_a"): _cur_stage["cube_a"].visible = false
	if _cur_stage.has("cube_b"): _cur_stage["cube_b"].visible = true
	if _cur_stage.has("steam"): _cur_stage["steam"].emitting = true
	if _cur_stage.has("ice"):
		for ic in _cur_stage["ice"]:
			ic.visible = true
			create_tween().tween_property(ic, "scale", Vector3(1.0, 1.0, 1.0), 0.9)


func _open_portal_anim() -> void:
	if _cur_stage.has("portal"):
		var pr: Dictionary = _cur_stage["portal"]
		create_tween().tween_property(pr["glow_mat"], "emission_energy_multiplier", 3.2, 0.8)
		create_tween().tween_property(pr["disk_mat"], "albedo_color:a", 0.72, 1.0)
		create_tween().tween_property(pr["light"], "light_energy", 4.5, 0.8)


func _trigger_bg5_alarm() -> void:
	if _cur_stage.has("normal_light"):
		create_tween().tween_property(_cur_stage["normal_light"], "light_energy", 0.15, 0.8)
	for _i in range(6):
		if _skip_requested or _active_scene_num != 5:
			return
		_sfx_player.stream = _alarm_sfx
		_sfx_player.play()
		if _cur_stage.has("red_light"):
			_cur_stage["red_light"].light_energy = 3.2
		await get_tree().create_timer(0.45).timeout
		if _cur_stage.has("red_light"):
			_cur_stage["red_light"].light_energy = 0.25
		await get_tree().create_timer(0.45).timeout


func _fly_in_inventory() -> void:
	for pc in _inv_slots:
		if _skip_requested or _cur_stage_id != "bg7a":
			return
		var target_y: float = pc.position.y
		pc.position.y -= 28.0
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(pc, "modulate:a", 1.0, 0.25)
		tw.tween_property(pc, "position:y", target_y, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_sfx_player.stream = _click_sfx
		_sfx_player.play()
		await get_tree().create_timer(0.55).timeout
