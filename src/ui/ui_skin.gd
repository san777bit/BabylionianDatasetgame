class_name UISkin
## The artist's UI sprites (design/UI_ART_SPRITES.md) from assets/ui/. Every helper falls back
## to the procedural look when a file is missing, so the game looks the same until art arrives
## and each sprite switches on as soon as its PNG is dropped into the folder.
## Files are at game size (1x, screen 1280x720); 2x sources may live in assets/ui/src/.
## 9-slice margins and text padding per file: assets/ui/skin.json (see SKIN_JSON).

const DIR := "res://assets/ui/"
const SKIN_JSON := "res://assets/ui/skin.json"
const DEFAULT_MARGIN := 12

## Every sprite the code looks for (base names, without state suffixes). The report tool and
## the tests use this list; keep it in step with UI_ART_SPRITES.md.
const SPRITES := {
	"menu": ["menu_book_bg", "menu_title_plate", "menu_art", "menu_panel", "menu_btn",
		"ui_check_off", "ui_check_on"],
	"battle": ["battle_btn_sword", "battle_btn_shield", "battle_btn_fire", "battle_sub_btn",
		"icon_argument", "icon_question", "icon_provoke", "icon_alibi", "icon_rethink",
		"battle_shelf", "battle_book_noise", "battle_book_common", "battle_book_strong", "battle_book_rare",
		"battle_book_empty", "battle_book_selected", "battle_book_burn",
		"battle_hp_frame", "battle_hp_fill_hero", "battle_hp_fill_enemy",
		"intent_attack", "intent_heavy", "intent_windup", "intent_shield", "intent_purge",
		"intent_reshuffle", "intent_game",
		"status_stun", "status_irritate", "status_double", "status_advantage", "status_shield",
		"battle_tip_box"],
	"dialog": ["dialog_box", "dialog_name_plate", "dialog_next", "dialog_choice_btn"],
}
## Button states looked up as {name}_{state}.png; a missing state reuses the normal sprite.
const BUTTON_STATES := ["hover", "pressed", "disabled"]

static var _tex: Dictionary = {}
static var _cfg: Dictionary = {}
static var _cfg_loaded := false


static func path_of(name: String) -> String:
	return DIR + name + ".png"


## Imported resource when the editor has seen the file, raw PNG otherwise (fresh drop, headless).
static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	var p := path_of(name)
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	elif FileAccess.file_exists(p):
		var img := Image.load_from_file(ProjectSettings.globalize_path(p))
		if img != null and not img.is_empty():
			t = ImageTexture.create_from_image(img)
	_tex[name] = t
	return t


static func has(name: String) -> bool:
	return tex(name) != null


## Drops cached lookups (after files were added while the game runs, and in tests).
static func reload() -> void:
	_tex.clear()
	_cfg.clear()
	_cfg_loaded = false


## Per-file settings: {"dialog_box": {"margin": [l, t, r, b], "content": [l, t, r, b]}}.
static func cfg(name: String) -> Dictionary:
	if not _cfg_loaded:
		_cfg_loaded = true
		if FileAccess.file_exists(SKIN_JSON):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_JSON))
			if d is Dictionary:
				_cfg = d
	var c: Variant = _cfg.get(name, {})
	return c if c is Dictionary else {}


static func _four(v: Variant, fallback: int) -> Array:
	if v is Array and (v as Array).size() == 4:
		return v
	if v is float or v is int:
		return [v, v, v, v]
	return [fallback, fallback, fallback, fallback]


## 9-slice stylebox from `name`, or `fallback` (may be null) when there is no such file.
static func box(name: String, fallback: StyleBox = null, content_pad: int = -1) -> StyleBox:
	var t := tex(name)
	if t == null:
		return fallback
	var c := cfg(name)
	var m := _four(c.get("margin"), DEFAULT_MARGIN)
	var pad := _four(c.get("content"), content_pad if content_pad >= 0 else int(m[0]))
	var s := StyleBoxTexture.new()
	s.texture = t
	s.texture_margin_left = float(m[0])
	s.texture_margin_top = float(m[1])
	s.texture_margin_right = float(m[2])
	s.texture_margin_bottom = float(m[3])
	s.content_margin_left = float(pad[0])
	s.content_margin_top = float(pad[1])
	s.content_margin_right = float(pad[2])
	s.content_margin_bottom = float(pad[3])
	if bool(c.get("tile", false)):
		s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return s


## Text colour for a panel sprite (skin.json "font"), or `default` when the sprite or the
## entry is missing: dark ink on the parchment dialog boxes.
static func ink(name: String, default: Color) -> Color:
	if tex(name) == null:
		return default
	var c := cfg(name)
	return Color(String(c["font"])) if c.has("font") else default


## Puts the sprite on a panel-like control (PanelContainer "panel" style). True if applied.
static func panel(c: Control, name: String, content_pad: int = -1) -> bool:
	var s := box(name, null, content_pad)
	if s == null:
		return false
	c.add_theme_stylebox_override("panel", s)
	return true


## Button skin from name, name_hover, name_pressed, name_disabled. True if applied.
## Text colours can be set per file in skin.json: "font": "#hex", "font_disabled": "#hex".
static func button(b: Button, name: String) -> bool:
	var normal := box(name)
	if normal == null:
		return false
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st: String in BUTTON_STATES:
		var s := box("%s_%s" % [name, st], normal)
		b.add_theme_stylebox_override(st, s)
	b.add_theme_stylebox_override("hover_pressed", box(name + "_pressed", b.get_theme_stylebox("hover")))
	var c := cfg(name)
	if c.has("font"):
		var fc := Color(String(c["font"]))
		for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, fc)
	if c.has("font_disabled"):
		b.add_theme_color_override("font_disabled_color", Color(String(c["font_disabled"])))
	return true


## Icon control for `name` at `size` px, or null when there is no such file.
static func icon(name: String, size: float) -> TextureRect:
	var t := tex(name)
	if t == null:
		return null
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	return r


## Full-rect picture (backgrounds, art), or null.
static func picture(name: String) -> TextureRect:
	var t := tex(name)
	if t == null:
		return null
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Which sprites of SPRITES are present: {"present": [...], "missing": [...]}; states not counted.
static func report() -> Dictionary:
	var present: Array[String] = []
	var missing: Array[String] = []
	for group: String in SPRITES:
		for n: String in SPRITES[group]:
			if has(n):
				present.append(n)
			else:
				missing.append(n)
	return {"present": present, "missing": missing}
