class_name DialogOverlay
extends Control
## Dialogs over the map, visual-novel style: art of the speaker (Flyuger, an enemy, or the
## event's own art) on the left, the hero on the right, a full-width text box at the bottom
## in front of them, the name plate over its left edge, choices in a centred column above it.
## Art: assets/portraits/{id}_{expr}.png, placeholder silhouettes until the artist's files
## arrive. A decryption dialog asks the map to roll the 3D d20 next to the pawn (die_roll)
## and shows the number when it lands. Feeds choices back to Game.
##
## Input (Ren'Py-like): left click anywhere but a choice, Space, Enter or wheel down = show
## the page at once while it types, else the next page; wheel up = previous page; Esc or
## «Пропустить» = jump to the choices; 1..9 pick a choice. A lone choice without an action
## («Дальше») is not a button: the same click goes on.

signal closed
signal die_roll(value: int)
## Every page as it starts (cutscenes hang camera and light cues on it).
signal page_shown(page: Dictionary)

var _dim: ColorRect
## Over the debate screen: closing never pulls the map's queued dialogs.
var standalone: bool = false


func _ready() -> void:
	UI.fill_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.3)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill_rect(_dim)
	add_child(_dim)
	visible = false


const MARGIN := 24.0
const BOX_H := 176.0
const PORTRAIT := Vector2(340, 480)
## How much of the arts' feet the text box covers.
const PORTRAIT_UNDER := 110.0
const CHOICE_W := Vector2(420, 640)
## Choices ignore clicks and keys this long after they appear (a fast double click that
## finished the text must not pick one).
const CHOICE_GUARD_MS := 250
## Characters per second at "Обычно": speakers talk at reading pace, event text prints faster.
const CPS_SPEAKER := 40.0
const CPS_EVENT := 110.0

var _talk: Control
var _box: PanelContainer
var _plate: PanelContainer
var _portrait: Portrait
var _hero_portrait: Portrait
var _talk_text: Label
var _talk_name: Label
var _talk_choices: VBoxContainer
var _pages: Array = []
var _page := 0
var _talk_d: Dictionary = {}
var _type_tw: Tween
## Typewriter progress: characters shown and where the last voice blip sounded.
const BLIP_EVERY := 3
var _typed := 0
var _last_blip := 0
var _skip: Button
var _corner: HBoxContainer
var _result: HBoxContainer
var _result_tw: Tween
var _next: Control
## Choices of the last page; _auto is the lone action-less one taken by a click.
var _choices: Array = []
var _auto: Dictionary = {}
var _choices_at := -1
## Decryptions show the book card (BookCard) in the middle instead of arts and the text box.
var _card: BookCard
var _card_mode := false


func _build_talk() -> void:
	_talk = Control.new()
	UI.fill_rect(_talk)
	_talk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_talk)
	_portrait = _make_portrait(false)
	_hero_portrait = _make_portrait(true)
	_card = BookCard.new()
	_card.visible = false
	_talk.add_child(_card)
	# Everything but the buttons lets clicks through to the overlay (it advances the text).
	_box = UI.panel(UI.PANEL_LIGHT, 24, LibraryTheme.BRASS)
	_box.name = "Box"
	UISkin.panel(_box, "dialog_box", 24)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk.add_child(_box)
	_talk_text = UI.label("", 22)
	_talk_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_talk_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_talk_text.size_flags_horizontal = Control.SIZE_FILL
	_talk_text.size_flags_vertical = Control.SIZE_FILL
	_talk_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_talk_text)
	_talk_text.add_theme_color_override("font_color", UISkin.ink("dialog_box", UI.INK))
	_plate = UI.panel(UI.PANEL_LIGHT, 8, LibraryTheme.BRASS)
	UISkin.panel(_plate, "dialog_name_plate", 8)
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk_name = UI.heading("", 26)
	_talk_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_pad := MarginContainer.new()
	name_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_pad.add_theme_constant_override("margin_left", 10)
	name_pad.add_theme_constant_override("margin_right", 10)
	name_pad.add_child(_talk_name)
	_plate.add_child(name_pad)
	_talk.add_child(_plate)
	# Top-right corner over the box: decryption number and tag, then «Пропустить».
	_corner = UI.hbox(12)
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk.add_child(_corner)
	_result = UI.hbox(10)
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner.add_child(_result)
	_skip = UI.ghost(UI.button("Пропустить (Esc)", _skip_talk, 14))
	_skip.size_flags_vertical = Control.SIZE_SHRINK_END
	_corner.add_child(_skip)
	_card.info.minimum_size_changed.connect(_layout_talk, CONNECT_DEFERRED)
	# «Дальше» mark in the box's bottom-right corner when a click goes on.
	_next = UISkin.icon("dialog_next", 24)
	if _next == null:
		_next = UI.label("▾", 22, UI.ACCENT)
	_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.visible = false
	_talk.add_child(_next)
	_talk_choices = UI.vbox(8)
	_talk_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk.add_child(_talk_choices)
	_talk.resized.connect(_layout_talk)
	# Containers never shrink by themselves: refit when content changes (deferred, cleared
	# children leave the tree at the end of the frame).
	for c: Control in [_box, _plate, _corner, _talk_choices]:
		c.minimum_size_changed.connect(_layout_talk, CONNECT_DEFERRED)
	_layout_talk()


func _make_portrait(hero: bool) -> Portrait:
	var p := Portrait.new()
	p.size = PORTRAIT
	p.flip = hero
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_talk.add_child(p)
	return p


## Box along the bottom (grows upward with long text), arts behind its top edge, name plate
## over its left end, corner row over its right end, choices centred above it.
func _layout_talk() -> void:
	if _talk == null:
		return
	if _card_mode:
		_layout_card()
		return
	var w := _talk.size.x
	var h := _talk.size.y
	var bw := maxf(400.0, w - 2.0 * MARGIN)
	_box.custom_minimum_size = Vector2(bw, BOX_H)
	_box.size = Vector2(bw, 0)
	_box.position = Vector2((w - bw) / 2.0, h - MARGIN - _box.size.y)
	var top := _box.position.y
	_portrait.position = Vector2(MARGIN, top + PORTRAIT_UNDER - PORTRAIT.y)
	_hero_portrait.position = Vector2(w - MARGIN - PORTRAIT.x, top + PORTRAIT_UNDER - PORTRAIT.y)
	_plate.size = Vector2.ZERO
	_plate.position = Vector2(_box.position.x + 36, top - _plate.size.y + 12)
	_corner.size = Vector2.ZERO
	_corner.position = Vector2(_box.position.x + bw - 36 - _corner.size.x, top - _corner.size.y - 6)
	_next.size = _next.get_combined_minimum_size()
	_next.position = Vector2(_box.position.x + bw - 28 - _next.size.x, h - MARGIN - 18 - _next.size.y)
	var cw := clampf(w - 2.0 * (MARGIN + PORTRAIT.x) - 40.0, CHOICE_W.x, CHOICE_W.y)
	_talk_choices.custom_minimum_size = Vector2(cw, 0)
	_talk_choices.size = Vector2(cw, 0)
	_talk_choices.position = Vector2((w - cw) / 2.0, top - 28 - _talk_choices.size.y)


func _show_talk(d: Dictionary) -> void:
	if _talk == null:
		_build_talk()
	_talk.visible = true
	_talk_d = d
	_card_mode = d.has("book") and BookCard.available()
	_card.visible = _card_mode
	for c: Control in [_box, _plate, _portrait, _hero_portrait]:
		c.visible = not _card_mode
	# "art": "none" = no arts, "listen" = only the hero's art (dimmed), "hero" = the hero speaks (lit).
	var art := String(d.get("art", "both"))
	_portrait.visible = _portrait.visible and art == "both"
	_hero_portrait.visible = _hero_portrait.visible and art != "none"
	if _card_mode:
		_card.show_book(d["book"])
	_pages = d.get("pages", [])
	if _pages.is_empty():
		_pages = [{"text": String(d.get("text", "")), "expr": String(d.get("expr", "neutral"))}]
	_page = 0
	_skip.visible = _pages.size() > 1
	var sp := String(d.get("speaker", ""))
	_talk_name.text = String(d.get("title", Portrait.NAMES.get(sp, "")))
	_plate.visible = _talk_name.text != "" and not _card_mode
	_dim.color = Color(0, 0, 0, 0.3 if sp != "" else 0.18)
	_portrait.set_face(sp if sp != "" else String(d.get("portrait", "narrator")), String(_pages[0].get("expr", "neutral")))
	_hero_portrait.set_face("hero_" + (Game.hero.piece if Game.hero != null else "pawn"), String(d.get("hero_expr", "neutral")))
	_show_result(d)
	_layout_talk()
	if _card_mode:
		UI.pop_in(_card, 0.2)
		_show_page(true)
		return
	# Both arts slide in from their edges; the listener (hero) stays a little dimmer.
	var tw := create_tween().set_parallel()
	for pp: Portrait in [_portrait, _hero_portrait]:
		var from := pp.position
		pp.position = from + Vector2(-24 if pp == _portrait else 24, 0)
		pp.modulate = Color(1, 1, 1, 0)
		tw.tween_property(pp, "position", from, 0.15)
		var lit := pp == _portrait or art == "hero"
		tw.tween_property(pp, "modulate", Color(1, 1, 1, 1) if lit else Color(0.65, 0.65, 0.65, 1), 0.15)
	_show_page()


## Card in the middle, never stretched (the artist's frame is drawn around the window): text
## under the window, the d20 result in the window's corner, choices under the text when they
## fit the parchment, else in a column to the right of the card (full Shelf: replace choices).
func _layout_card() -> void:
	var w := _talk.size.x
	var h := _talk.size.y
	var cs := _card.size
	var inside_w := _card.text_width()
	_talk_choices.custom_minimum_size = Vector2(inside_w, 0)
	_talk_choices.size = Vector2(inside_w, 0)
	var ch := _talk_choices.get_combined_minimum_size().y
	var room := _card.room_below()
	var side := ch > room
	var col_w := CHOICE_W.x
	if side:
		_talk_choices.custom_minimum_size = Vector2(col_w, 0)
		_talk_choices.size = Vector2(col_w, 0)
		ch = _talk_choices.get_combined_minimum_size().y
	var total_w := cs.x + (24.0 + col_w if side else 0.0)
	_card.position = Vector2((w - total_w) / 2.0, maxf(MARGIN, (h - cs.y) / 2.0))
	if side:
		_talk_choices.position = Vector2(_card.position.x + cs.x + 24.0, maxf(MARGIN, (h - ch) / 2.0))
	else:
		_talk_choices.position = Vector2(_card.position.x + (cs.x - inside_w) / 2.0, _card.position.y + _card.text_top() + _card.info.get_combined_minimum_size().y + 12.0)
	_corner.size = Vector2.ZERO
	# Result in the window's bottom-right corner, light on the black.
	var win_end := _card.position + BookCard.WIN.end * BookCard.SCALE
	_corner.position = win_end - _corner.size - Vector2(14, 8)


## Decryption: the map rolls the 3D die beside the pawn; number and tag appear on landing.
func _show_result(d: Dictionary) -> void:
	# The previous roll's tween may still be waiting for the die: kill it before its label is freed.
	if _result_tw != null and _result_tw.is_valid():
		_result_tw.kill()
	UI.clear(_result)
	if not d.has("die"):
		return
	var tag_c := Color(String(d.get("tag_color", "e8d9a0")))
	var num := UI.heading(str(int(d["die"])), 40, tag_c)
	_result.add_child(num)
	var tag := UI.label(String(d.get("tag", "")), 18, tag_c)
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_result.add_child(tag)
	_result.modulate.a = 0.0
	die_roll.emit(int(d["die"]))
	_result_tw = _result.create_tween()
	_result_tw.tween_interval(Die3D.DURATION)
	_result_tw.tween_property(_result, "modulate:a", 1.0, 0.12)
	_result_tw.tween_callback(func() -> void:
		if is_instance_valid(num):
			UI.pulse(num, 1.3, 0.4))


## Text speed multiplier from Settings (0 = whole page at once). Settings is an autoload,
## looked up by path so the overlay also works where autoloads are absent.
func _speed() -> float:
	var s := get_node_or_null("/root/Settings")
	return 1.0 if s == null else float(s.call("text_speed_mult"))


func _show_page(instant: bool = false) -> void:
	_clear_choices()
	var pg: Dictionary = _pages[_page]
	_portrait.set_face(_portrait.id, String(pg.get("expr", "neutral")))
	_hero_portrait.set_face(_hero_portrait.id, String(pg.get("hero_expr", _talk_d.get("hero_expr", "neutral"))))
	page_shown.emit(pg)
	_talk_text.text = String(pg.get("text", ""))
	_talk_text.visible_ratio = 0.0
	_next.visible = false
	if _type_tw != null:
		_type_tw.kill()
	Sfx.stop_voice()
	var mult := _speed()
	if instant or mult <= 0.0:
		_finish_page()
		return
	Sfx.voice(String(_talk_d.get("speaker", "")), String(pg.get("expr", "neutral")))
	_typed = 0
	_last_blip = -BLIP_EVERY
	_type_tw = create_tween()
	var cps := (CPS_SPEAKER if _talk_d.has("speaker") else CPS_EVENT) * mult
	var n := _talk_text.text.length()
	_type_tw.tween_method(_type_to, 0.0, float(n), n / cps)
	_type_tw.tween_callback(_page_done)


## Typewriter step: reveals up to v characters and blips on letters, one blip per
## BLIP_EVERY of them (fast event text blips half as often), never on spaces or punctuation.
func _type_to(v: float) -> void:
	var text := _talk_text.text
	var n := mini(int(v), text.length())
	if n <= _typed:
		return
	_typed = n
	_talk_text.visible_ratio = float(n) / maxf(1.0, float(text.length()))
	var every := BLIP_EVERY if _talk_d.has("speaker") else BLIP_EVERY * 2
	var ch := text.unicode_at(n - 1)
	if n - _last_blip >= every and TextServerManager.get_primary_interface().is_valid_letter(ch):
		_last_blip = n
		Sfx.blip()


func _typing() -> bool:
	return _type_tw != null and _type_tw.is_running()


## Shows the whole page at once (click while typing).
func _finish_page() -> void:
	if _type_tw != null:
		_type_tw.kill()
	Sfx.stop_voice()
	_talk_text.visible_ratio = 1.0
	_page_done()


func _page_done() -> void:
	if _page == _pages.size() - 1:
		_show_talk_choices()
	else:
		_show_next()


func _show_next() -> void:
	_next.visible = true
	_layout_talk()
	UI.pulse(_next, 1.25, 0.5)


func _clear_choices() -> void:
	UI.clear(_talk_choices)
	_choices = []
	_auto = {}
	_choices_at = -1


func _show_talk_choices() -> void:
	_clear_choices()
	_choices_at = Time.get_ticks_msec()
	_choices = _talk_d.get("choices", [])
	if _choices.is_empty():
		_choices = [{"text": "Дальше"}]
	if _choices.size() == 1 and not _choices[0].has("action") and not _choices[0].has("disabled"):
		_auto = _choices[0]
		_show_next()
		return
	for i in _choices.size():
		var ch: Dictionary = _choices[i]
		var label := String(ch.get("text", "…"))
		if ch.has("disabled"):
			label += "  (%s)" % ch["disabled"]
		var num := ("%d.  " % (i + 1)) if i < 9 else ""
		var b := UI.button(num + label, _pick.bind(i), 17)
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = ch.has("disabled")
		UISkin.button(b, "dialog_choice_btn")
		if _choices.size() == 1 or ch.has("action") and String(ch["action"]) in ["boss", "fight", "squad", "finale", "next_wing", "take_book"]:
			UI.primary(b)
		_talk_choices.add_child(b)
		UI.fade_in(b, 0.18, 0.04 * i)
	_layout_talk()


func _choices_ready() -> bool:
	return _choices_at >= 0 and Time.get_ticks_msec() - _choices_at >= CHOICE_GUARD_MS


## Choice i from a button or a number key; ignored right after the choices appear.
func _pick(i: int) -> void:
	if not _choices_ready() or i < 0 or i >= _choices.size() or _auto.size() > 0:
		return
	var ch: Dictionary = _choices[i]
	if ch.has("disabled"):
		return
	_on_choice(ch)


## Click / Space / Enter / wheel down: finish the typing, else next page, else go on past a
## lone «Дальше». Real choices are never taken by it.
func _advance_talk() -> void:
	if _typing():
		_finish_page()
		return
	if _page < _pages.size() - 1:
		_page += 1
		_show_page()
		return
	if not _auto.is_empty() and _choices_ready():
		_on_choice(_auto)


## Wheel up: the previous page, shown whole.
func _back_talk() -> void:
	if _page > 0:
		_page -= 1
		_show_page(true)


func _skip_talk() -> void:
	_page = _pages.size() - 1
	_show_page(true)


func _gui_input(event: InputEvent) -> void:
	if _talk == null or not _talk.visible:
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	match mb.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_WHEEL_DOWN:
			_advance_talk()
		MOUSE_BUTTON_WHEEL_UP:
			_back_talk()
		_:
			return
	accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or _talk == null or not _talk.visible or not event.pressed:
		return
	var k := (event as InputEventKey).keycode
	if (event as InputEventKey).echo:
		return
	if k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		# With a single real choice (e.g. «В бой») confirming picks it, like a default button.
		if not _typing() and _page == _pages.size() - 1 and _auto.is_empty() and _choices.size() == 1:
			_pick(0)
		else:
			_advance_talk()
	elif k == KEY_ESCAPE:
		_skip_talk()
	elif k >= KEY_1 and k <= KEY_9:
		_pick(k - KEY_1)
	elif k >= KEY_KP_1 and k <= KEY_KP_9:
		_pick(k - KEY_KP_1)
	else:
		return
	get_viewport().set_input_as_handled()


func show_dialog(d: Dictionary) -> void:
	_show_talk(d)
	_reveal()


var _fade_tw: Tween


func _reveal() -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
		modulate.a = 1.0
	var was_visible := visible
	visible = true
	if not was_visible:
		UI.fade_in(_dim, 0.25)


func _on_choice(ch: Dictionary) -> void:
	_clear_choices()
	var next := Game.choose(ch)
	if not is_inside_tree():
		return
	if not next.is_empty():
		show_dialog(next)
		return
	if not standalone and not Game.queued_dialogs.is_empty():
		show_dialog(Game.queued_dialogs.pop_front())
		return
	var tw := create_tween()
	_fade_tw = tw
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	Sfx.stop_voice()
	tw.tween_callback(func() -> void:
		visible = false
		modulate.a = 1.0
		closed.emit())
