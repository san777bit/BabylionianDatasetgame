class_name UI
extends RefCounted
## UI building blocks and small animations. The overall look lives in LibraryTheme.

const BG := Color(0.07, 0.06, 0.05)
const PANEL := Color(0.13, 0.11, 0.09, 0.96)
const PANEL_LIGHT := Color(0.19, 0.16, 0.13, 0.98)
const INK := Color(0.9, 0.86, 0.76)
const DIM := Color(0.6, 0.56, 0.48)
const ACCENT := Color(0.95, 0.78, 0.4)
const DANGER := Color(0.9, 0.35, 0.3)
const GOOD := Color(0.5, 0.85, 0.55)


static func label(text: String, size: int = 16, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	_animate_button(b)
	return b


## Hover: slight grow and brighten; press: quick squash.
static func _animate_button(b: Button) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2.0)
	b.mouse_entered.connect(func() -> void:
		if b.disabled:
			return
		var tw := b.create_tween().set_parallel()
		tw.tween_property(b, "scale", Vector2(1.04, 1.04), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "modulate", Color(1.15, 1.08, 0.95), 0.12))
	b.mouse_exited.connect(func() -> void:
		var tw := b.create_tween().set_parallel()
		tw.tween_property(b, "scale", Vector2.ONE, 0.15)
		tw.tween_property(b, "modulate", Color.WHITE, 0.15))
	b.button_down.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2(0.96, 0.96), 0.06))
	b.button_up.connect(func() -> void:
		if is_instance_valid(b):
			b.create_tween().tween_property(b, "scale", Vector2(1.04, 1.04), 0.1).set_trans(Tween.TRANS_BACK))


# --- small animations -----------------------------------------------------------

static func fade_in(c: CanvasItem, dur: float = 0.35, delay: float = 0.0) -> Tween:
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(c, "modulate:a", 1.0, dur)
	return tw


## Pops a control in: scale from 0.85 with a little overshoot.
static func pop_in(c: Control, dur: float = 0.3, delay: float = 0.0) -> void:
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(0.85, 0.85)
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel()
	tw.tween_property(c, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(c, "modulate:a", 1.0, dur * 0.7).set_delay(delay)


static func tween_bar(b: ProgressBar, to: float, dur: float = 0.5) -> void:
	b.create_tween().tween_property(b, "value", to, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


static func pulse(c: Control, amount: float = 1.15, dur: float = 0.25) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(amount, amount), dur * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, dur * 0.6)


static func shake(c: Control, strength: float = 8.0, dur: float = 0.3) -> void:
	var base := c.position
	var tw := c.create_tween()
	var steps := 6
	for i in steps:
		var k := 1.0 - float(i) / steps
		tw.tween_property(c, "position", base + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * k, dur / steps)
	tw.tween_property(c, "position", base, dur / steps)


## Text that rises and fades above `parent` at `pos`.
static func float_label(parent: Control, text: String, c: Color, pos: Vector2, size: int = 18) -> void:
	var l := label(text, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	l.top_level = true
	parent.add_child(l)
	l.position = pos
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", pos.y - 40, 1.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.7)
	tw.chain().tween_callback(l.queue_free)


## Banner that drops in at the top centre, waits, and fades away.
static func toast(parent: Control, text: String, c: Color) -> void:
	var p := panel(PANEL_LIGHT, 10)
	p.add_theme_stylebox_override("panel", style(PANEL_LIGHT, 8, 10, c))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.top_level = true
	var l := label(text, 17, c)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(l)
	parent.add_child(p)
	var count := parent.get_meta("toasts", 0) as int
	parent.set_meta("toasts", count + 1)
	await parent.get_tree().process_frame
	if not is_instance_valid(p):
		return
	var y := 16.0 + (count % 4) * 52.0
	p.position = Vector2((parent.size.x - p.size.x) / 2.0, y - 40)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.set_parallel()
	tw.tween_property(p, "position:y", y, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.chain().tween_interval(2.2)
	tw.chain().tween_property(p, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(func() -> void:
		parent.set_meta("toasts", maxi(0, (parent.get_meta("toasts", 1) as int) - 1))
		p.queue_free())


static func rich(size: int = 15) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_following = true
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", INK)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return r


static func style(color: Color, radius: int = 6, pad: int = 10, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if border.a > 0.0:
		s.set_border_width_all(2)
		s.border_color = border
	return s


static func panel(color: Color = PANEL, pad: int = 10, border: Color = LibraryTheme.LINE) -> PanelContainer:
	var p := PanelContainer.new()
	var s := LibraryTheme.box(color, border, 1, 7, pad, pad)
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 6
	p.add_theme_stylebox_override("panel", s)
	return p


static func heading(text: String, size: int = 22, color: Color = ACCENT) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", LibraryTheme.serif())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF  # a wrapping label in an HBox collapses to one letter per line
	return l


static func primary(b: Button) -> Button:
	b.theme_type_variation = "PrimaryButton"
	return b


static func ghost(b: Button) -> Button:
	b.theme_type_variation = "GhostButton"
	return b


## Thin ornamental divider.
static func divider() -> HSeparator:
	return HSeparator.new()


## "Name ........ 32 / 49" over a framed bar.
## `fill_skin`: artist sprite for the fill (battle_hp_fill_hero / _enemy), frame battle_hp_frame.
static func stat_bar(name: String, value: int, max_value: int, color: Color, from_value: int = -1, width: int = 0, fill_skin: String = "") -> VBoxContainer:
	var v := vbox(2)
	var row := hbox(4)
	v.add_child(row)
	var n := label(name, 13, DIM)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(n)
	var num := label("%d / %d" % [value, max_value], 13, INK)
	num.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(num)
	var b := bar(from_value if from_value >= 0 else value, max_value, color, width, fill_skin)
	v.add_child(b)
	if from_value >= 0 and from_value != value:
		tween_bar(b, value, 0.6)
	return v


## Small rounded tag: statuses, resources, defences.
## `icon_name`: artist icon (status_*) shown before the text when its file exists.
static func chip(text: String, c: Color, tip: String = "", icon_name: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", LibraryTheme.box(Color(c, 0.14), Color(c, 0.55), 1, 10, 8, 2))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := label(text, 13, c.lightened(0.15))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	var ic := UISkin.icon(icon_name, 24) if icon_name != "" else null
	if ic != null:
		var row := hbox(4)
		row.add_child(ic)
		row.add_child(l)
		p.add_child(row)
	else:
		p.add_child(l)
	p.tooltip_text = tip
	if tip != "":
		p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


static func flow(sep: int = 6) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	return f


## Book on the shelf: quality-coloured spine, name and its single property; flavour lines in the tooltip.
static func book_card(inst: Dictionary, chosen: bool = false, small: bool = false) -> PanelContainer:
	var q := Books.quality(inst)
	var b := Books.info(inst)
	var spine: Color = Books.QUALITY_COLORS[clampi(q, 0, 3)]
	var bg := Color(0.22, 0.17, 0.11, 0.95) if chosen else Color(0.12, 0.1, 0.08, 0.9)
	var st := LibraryTheme.box(bg, ACCENT if chosen else LibraryTheme.LINE, 1, 4, 8, 3 if small else 5)
	st.border_width_left = 5
	st.border_color = ACCENT if chosen else LibraryTheme.LINE
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", st)
	var row := hbox(6)
	p.add_child(row)
	var stripe := ColorRect.new()
	stripe.color = spine
	stripe.custom_minimum_size = Vector2(4, 0)
	row.add_child(stripe)
	var v := vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	var name := label(String(b.get("name", "?")), 12 if small else 14, ACCENT if chosen else (INK if q > 0 else DIM))
	v.add_child(name)
	v.add_child(label("%s · %s" % [Books.QUALITY_NAMES[clampi(q, 0, 3)], Books.describe(inst)], 11, spine.lightened(0.1) if q > 0 else DIM))
	var tip := PackedStringArray(["«%s» — %s" % [b.get("name", ""), b.get("author", "")], Books.describe(inst)])
	var lines: Array = b.get("lines", [])
	for t in lines.size():
		tip.append("%s: %s" % [Rules.tier_name(t), lines[t]])
	p.tooltip_text = "
".join(tip)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	if q <= 0:
		p.modulate.a = 0.75
	return p


## Empty Shelf slot placeholder.
static func empty_slot() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", LibraryTheme.box(Color(0.07, 0.06, 0.05, 0.6), LibraryTheme.LINE, 1, 4, 8, 5))
	p.add_child(label("пустой слот", 12, Color(DIM, 0.6)))
	return p


static func vbox(sep: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func bar(value: int, max_value: int, color: Color, width: int = 200, fill_skin: String = "") -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = maxi(1, max_value)
	b.value = value
	b.custom_minimum_size = Vector2(width, 12)
	b.show_percentage = false
	var fill: StyleBox = LibraryTheme.box(color, color.lightened(0.35), 1, 3, 0, 0)
	var back: StyleBox = LibraryTheme.box(Color(0.04, 0.035, 0.03), LibraryTheme.LINE, 1, 3, 0, 0)
	if fill_skin != "" and UISkin.has(fill_skin):
		fill = UISkin.box(fill_skin, fill, 0)
		back = UISkin.box("battle_hp_frame", back, 0)
		b.custom_minimum_size.y = maxf(12, UISkin.tex(fill_skin).get_height())
	b.add_theme_stylebox_override("fill", fill)
	b.add_theme_stylebox_override("background", back)
	return b


static func pips(value: int, max_value: int) -> String:
	var s := ""
	for i in max_value:
		s += "◆" if i < value else "◇"
	return s


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func fill_rect(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0


static func hex_color(s: String) -> String:
	return Color(s).to_html(false)


static func colored(text: String, c: Color) -> String:
	return "[color=#%s]%s[/color]" % [c.to_html(false), text]


static func book_line(inst: Dictionary) -> String:
	return "%s  [%s: %s]" % [Books.info(inst).get("name", "?"), Books.QUALITY_NAMES[clampi(Books.quality(inst), 0, 3)], Books.describe(inst)]
