extends RefCounted
class_name UIUtils

static func style_box(
	bg: Color,
	radius: int = 16,
	border_color: Color = Color(0, 0, 0, 0),
	border_width: int = 0,
	shadow_color: Color = Color(0, 0, 0, 0),
	shadow_size: int = 0,
	shadow_offset: Vector2 = Vector2(0, 6)
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_width > 0:
		sb.border_color = border_color
		sb.set_border_width_all(border_width)
	if shadow_size > 0:
		sb.shadow_color = shadow_color
		sb.shadow_size = shadow_size
		sb.shadow_offset = shadow_offset
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.5
	return sb

static func make_gradient_texture(w: int, h: int, c1: Color, c2: Color, vertical: bool = true) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ty: float = float(y) / maxf(float(h - 1), 1.0)
		for x in range(w):
			var tx: float = float(x) / maxf(float(w - 1), 1.0)
			var t: float = ty if vertical else clampf(tx * 0.55 + ty * 0.45, 0.0, 1.0)
			img.set_pixel(x, y, c1.lerp(c2, t))
	return ImageTexture.create_from_image(img)

static func add_label(
	parent: Node,
	text_str: String,
	size: int,
	color: Color,
	autowrap: bool = false,
	align: int = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var lbl := Label.new()
	lbl.text = text_str
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = align
	if autowrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(lbl)
	return lbl

static func attach_spring_press(ctrl: Control, scale_down: float = 0.96) -> void:
	ctrl.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				ctrl.pivot_offset = ctrl.size * 0.5
				var tw := ctrl.create_tween()
				if mb.pressed:
					tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
					tw.tween_property(ctrl, "scale", Vector2(scale_down, scale_down), 0.09)
				else:
					tw.set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
					tw.tween_property(ctrl, "scale", Vector2.ONE, 0.28)
	)

static func make_rounded_icon(tex_path: String, icon_size: float, corner_radius: int = 15) -> Control:
	var holder := PanelContainer.new()
	holder.custom_minimum_size = Vector2(icon_size, icon_size)
	holder.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	holder.add_theme_stylebox_override("panel", style_box(Color(0.18, 0.18, 0.20), corner_radius, Color(1, 1, 1, 0.12), 1))
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tex_rect := TextureRect.new()
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.custom_minimum_size = Vector2(icon_size, icon_size)
	tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(tex_path):
		tex_rect.texture = load(tex_path)
	holder.add_child(tex_rect)
	return holder

static func make_separator(color: Color, left_indent: int = 0) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", left_indent)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(line)
	return m
