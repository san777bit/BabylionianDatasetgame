class_name ShelfHud
extends Control
## The Shelf in the bottom-right corner, on the map and in the debate (artist's layers,
## tools/build_hud.py -> assets/ui/hud/). Books stand on the dark top shelf, as many as the hero has;
## the pawn lies beside them and breaks as Clarity falls (4 states). The parchment below is the
## description zone: hovering a book, the pawn or (in the debate) an action button prints its text there.
## Without the files the same layout is drawn with plain shapes.

signal book_clicked(index: int)

## The artist drew at 1920x1080; the game's viewport is 1280x720.
const S := 720.0 / 1080.0
const LAYOUT := "res://assets/ui/hud/layout.json"
## Fallback rects in the 1920x1080 frame (overridden by layout.json).
const DEFAULT := {
	"shelf": [1303, 620, 615, 458],
	"book_1": [1342, 672, 39, 137], "book_2": [1382, 672, 39, 137], "book_3": [1421, 672, 39, 137],
	"book_4": [1458, 682, 64, 128], "book_5": [1484, 678, 72, 133],
	"pawn_0": [1668, 716, 157, 95], "pawn_1": [1668, 716, 157, 95], "pawn_2": [1666, 716, 164, 95],
	"pawn_3": [1594, 750, 243, 62],
	# debate slots, bottom left (used by debate_screen)
	"btn_sword": [0, 624, 510, 126], "btn_shield": [0, 758, 492, 153], "btn_fire": [6, 918, 483, 155],
}
## Parchment zone inside the shelf frame (1920 frame).
const DESC := [1346, 830, 530, 216]
const INK := Color("#2e2014")
const INK_DIM := Color("#6b5640")
## Book title colour by quality on the parchment (dark versions of Books.QUALITY_COLORS):
## Шум, Обычная, Сильная, Редкая.
const QUALITY_INK: Array[Color] = [Color("#7d6e5e"), Color("#2e2014"), Color("#1d4f8c"), Color("#9a6400")]
const BOOK_FALLBACK := [Color("#6e1f1f"), Color("#a37a2a"), Color("#4a1414"), Color("#5c5414"), Color("#3e2414")]

static var _layout: Dictionary = {}

var _origin := Vector2.ZERO
var _books_root: Control
var _pawn: TextureRect
var _pawn_fallback: Label
var _title: Label
var _body: Label
var _books: Array = []
var _clarity := 0
var _max_clarity := 1
var _burning := false
var _hover_owner: Object = null


static func rect(key: String) -> Rect2:
	if _layout.is_empty():
		_layout = DEFAULT.duplicate()
		if FileAccess.file_exists(LAYOUT):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
			if d is Dictionary:
				_layout.merge(d, true)
	var r: Array = _layout.get(key, [0, 0, 0, 0])
	return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


## Height of the HUD in viewport units (for placing things above it).
static func height() -> float:
	return (1080.0 - rect("shelf").position.y) * S


static func width() -> float:
	return (1920.0 - rect("shelf").position.x) * S


func _ready() -> void:
	var sh := rect("shelf")
	_origin = sh.position
	anchor_left = 1
	anchor_right = 1
	anchor_top = 1
	anchor_bottom = 1
	offset_left = -width()
	offset_top = -height()
	offset_right = 0
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := UISkin.picture("hud/shelf")
	if back != null:
		back.stretch_mode = TextureRect.STRETCH_SCALE
		_place(back, sh)
		add_child(back)
	else:
		var p := Panel.new()
		p.add_theme_stylebox_override("panel", UI.style(Color(0.25, 0.13, 0.05), 4, 0, Color(0.55, 0.3, 0.08)))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(p, sh)
		add_child(p)
		var paper := ColorRect.new()
		paper.color = Color("#d9a877")
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(paper, _desc_rect().grow(8))
		add_child(paper)
	_books_root = Control.new()
	_books_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_books_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_books_root)
	_pawn = TextureRect.new()
	_pawn.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pawn.stretch_mode = TextureRect.STRETCH_SCALE
	_pawn.mouse_filter = Control.MOUSE_FILTER_STOP
	_pawn.mouse_entered.connect(_on_pawn_hover.bind(true))
	_pawn.mouse_exited.connect(_on_pawn_hover.bind(false))
	add_child(_pawn)
	_pawn_fallback = UI.label("♙", 56, Color("#efdcbc"))
	_pawn_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pawn_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pawn_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pawn.add_child(_pawn_fallback)
	_pawn_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Description zone on the parchment.
	var desc := VBoxContainer.new()
	desc.add_theme_constant_override("separation", 2)
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.clip_contents = true
	_place(desc, _desc_rect())
	add_child(desc)
	_title = UI.label("", 17, INK)
	_title.add_theme_font_override("font", LibraryTheme.serif())
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_child(_title)
	_body = UI.label("", 13, INK)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc.add_child(_body)
	_idle()


func _desc_rect() -> Rect2:
	return Rect2(DESC[0], DESC[1], DESC[2], DESC[3])


## Puts `c` at a rect of the 1920 frame, relative to the shelf's corner.
func _place(c: Control, r: Rect2) -> void:
	c.position = (r.position - _origin) * S
	c.size = r.size * S


## Clarity and books to show; `burning`: Жертва is choosing a book (books glow and are clickable).
func sync(clarity: int, max_clarity: int, books: Array, burning: bool = false) -> void:
	var changed := books != _books or burning != _burning or books.size() != _books.size()
	_clarity = clarity
	_max_clarity = maxi(1, max_clarity)
	_burning = burning
	_sync_pawn()
	if changed or _books_root.get_child_count() != mini(books.size(), Hero.SHELF_MAX):
		_books = books.duplicate()
		_sync_books()
	if _hover_owner == null:
		_idle()


## 0 whole (>75%), 1 crack, 2 broken in two, 3 crumbled (<=25%).
func pawn_state() -> int:
	var f := float(_clarity) / float(_max_clarity)
	if f > 0.75:
		return 0
	if f > 0.5:
		return 1
	if f > 0.25:
		return 2
	return 3


func _sync_pawn() -> void:
	var st := pawn_state()
	var key := "pawn_%d" % st
	_place(_pawn, rect(key))
	_pawn.texture = UISkin.tex("hud/" + key)
	_pawn_fallback.visible = _pawn.texture == null
	_pawn_fallback.modulate = Color(1, 1, 1).lerp(Color(0.55, 0.4, 0.35), st / 3.0)


func _sync_books() -> void:
	UI.clear(_books_root)
	for i in mini(_books.size(), Hero.SHELF_MAX):
		var key := "book_%d" % (i + 1)
		var r := rect(key)
		var t := UISkin.tex("hud/" + key)
		var b: Control
		if t != null:
			var tr := TextureRect.new()
			tr.texture = t
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			b = tr
		else:
			var cr := ColorRect.new()
			cr.color = BOOK_FALLBACK[i]
			b = cr
		_place(b, r)
		b.pivot_offset = Vector2(b.size.x / 2.0, b.size.y)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _burning else Control.CURSOR_ARROW
		b.mouse_entered.connect(_on_book_hover.bind(i, b, true))
		b.mouse_exited.connect(_on_book_hover.bind(i, b, false))
		b.gui_input.connect(_on_book_input.bind(i))
		if _burning:
			b.modulate = Color(1.25, 0.85, 0.6)
			var tw := b.create_tween().set_loops()
			tw.tween_property(b, "modulate", Color(1.45, 0.95, 0.6), 0.45)
			tw.tween_property(b, "modulate", Color(1.15, 0.8, 0.6), 0.45)
		_books_root.add_child(b)


func _on_book_hover(i: int, b: Control, on: bool) -> void:
	if on:
		b.position.y = (rect("book_%d" % (i + 1)).position.y - _origin.y) * S - 6.0
		if i < _books.size():
			var inst: Dictionary = _books[i]
			var q := Books.quality(inst)
			var head := Books.title(inst)
			var body := "%s · %s" % [Books.QUALITY_NAMES[clampi(q, 0, 3)], Books.describe(inst)]
			if _burning:
				body = "Сжечь эту книгу: следующее действие ×2.\n" + body
			describe(head, body, b, QUALITY_INK[clampi(q, 0, 3)])
	else:
		b.position.y = (rect("book_%d" % (i + 1)).position.y - _origin.y) * S
		clear(b)


func _on_book_input(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		book_clicked.emit(i)


func _on_pawn_hover(on: bool) -> void:
	if on:
		describe("Ясность %d / %d" % [_clarity, _max_clarity], "Нить мысли пешки. Чем меньше Ясности, тем сильнее надломлена фигура. На нуле спор проигран.", _pawn)
	else:
		clear(_pawn)


## Text in the description zone; `owner` is whoever asked (cleared only by the same owner).
func describe(title: String, body: String, owner: Object = null, title_color: Color = INK) -> void:
	_hover_owner = owner if owner != null else self
	_title.text = title
	_title.add_theme_color_override("font_color", title_color)
	_body.text = body


func clear(owner: Object = null) -> void:
	if owner != null and owner != _hover_owner:
		return
	_hover_owner = null
	_idle()


## Clears the text if it was put up by a node inside `parent` (before that node is rebuilt).
func clear_under(parent: Node) -> void:
	if is_instance_valid(_hover_owner) and _hover_owner is Node and parent.is_ancestor_of(_hover_owner as Node):
		clear()


## Nothing hovered: Clarity and how full the Shelf is.
func _idle() -> void:
	if _title == null:
		return
	_title.text = "Ясность %d / %d" % [_clarity, _max_clarity]
	_title.add_theme_color_override("font_color", INK)
	_body.text = "Книг на Полке: %d / %d. Наведите на книгу или приём, чтобы прочитать о нём." % [mini(_books.size(), Hero.SHELF_MAX), Hero.SHELF_MAX]
