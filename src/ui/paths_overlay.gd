class_name PathsOverlay
extends Control
## The Paths screen (P on the map): three branch cards with the artist's trees (data/paths.json,
## assets/ui/paths/) and the shared pool in the header. Won debates give experience, every full
## portion is a point, a point buys an open node of any branch. One evolution per run: it closes the lower half of the
## other two trees. Node art: assets/ui/paths/nodes/{branch}_{slot}_{open|locked}.png,
## positions from assets/ui/paths/layout.json (tools/extract_path_nodes.py).

signal closed

const ICON_SIZE := 64.0
## card_*.png: width / height and the black field inside it (fractions of the card).
const CARD_ASPECT := 602.0 / 962.0
const CARD_INNER := Rect2(0.18, 0.095, 0.605, 0.73)
const LINE_C := Color(0.86, 0.8, 0.68, 0.55)
const LINE_TAKEN := 0.95

var _cols: HBoxContainer
var _pool: Label
var _info_title: Label
var _info_text: Label
var _layout: Dictionary = {}
var _scale := 0.8


func _ready() -> void:
	UI.fill_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.03, 0.97)
	UI.fill_rect(dim)
	add_child(dim)
	var margin := MarginContainer.new()
	UI.fill_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	var root := UI.vbox(6)
	margin.add_child(root)
	var top := UI.hbox()
	root.add_child(top)
	var t := UI.heading("Пути", 26)
	top.add_child(t)
	_pool = UI.label("", 17, UI.DIM)
	_pool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_pool)
	# Same plate as the branch names; no hover sprite, so the text lights up instead.
	var close := UI.button("✕  Закрыть (P)", _close)
	if UISkin.button(close, "dialog_name_plate"):
		close.add_theme_color_override("font_hover_color", UI.ACCENT)
	top.add_child(close)
	_cols = UI.hbox(28)
	_cols.alignment = BoxContainer.ALIGNMENT_CENTER
	_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_cols)
	# The dialog's parchment box (assets/ui/dialog_box.png) with its dark ink.
	var info := UI.panel(UI.PANEL, 10)
	UISkin.panel(info, "dialog_box", 18)
	info.custom_minimum_size = Vector2(0, 64)
	root.add_child(info)
	var iv := UI.vbox(2)
	info.add_child(iv)
	var ink := UISkin.ink("dialog_box", UI.INK)
	_info_title = UI.heading("", 18, ink.lerp(Color(0.45, 0.1, 0.05), 0.5))
	_info_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	iv.add_child(_info_title)
	_info_text = UI.label("", 15, ink)
	_info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(_info_text)
	var f := FileAccess.open("res://assets/ui/paths/layout.json", FileAccess.READ)
	if f != null:
		_layout = JSON.parse_string(f.get_as_text())
	visible = false


func open() -> void:
	refresh()
	_hint()
	visible = true
	UI.fade_in(self, 0.2)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.pressed:
		return
	var k := (event as InputEventKey).keycode
	if k == KEY_ESCAPE or k == KEY_P:
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	UI.clear(_cols)
	var h := Game.hero
	_pool.text = "Очки: %d     Опыт до очка: %d / %d" % [h.unspent(), h.xp, h.xp_cost()]
	_pool.add_theme_color_override("font_color", UI.ACCENT if h.unspent() > 0 else UI.DIM)
	for b: String in Hero.BRANCH_PIECES:
		_cols.add_child(_column(b))


func _hint() -> void:
	var h := Game.hero
	_info_title.text = "Наведи на узел"
	_info_text.text = "Выигранные споры дают опыт, каждое очко вкладывай в любую ветку. Эволюция одна на забег." \
		+ (" Свободных очков: %d." % h.unspent() if h.unspent() > 0 else "")


func _column(b: String) -> Control:
	var h := Game.hero
	var br := GameData.branch(b)
	var col_c := Color(String(br.get("color", "#ffffff")))
	# The artist's card (assets/ui/paths/card_{branch}.png): name on the top parchment strip,
	# the tree inside the black field, the experience bar on the bottom strip.
	var ch := clampf(get_viewport_rect().size.y - 270.0, 400.0, 620.0)
	var cw := ch * CARD_ASPECT
	var card := Control.new()
	card.custom_minimum_size = Vector2(cw, ch)
	var bg := TextureRect.new()
	bg.texture = UISkin.tex("paths/card_" + b)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.size = Vector2(cw, ch)
	card.add_child(bg)
	var inner := Rect2(cw * CARD_INNER.position.x, ch * CARD_INNER.position.y, cw * CARD_INNER.size.x, ch * CARD_INNER.size.y)
	var tree := _tree(b, col_c, inner)
	card.add_child(tree)
	# Name on the dialog's name plate above the card: on the frame itself the text ran over the torn edge.
	var col := UI.vbox(4)
	var plate := UI.panel(UI.PANEL_LIGHT, 8)
	UISkin.panel(plate, "dialog_name_plate", 6)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var name := UI.heading(String(br.get("name", b)), 19, col_c.lightened(0.35))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(name)
	col.add_child(plate)
	col.add_child(card)
	return col


## The tree inside `area`: branch icon, lead-in line, links and the seven nodes at the artist's positions.
func _tree(b: String, col_c: Color, area: Rect2) -> Control:
	var h := Game.hero
	var size: Array = _layout.get("size", [220, 483])
	var nodes: Dictionary = _layout.get("nodes", {})
	var icon_s := clampf(area.size.x * 0.3, 40.0, ICON_SIZE)
	var top := icon_s + 4.0
	_scale = minf((area.size.y - top - 6.0) / float(size[1]), (area.size.x - 8.0) / float(size[0]))
	var c := Control.new()
	c.position = area.position
	c.size = area.size
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var ox := (area.size.x - float(size[0]) * _scale) / 2.0
	var at := func(slot: String) -> Vector2:
		var p: Array = nodes.get(slot, [0, 0, 0])
		return Vector2(ox + float(p[0]) * _scale, top + float(p[1]) * _scale - 8.0 * _scale)
	# Links under the nodes: taken ones in the branch colour.
	var links := Control.new()
	links.mouse_filter = Control.MOUSE_FILTER_IGNORE
	links.size = area.size
	c.add_child(links)
	var segs: Array = []
	segs.append([Vector2(at.call("top").x, icon_s), at.call("top"), true])
	for l: Array in GameData.dict("paths").get("links", []):
		segs.append([at.call(String(l[0])), at.call(String(l[1])), h.has_perk(b, String(l[0])) and h.has_perk(b, String(l[1]))])
	# Taken nodes get a brass ring so they read apart from the ones still to buy.
	var rings: Array = []
	for slot: String in GameData.dict("paths").get("slots", []):
		if h.has_perk(b, slot):
			var big := 1.12 if slot in ["evo", "queen"] else 1.0
			rings.append([at.call(slot), (float((nodes.get(slot, [0, 0, 20]) as Array)[2]) + 6.0) * _scale * big])
	links.draw.connect(func() -> void:
		for s: Array in segs:
			var col := col_c.lightened(0.3) if bool(s[2]) else LINE_C
			links.draw_line(s[0], s[1], col, 2.0 if bool(s[2]) else 1.4, true)
		for rg: Array in rings:
			links.draw_arc(rg[0], rg[1], 0.0, TAU, 40, UI.ACCENT, 2.0, true))
	# Branch icon at the start of the path.
	var icon := UISkin.icon("branch_" + b, icon_s)
	if icon != null:
		icon.position = Vector2(at.call("top").x - icon_s / 2.0, 0)
		icon.size = Vector2(icon_s, icon_s)
		c.add_child(icon)
	for slot: String in GameData.dict("paths").get("slots", []):
		c.add_child(_node(b, slot, at.call(slot), float((nodes.get(slot, [0, 0, 20]) as Array)[2])))
	return c


func _node(b: String, slot: String, p: Vector2, r: float) -> Control:
	var h := Game.hero
	var state := h.node_state(b, slot)
	var affordable := h.can_take(b, slot)
	var tex_state := "open" if state == "taken" or state == "open" else "locked"
	var btn := TextureButton.new()
	btn.texture_normal = UISkin.tex("paths/nodes/%s_%s_%s" % [b, slot, tex_state])
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	var d := (r + 4.0) * 2.0 * _scale * (1.12 if slot in ["evo", "queen"] else 1.0)
	btn.size = Vector2(d, d)
	btn.position = p - btn.size / 2.0
	btn.pivot_offset = btn.size / 2.0
	match state:
		"taken":
			btn.modulate = Color.WHITE
		"open":
			btn.modulate = Color.WHITE if affordable else Color(0.62, 0.6, 0.56)
		"locked":
			btn.modulate = Color(0.85, 0.85, 0.85)
		"closed":
			btn.modulate = Color(0.4, 0.38, 0.36, 0.75)
	if affordable:
		var tw := btn.create_tween().set_loops()
		tw.tween_property(btn, "scale", Vector2.ONE * 1.1, 0.55).set_trans(Tween.TRANS_SINE)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE)
	btn.mouse_entered.connect(_describe.bind(b, slot))
	btn.mouse_exited.connect(_hint)
	btn.pressed.connect(_on_node.bind(b, slot))
	return btn


func _describe(b: String, slot: String) -> void:
	var h := Game.hero
	var node := GameData.path_node(b, slot)
	var state := h.node_state(b, slot)
	var what: String = {"taken": "взято", "open": "можно взять" if h.can_take(b, slot) else "нужно очко",
		"locked": "сначала узел выше", "closed": "закрыто: эволюция уже выбрана в другой ветке"}[state]
	_info_title.text = "%s · %s" % [node.get("name", slot), what]
	var txt := String(node.get("text", ""))
	if slot == "evo" and state != "taken":
		txt += " Эволюция одна на забег."
	_info_text.text = txt


func _on_node(b: String, slot: String) -> void:
	var h := Game.hero
	if not h.take(b, slot):
		UI.shake(_info_title, 5.0, 0.25)
		return
	var node := GameData.path_node(b, slot)
	Game.add_log("Путь: %s." % node.get("name", slot))
	Game.save_run()
	Game.state_changed.emit()
	refresh()
	if slot in ["evo", "queen"]:
		_info_title.text = "Пешка становится фигурой «%s»" % String(h.piece_info().get("name", ""))
		_info_text.text = String(node.get("text", ""))
	else:
		_describe(b, slot)
