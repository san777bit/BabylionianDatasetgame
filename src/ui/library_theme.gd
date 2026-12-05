class_name LibraryTheme
extends RefCounted
## Project-wide look: dark walnut panels with brass edges, parchment ink, Bona Nova.
## Applied once to the root window (Game._ready), so every screen inherits it.

const WOOD := Color(0.15, 0.12, 0.095)
const WOOD_HI := Color(0.23, 0.18, 0.125)
const WOOD_LO := Color(0.1, 0.085, 0.068)
const BRASS := Color(0.72, 0.56, 0.3)
const BRASS_DIM := Color(0.38, 0.3, 0.2)
const LINE := Color(0.3, 0.24, 0.17)

static var _serif: Font
static var _sans: Font


## Project font: Bona Nova (Google Fonts, OFL, has Cyrillic) in assets/fonts/; Bold for
## titles, Regular for text. System serif/sans only if the files are missing.
const FONT_DIR := "res://assets/fonts/"


static func _file_or(path: String, names: Array, weight: int) -> Font:
	if ResourceLoader.exists(FONT_DIR + path):
		return load(FONT_DIR + path) as Font
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	return f


static func serif() -> Font:
	if _serif == null:
		_serif = _file_or("BonaNova-Bold.ttf", ["Georgia", "Cambria", "Times New Roman", "serif"], 600)
	return _serif


static func sans() -> Font:
	if _sans == null:
		_sans = _file_or("BonaNova-Regular.ttf", ["Segoe UI", "Noto Sans", "sans-serif"], 400)
	return _sans


static func box(bg: Color, border: Color = LINE, width: int = 1, radius: int = 5, pad_h: int = 12, pad_v: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = sans()
	t.default_font_size = 16

	# Buttons: carved wood with a brass edge that warms up on hover.
	var normal := box(WOOD_HI, BRASS_DIM)
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 3
	normal.shadow_offset = Vector2(0, 2)
	var hover := box(Color(0.3, 0.23, 0.15), BRASS)
	hover.shadow_color = Color(0.95, 0.7, 0.3, 0.18)
	hover.shadow_size = 6
	var pressed := box(WOOD_LO, BRASS)
	var disabled := box(Color(0.13, 0.115, 0.1, 0.75), Color(0.22, 0.2, 0.17))
	var focus := StyleBoxEmpty.new()
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, UI.INK)
		t.set_color("font_hover_color", type, Color(1.0, 0.92, 0.74))
		t.set_color("font_pressed_color", type, UI.ACCENT)
		t.set_color("font_hover_pressed_color", type, UI.ACCENT)
		t.set_color("font_disabled_color", type, Color(0.45, 0.42, 0.37))

	# Primary action: gilded.
	t.add_type("PrimaryButton")
	t.set_type_variation("PrimaryButton", "Button")
	var p_normal := box(Color(0.42, 0.29, 0.12), BRASS, 1)
	p_normal.shadow_color = Color(0.95, 0.65, 0.25, 0.25)
	p_normal.shadow_size = 6
	var p_hover := box(Color(0.55, 0.38, 0.15), Color(1.0, 0.82, 0.48), 1)
	p_hover.shadow_color = Color(1.0, 0.75, 0.3, 0.4)
	p_hover.shadow_size = 10
	t.set_stylebox("normal", "PrimaryButton", p_normal)
	t.set_stylebox("hover", "PrimaryButton", p_hover)
	t.set_stylebox("pressed", "PrimaryButton", box(Color(0.32, 0.22, 0.09), Color(1.0, 0.82, 0.48)))
	t.set_stylebox("disabled", "PrimaryButton", disabled)
	t.set_color("font_color", "PrimaryButton", Color(1.0, 0.95, 0.84))
	t.set_color("font_hover_color", "PrimaryButton", Color(1, 1, 0.95))

	# Quiet button: no fill until hovered.
	t.add_type("GhostButton")
	t.set_type_variation("GhostButton", "Button")
	t.set_stylebox("normal", "GhostButton", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
	t.set_stylebox("hover", "GhostButton", box(Color(1, 1, 1, 0.05), BRASS_DIM))
	t.set_color("font_color", "GhostButton", UI.DIM)

	# Panels.
	var panel := box(Color(UI.PANEL, 0.97), LINE, 1, 7, 12, 12)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 8
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	# Inputs.
	var field := box(WOOD_LO, LINE, 1, 4, 10, 6)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", box(WOOD_LO, BRASS, 1, 4, 10, 6))
	t.set_color("font_color", "LineEdit", UI.INK)
	t.set_color("caret_color", "LineEdit", UI.ACCENT)
	t.set_color("selection_color", "LineEdit", Color(BRASS, 0.4))
	t.set_stylebox("normal", "SpinBox", field)
	for cb in ["CheckBox", "CheckButton"]:
		t.set_stylebox("normal", cb, box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4, 6, 4))
		t.set_stylebox("hover", cb, box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 4, 6, 4))
		t.set_stylebox("pressed", cb, box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4, 6, 4))
		t.set_stylebox("hover_pressed", cb, box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 4, 6, 4))
		t.set_stylebox("focus", cb, focus)
		t.set_color("font_color", cb, UI.INK)
		t.set_color("font_hover_color", cb, Color(1.0, 0.92, 0.74))
		t.set_color("font_pressed_color", cb, UI.ACCENT)
	# Check boxes: a visible brass frame even when empty (the default icon vanishes on dark wood).
	t.set_icon("unchecked", "CheckBox", _check(false))
	t.set_icon("checked", "CheckBox", _check(true))

	# Popups and tooltips.
	var popup := box(Color(0.12, 0.1, 0.08, 0.98), BRASS_DIM, 1, 5, 6, 6)
	popup.shadow_color = Color(0, 0, 0, 0.5)
	popup.shadow_size = 8
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", box(Color(0.3, 0.23, 0.15), Color(0, 0, 0, 0), 0, 3, 6, 4))
	t.set_color("font_color", "PopupMenu", UI.INK)
	t.set_color("font_hover_color", "PopupMenu", Color(1.0, 0.92, 0.74))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.1, 0.085, 0.07, 0.97), BRASS, 1, 5, 10, 7))
	t.set_color("font_color", "TooltipLabel", UI.INK)
	t.set_font_size("font_size", "TooltipLabel", 14)

	# Tabs.
	t.set_stylebox("panel", "TabContainer", box(Color(UI.PANEL, 0.97), LINE, 1, 6, 12, 12))
	var tab_sel := box(Color(0.22, 0.17, 0.12), BRASS, 0, 5, 16, 7)
	tab_sel.border_width_top = 2
	tab_sel.corner_radius_bottom_left = 0
	tab_sel.corner_radius_bottom_right = 0
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	var tab_un := box(Color(0.12, 0.1, 0.08), LINE, 0, 5, 16, 7)
	tab_un.corner_radius_bottom_left = 0
	tab_un.corner_radius_bottom_right = 0
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.18, 0.14, 0.1), LINE, 0, 5, 16, 7))
	t.set_color("font_selected_color", "TabContainer", UI.ACCENT)
	t.set_color("font_unselected_color", "TabContainer", UI.DIM)
	t.set_color("font_hovered_color", "TabContainer", UI.INK)
	t.set_font("font", "TabContainer", serif())
	t.set_font_size("font_size", "TabContainer", 17)

	# Scrollbars: thin brass rails.
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 0, 3, 3, 3))
		t.set_stylebox("grabber", sb, box(BRASS_DIM, Color(0, 0, 0, 0), 0, 3, 3, 3))
		t.set_stylebox("grabber_highlight", sb, box(BRASS, Color(0, 0, 0, 0), 0, 3, 3, 3))
		t.set_stylebox("grabber_pressed", sb, box(UI.ACCENT, Color(0, 0, 0, 0), 0, 3, 3, 3))

	var sep := StyleBoxLine.new()
	sep.color = LINE
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 10)

	# Sliders: dark groove, brass fill and a brass knob.
	t.set_stylebox("slider", "HSlider", box(WOOD_LO, LINE, 1, 3, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", box(BRASS_DIM, Color(0, 0, 0, 0), 0, 3, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(BRASS, Color(0, 0, 0, 0), 0, 3, 0, 3))
	t.set_icon("grabber", "HSlider", _knob(BRASS))
	t.set_icon("grabber_highlight", "HSlider", _knob(UI.ACCENT))
	t.set_icon("grabber_disabled", "HSlider", _knob(BRASS_DIM))
	t.set_stylebox("focus", "HSlider", focus)

	t.set_color("font_color", "Label", UI.INK)
	t.set_color("default_color", "RichTextLabel", UI.INK)
	return t


## Round slider knob with a dark rim, drawn once at theme build.
static func _knob(c: Color, d: int = 18) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			var col := c if dist < r - 2.0 else WOOD_LO
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


## Square check box icon: brass frame, a filled brass square inside when checked.
static func _check(on: bool, d: int = 18) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in d:
		for x in d:
			var edge := mini(mini(x, y), mini(d - 1 - x, d - 1 - y))
			if edge <= 1:
				img.set_pixel(x, y, BRASS)
			elif edge >= 4 and on:
				img.set_pixel(x, y, UI.ACCENT)
			elif edge >= 2:
				img.set_pixel(x, y, Color(WOOD_LO, 0.9))
	return ImageTexture.create_from_image(img)
