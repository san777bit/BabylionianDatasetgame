extends Control
## Main menu: continue, new run (with the Heir's book), endings seen, settings.

var body: VBoxContainer
var seed_edit: LineEdit
## Index of the chosen Heir book in Meta.heir_pool; -1 = no inheritance.
var heir_idx: int = -1
var _seed_text := "0"
var _tutorial := true
## The artist's book spread is the background: page colours for text.
var _book := false
## The title is drawn on the right page: no text header on the left one.
var _title_art := false
const PAGE_INK := Color("#2e2014")
const PAGE_DIM := Color("#6b5640")
const ARROW_RED := Color("#8e1a1a")


func _ready() -> void:
	UI.fill_rect(self)
	Music.play_theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	UI.fill_rect(bg)
	add_child(bg)
	# Pieces of the Library standing in a lamp-lit hall, the camera slowly circling.
	var backdrop := Backdrop3D.new()
	UI.fill_rect(backdrop)
	backdrop.anchor_left = 0.4
	add_child(backdrop)
	backdrop.setup(1, "sanctuary", [
		{"piece": "pawn", "pos": Vector3(0, 0, 0), "glow": Color(0.95, 0.9, 0.8, 1)},
		{"piece": "king", "pos": Vector3(-1.0, 0, -0.9)},
		{"piece": "queen", "pos": Vector3(1.0, 0, -0.8)},
		{"enemy": "rook_archivist", "pos": Vector3(-1.3, 0, 0.9)},
		{"enemy": "knight_heretic", "pos": Vector3(1.3, 0, 0.8)},
	])
	UI.fade_in(backdrop, 1.2)
	# Artist's book spread and art cover the 3D hall once their files exist.
	var book := UISkin.picture("menu_book_bg")
	if book != null:
		UI.fill_rect(book)
		add_child(book)
		backdrop.visible = false
	# Artist's title on the right page (drawn in the same 1920x1080 frame as the book), and under it
	# a small 3D scene: the MainMenuHolder stand with the pawn.
	var title := UISkin.picture("menu_title")
	if title != null:
		UI.fill_rect(title)
		add_child(title)
		_title_art = true
		var st := MenuStage.new()
		st.anchor_left = 1040.0 / 1920.0
		st.anchor_right = 1810.0 / 1920.0
		st.anchor_top = 430.0 / 1080.0
		st.anchor_bottom = 1010.0 / 1080.0
		add_child(st)
		UI.fade_in(st, 1.0, 0.3)
	var art := UISkin.picture("menu_art")
	if art != null:
		UI.fill_rect(art)
		art.anchor_left = 0.55
		art.offset_right = -40
		art.offset_top = 80
		art.offset_bottom = -80
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(art)
	_book = book != null
	var margin := MarginContainer.new()
	UI.fill_rect(margin)
	margin.add_theme_constant_override("margin_left", 70 if _book else 48)
	margin.add_theme_constant_override("margin_top", 60)
	margin.add_theme_constant_override("margin_bottom", 60)
	add_child(margin)
	var p := UI.panel(Color(UI.PANEL, 0.9), 24)
	p.custom_minimum_size = Vector2(540 if _book else 640, 0)
	if not UISkin.panel(p, "menu_panel", 24) and _book:
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if _book:
		p.theme = _page_theme()
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	margin.add_child(p)
	body = UI.vbox(10)
	p.add_child(body)
	_main()
	UI.fade_in(p, 0.5)


func _process(_delta: float) -> void:
	# Title breathes gently.
	if body != null and body.get_child_count() > 0 and not _title_art:
		var t := body.get_child(0) as Control
		t.modulate = Color(1, 1, 1).lerp(Color(1.15, 1.05, 0.85), 0.5 + 0.5 * sin(Time.get_ticks_msec() / 700.0))


func _header() -> void:
	UI.clear(body)
	if _title_art:
		return
	var plate := UISkin.picture("menu_title_plate")
	if plate != null:
		plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		plate.custom_minimum_size = Vector2(0, 150)
		body.add_child(plate)
	else:
		var t := UI.heading("Вавилонский датасет", 44, Color("#5a2a12") if _book else UI.ACCENT)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(t)
	var s := UI.label("Пешка-читатель в бесконечной шестиугольной Библиотеке", 15, _dim())
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(s)
	var orn := UI.label("─────  ♙  ─────", 16, LibraryTheme.BRASS)
	orn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(orn)


func _main() -> void:
	_header()
	var first := true
	if Game.has_save():
		body.add_child(_menu_button("Продолжить забег", _on_continue, true))
		first = false
	body.add_child(_menu_button("Новый забег", _new_run, first))
	body.add_child(_menu_button("Концовки", _endings, false))
	body.add_child(_menu_button("Настройки", _settings, false))
	body.add_child(_menu_button("Выход", func() -> void: get_tree().quit(), false))
	_stagger()


## Menu item: no box, only the word with the artist's arrow to its left; red on hover.
func _menu_button(text: String, cb: Callable, main: bool) -> Button:
	var b := UI.button(text, cb, 30 if main else 26)
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", LibraryTheme.serif())
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var ink := _ink()
	var red := ARROW_RED if _book else ARROW_RED.lightened(0.25)
	b.add_theme_color_override("font_color", ink)
	for k: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, red)
	b.add_theme_constant_override("h_separation", 14)
	var arrow := UISkin.tex("menu_arrow")
	var arrow_hi := UISkin.tex("menu_arrow_hover")
	if arrow != null:
		b.icon = arrow
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 64 if main else 56)
		b.add_theme_color_override("icon_normal_color", Color(1, 1, 1) if _book else Color(0.9, 0.86, 0.76))
		b.mouse_entered.connect(func() -> void:
			b.icon = arrow_hi if arrow_hi != null else arrow)
		b.mouse_exited.connect(func() -> void: b.icon = arrow)
	else:
		b.text = "⟶  " + text
	b.custom_minimum_size = Vector2(0, 46 if main else 40)
	return b


## Text colours: dark ink on the artist's book page, light ink over the 3D hall.
func _ink() -> Color:
	return PAGE_INK if _book else UI.INK


func _dim() -> Color:
	return PAGE_DIM if _book else UI.DIM


## Labels on the parchment page read in dark ink (theme for the menu panel only).
func _page_theme() -> Theme:
	var t := LibraryTheme.build()
	t.set_color("font_color", "Label", PAGE_INK)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "CheckBox", PAGE_INK)
	# LineEdit: no box, an ink underline.
	var le := StyleBoxFlat.new()
	le.bg_color = Color(PAGE_INK, 0.06)
	le.border_color = Color(PAGE_INK, 0.6)
	le.border_width_bottom = 2
	le.content_margin_left = 6
	le.content_margin_right = 6
	le.content_margin_top = 4
	le.content_margin_bottom = 4
	t.set_stylebox("normal", "LineEdit", le)
	var lf := le.duplicate() as StyleBoxFlat
	lf.border_color = ARROW_RED
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_color("font_color", "LineEdit", PAGE_INK)
	t.set_color("caret_color", "LineEdit", PAGE_INK)
	t.set_color("selection_color", "LineEdit", Color(ARROW_RED, 0.3))
	return t


## Page items appear one after another.
func _stagger() -> void:
	for i in body.get_child_count():
		UI.fade_in(body.get_child(i) as CanvasItem, 0.3, 0.04 * i)


func _on_continue() -> void:
	if Game.load_run():
		Game.goto(Game.continue_scene())


func _new_run() -> void:
	_header()
	if Game.has_save():
		body.add_child(_text("Новый забег сотрёт сохранённый.", 15, _red()))
	var row_seed := UI.hbox(12)
	body.add_child(row_seed)
	row_seed.add_child(_grid_label("Сид (0 — случайный)"))
	seed_edit = LineEdit.new()
	seed_edit.text = _seed_text
	seed_edit.custom_minimum_size = Vector2(160, 0)
	seed_edit.text_changed.connect(func(t: String) -> void: _seed_text = t)
	row_seed.add_child(seed_edit)
	if Meta.has_heir():
		body.add_child(_section_title("Наследник"))
		body.add_child(_text("Прошлая пешка потеряла нить. Новая берёт одну книгу с её Полки и начинает с ней.", 15, _dim()))
		for i in Meta.heir_pool.size():
			var inst: Dictionary = Meta.heir_pool[i]
			var b := _choice("%s · %s" % [Books.info(inst).get("name", "?"), Books.describe(inst)], i == heir_idx, _pick_heir.bind(i))
			b.tooltip_text = String(Books.line(inst, 3))
			body.add_child(b)
		body.add_child(_choice("Без наследства", heir_idx < 0, _pick_heir.bind(-1)))
	var tut := CheckBox.new()
	tut.text = "Обучение с Флюгером (первые залы Крыла I)"
	tut.button_pressed = _tutorial
	tut.toggled.connect(func(on: bool) -> void: _tutorial = on)
	if UISkin.has("ui_check_off") and UISkin.has("ui_check_on"):
		tut.add_theme_icon_override("unchecked", UISkin.tex("ui_check_off"))
		tut.add_theme_icon_override("checked", UISkin.tex("ui_check_on"))
	body.add_child(tut)
	body.add_child(_gap(6))
	body.add_child(_menu_button("Начать забег", _start, true))
	body.add_child(_menu_button("Назад", _main, false))
	_stagger()


func _pick_heir(i: int) -> void:
	heir_idx = i
	_new_run()


## Grid labels must not autowrap: a wrapping Label has no minimum width and collapses to one letter.
func _grid_label(text: String) -> Label:
	var l := UI.label(text, 16, _ink())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _start() -> void:
	Game.abandon_run()
	var heir := Meta.take_heir(heir_idx) if Meta.has_heir() else {}
	heir_idx = -1
	Game.start_new_run(int(_seed_text), heir, _tutorial)
	Game.goto(Game.SCENE_MAP)


func _endings() -> void:
	_header()
	body.add_child(_text("Концовка зависит от ветки. Победа над Королём Разиэлем открывает её.", 16, _ink()))
	for b: String in GameData.branch_ids():
		var br := GameData.branch(b)
		var got := b in Meta.endings
		var col := Color(String(br.get("color", "#ffffff")))
		if _book:
			col = col.darkened(0.45)
		var ed: Dictionary = GameData.dict("endings").get(b, {})
		var name := _text("%s: %s" % [br.get("name", b), ("«%s»" % ed.get("win_title", "концовка открыта")) if got else "закрыто"], 20, col if got else _dim())
		name.add_theme_font_override("font", LibraryTheme.serif())
		body.add_child(name)
		if got:
			var lines: Array = ed.get("win", [])
			var last: Variant = lines.back() if not lines.is_empty() else ""
			body.add_child(_text(String((last as Dictionary).get("text", "")) if last is Dictionary else String(last), 15, _ink()))
	body.add_child(_gap(6))
	body.add_child(_menu_button("Назад", _main, false))
	_stagger()


## Slider label, bus and the sound played when the slider is let go.
const VOLUME_ROWS := [
	["Музыка", "Music", ""],
	["Звуковые эффекты", "SFX", "piece"],
]


func _settings() -> void:
	_header()
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 8)
	body.add_child(g)
	_section(g, "Звук")
	for row: Array in VOLUME_ROWS:
		g.add_child(_grid_label(row[0]))
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 100
		s.step = 1
		s.value = roundf(Settings.volume(row[1]) * 100.0)
		s.custom_minimum_size = Vector2(200, 24)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pct := _grid_label("%d%%" % int(s.value))
		pct.custom_minimum_size = Vector2(48, 0)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct.add_theme_color_override("font_color", _dim())
		s.value_changed.connect(_on_volume.bind(row[1], pct))
		s.drag_ended.connect(_on_volume_set.bind(String(row[2])))
		g.add_child(s)
		g.add_child(pct)
	_section(g, "Игра")
	g.add_child(_grid_label("Скорость текста"))
	g.add_child(_text_speed_row())
	g.add_child(Control.new())
	_section(g, "Экран")
	_toggle(g, "Полный экран", Settings.fullscreen, Settings.set_fullscreen)
	_toggle(g, "Вертикальная синхр.", Settings.vsync, Settings.set_vsync, "Вертикальная синхронизация: убирает разрывы кадра, ограничивает FPS частотой монитора.")
	_section(g, "Графика")
	_toggle(g, "Штриховка тушью", Settings.ink, Settings.set_ink, "Контур и штриховка поверх 3D-сцен. Выключите, если игра тормозит.")
	body.add_child(_gap(4))
	body.add_child(_menu_button("Назад", _leave_settings, false))
	_stagger()


## Section caption across the three grid columns (label + two blanks).
func _section(g: GridContainer, text: String) -> void:
	var l := _section_title(text)
	if g.get_child_count() > 0:
		l.custom_minimum_size = Vector2(0, 30)
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	g.add_child(l)
	g.add_child(Control.new())
	g.add_child(Control.new())


## On/off row: label, checkbox, blank. Saved at once.
func _toggle(g: GridContainer, text: String, on: bool, apply: Callable, tip: String = "") -> void:
	var l := _grid_label(text)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP if tip != "" else Control.MOUSE_FILTER_IGNORE
	g.add_child(l)
	var c := CheckBox.new()
	c.button_pressed = on
	c.tooltip_text = tip
	if UISkin.has("ui_check_off") and UISkin.has("ui_check_on"):
		c.add_theme_icon_override("unchecked", UISkin.tex("ui_check_off"))
		c.add_theme_icon_override("checked", UISkin.tex("ui_check_on"))
	c.toggled.connect(func(v: bool) -> void:
		apply.call(v)
		Settings.save_settings())
	g.add_child(c)
	g.add_child(Control.new())


## Dialog text speed: words in a row, the chosen one in red (Медленно / Обычно / Быстро / Сразу).
func _text_speed_row() -> HBoxContainer:
	var row := UI.hbox(14)
	for i in Settings.TEXT_SPEEDS.size():
		var b := _choice(String(Settings.TEXT_SPEEDS[i]), i == Settings.text_speed, func() -> void:
			Settings.set_text_speed(i)
			Settings.save_settings()
			for j in row.get_child_count():
				_mark_choice(row.get_child(j) as Button, j == i), 16)
		row.add_child(b)
	return row


## A pick among options: plain word, red when chosen, red on hover.
func _choice(text: String, on: bool, cb: Callable, size: int = 17) -> Button:
	var b := UI.button(text, cb, size)
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	for k: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, _red())
	_mark_choice(b, on)
	return b


func _mark_choice(b: Button, on: bool) -> void:
	b.add_theme_color_override("font_color", _red() if on else _dim())
	b.add_theme_font_override("font", LibraryTheme.serif() if on else LibraryTheme.sans())


func _section_title(text: String) -> Label:
	var l := _text(text, 19, Color("#5a2a12") if _book else LibraryTheme.BRASS)
	l.add_theme_font_override("font", LibraryTheme.serif())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## Wrapping page text in the given colour.
func _text(text: String, size: int, c: Color) -> Label:
	var l := UI.label(text, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _red() -> Color:
	return ARROW_RED if _book else ARROW_RED.lightened(0.3)


func _on_volume(v: float, bus: String, pct: Label) -> void:
	Settings.set_volume(bus, v / 100.0)
	pct.text = "%d%%" % int(v)


## Let go of a slider: a sample at the new level, and the value is kept.
func _on_volume_set(changed: bool, sample: String) -> void:
	if not changed:
		return
	if sample != "":
		Sfx.play(sample)
	Settings.save_settings()


func _leave_settings() -> void:
	Settings.save_settings()
	_main()
