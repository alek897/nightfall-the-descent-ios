extends RaptorTouchUI
## HUD вертолёта: раскладка полицейского HUD с фото + кнопки ВВЕРХ / ВНИЗ.

func _police() -> bool:
	return true

func _buttons() -> Dictionary:
	var b := super._buttons()
	b["radio"] = [1018, 571, 36, 36, 1, "РАДИО"]
	b["up"] = [915, 415, 36, 36, 1, "ВВЕРХ"]
	b["down"] = [915, 520, 36, 36, 1, "ВНИЗ"]
	return b

func _tap(id: String) -> void:
	match id:
		"exit": vehicle.try_exit()
		"camera": vehicle.cycle_camera()
		"siren": vehicle.toggle_siren()
		"horn": AudioManager.play_at("heli_horn", vehicle.global_position, 2.0)
		"radio": AudioManager.play_sfx("heli_radio")
		"lights": vehicle.toggle_lamp()
		"hazard": _hazard = not _hazard

func _apply() -> void:
	var held := _fingers.values()
	_nos = "nos" in held
	vehicle.boost = _nos and _nitro > 0.0
	vehicle.hover = "handbrake" in held
	vehicle.input_move = Vector3(
		float("left" in held) - float("right" in held),
		float("up" in held) - float("down" in held),
		0.0 if "handbrake" in held else float("gas" in held or "nos" in held) - 0.5 * float("brake" in held))

func _process(delta: float) -> void:
	if vehicle == null or vehicle.is_wrecked():
		visible = false
		return
	_fuel = maxf(0.05, _fuel - delta * 0.0008)
	if _nos:
		_nitro = maxf(0.0, _nitro - delta * 0.2)
		if _nitro <= 0.0:
			vehicle.boost = false
	else:
		_nitro = minf(1.0, _nitro + delta * 0.06)
	_root.queue_redraw()

func _paint() -> void:
	super._paint()
	for id in ["radio", "up", "down"]:
		var v: Array = _buttons()[id]
		var c := _pt(v[0], v[1], v[4])
		if id == "radio":
			var s := _s()
			_root.draw_rect(Rect2(c + Vector2(-15, -8) * s, Vector2(30, 22) * s), WHITE, false, 2.5 * s)
			_root.draw_arc(c + Vector2(6, 3) * s, 5 * s, 0, TAU, 16, WHITE, 2 * s)
			_line(c, [Vector2(-10, -8), Vector2(10, -18)], WHITE, 2.5)
		else:
			var d := -1.0 if id == "up" else 1.0
			_line(c, [Vector2(-15, -7 * d), Vector2(0, 9 * d), Vector2(15, -7 * d)], CYAN, 7)
