extends Control
## Debate screen (v5): the 3D arena fills the screen, UI sits on the edges.
## Top: fighter headers with statuses and the turn. Above the enemy's head: its next intent (icon + number)
## and the next turn small. Bottom left: three main buttons (Меч, Щит, Огонь = Жертва); Меч and Щит open a
## fan of sub-actions with live ranges (keys 1-5, 6 = Жертва, Esc closes). Bottom right: the Shelf.
## The Flyuger's wind widget only in the tutorial. The full log is hidden (L).

const INTENT_COLORS := {
	"attack": Color(0.92, 0.45, 0.38), "heavy": Color(1.0, 0.3, 0.25), "shield": Color(0.5, 0.75, 1.0),
	"purge": Color(1.0, 0.55, 0.2), "reshuffle": Color(0.75, 0.55, 1.0), "windup": Color(0.75, 0.7, 0.6),
	"game": Color(0.95, 0.78, 0.4), "heal": Color(0.55, 0.85, 0.5), "muddle": Color(0.55, 0.7, 0.85),
	"mute": Color(0.85, 0.3, 0.3), "unknown": Color(0.6, 0.56, 0.48),
}
const INTENT_ICONS := {
	"attack": "⚔", "heavy": "⚒", "shield": "⛉", "purge": "✹", "reshuffle": "⇄", "windup": "◔",
	"game": "✦", "heal": "♥", "muddle": "≈", "mute": "⊘", "unknown": "?",
}

const BOOK_SKINS: Array[String] = ["battle_book_noise", "battle_book_common", "battle_book_strong", "battle_book_rare"]

const STUN_C := Color(0.75, 0.62, 1.0)
const IRRITATE_C := Color(1.0, 0.58, 0.28)

var deb: Debate
var arena: Arena3D
var hero_head: VBoxContainer
var enemy_head: VBoxContainer
var turn_label: Label
var last_label: Label
var intent_box: VBoxContainer
var die_label: Label
var die_box: VBoxContainer
var tier_label: Label
var shelf: ShelfHud
## Bottom-left layer holding the three slot buttons (artist's sword / shield / flame sprites).
var main_col: Control
var extra_box: VBoxContainer
## "" | "sword" | "shield" | "fire": which group fills the three slots.
var _fan := ""
const MAIN_W := 210
const MAIN_H := 64
const GROUPS: Array[String] = ["sword", "shield", "fire"]
const GROUP_TITLES := {"sword": "Меч", "shield": "Щит", "fire": "Огонь"}
const GROUP_TIPS := {
	"sword": "Нападение словом: Довод [1], Вопрос [2], Провокация [3].",
	"shield": "Защита: Алиби [4], Переосмысление [5], Дешифровка [6].",
	"fire": "Жертва книг и особые приёмы: Жертва [7], Алгоритм мыслей [8], Ферзь [9].",
}
## Text area inside each sprite, fractions of its size [left, top, right, bottom].
const SLOT_TEXT := {"sword": [0.24, 0.12, 0.04, 0.12], "shield": [0.1, 0.18, 0.12, 0.08], "fire": [0.08, 0.3, 0.08, 0.06]}
const SLOT_INK := Color("#2e2014")
## Keys 1..8 in the order of the fans: Меч 1-3, Щит 4-6, Огонь 7-8.
const HOTKEYS := ["argument", "question", "provoke", "alibi", "rethink", "decrypt", "sacrifice", "algorithm", "queen"]
## Hero statuses: glyph, colour (same as the rings over the piece), what it does.
const HERO_STATUS := {
	"muddle": ["≈", Color(0.55, 0.7, 0.85), "Смятение: −3 к броскам d20. Снимает Дешифровка [6]."],
	"mute": ["⊘", Color(0.85, 0.3, 0.3), "Немота: сильнейшая книга Довода/Алиби молчит. Снимает Дешифровка [6]."],
	"blind": ["◌", Color(0.6, 0.55, 0.7), "Слепота: видно только следующее намерение врага. Снимает Дешифровка [6]."],
}
var log_panel: PanelContainer
var log_box: RichTextLabel
var tut_box: PanelContainer
var tut_portrait: Portrait
var tut_label: Label
var result_box: VBoxContainer
var flash_rect: ColorRect
var _log_shown := 0
var _ev_shown := 0
var _rolls_shown := 0
var _choosing_sacrifice := false
var _prev_clarity := {}
var _over_played := false
var _intent_key := ""
var _tut_key := ""
var _chip_seen := {}


func _ready() -> void:
	UI.fill_rect(self)
	if not Game.active or Game.pending_debate.is_empty():
		Game.goto(Game.SCENE_MENU)
		return
	Music.play_debate(String(Game.pending_debate["enemy"]), Game.wing)
	Sfx.play("page")
	deb = Game.make_debate()
	_build()
	_build_fight_talk()
	deb.changed.connect(_refresh)
	deb.start()
	_refresh()


func _process(_delta: float) -> void:
	if arena == null or intent_box == null:
		return
	var p := arena.head_screen("enemy", 0.5)
	intent_box.position = p - Vector2(intent_box.size.x / 2.0, intent_box.size.y)
	# Never under the enemy's header (the 3/4 camera puts the head close to the top edge).
	intent_box.position.y = maxf(intent_box.position.y, enemy_head.position.y + enemy_head.size.y + 8.0)
	# The number and tier sit just above the 3D die once it has landed.
	if arena.die != null and arena.die.visible and not arena.die.rolling():
		var d := arena.screen_of(arena.die.global_position + Vector3(0, 0.3, 0))
		die_box.size = Vector2(die_box.size.x, die_box.get_combined_minimum_size().y)
		die_box.position = d - Vector2(die_box.size.x / 2.0, die_box.size.y)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or (event as InputEventKey).echo:
		return
	if talk != null and talk.visible:
		return
	var k := (event as InputEventKey).keycode
	if k == KEY_L:
		log_panel.visible = not log_panel.visible
	elif k == KEY_ESCAPE:
		if _choosing_sacrifice:
			_on_sacrifice_back()
		elif _fan != "":
			_fan = ""
			_refresh()
	elif k >= KEY_1 and k <= KEY_9:
		var a: String = HOTKEYS[k - KEY_1]
		if a == "queen":
			if _available(a) and _enabled(a):
				_on_queen()
		elif a == "sacrifice":
			if not deb.is_locked("sacrifice") and deb.can_sacrifice() and not _choosing_sacrifice:
				_on_sacrifice_open()
		elif _available(a) and _enabled(a):
			_on_act(a)


# --- build --------------------------------------------------------------------

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	UI.fill_rect(bg)
	add_child(bg)
	arena = Arena3D.new()
	UI.fill_rect(arena)
	add_child(arena)
	arena.setup(Game.hero.piece, Game.hero.color(), String(Game.pending_debate["enemy"]), Game.wing, deb.boss, deb.finale)

	# Bottom gradient so the panel reads over the arena.
	var grad := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.05, 0.04, 0.03, 0.0), Color(0.05, 0.04, 0.03, 0.92)])
	gt.gradient = g
	grad.texture = gt
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grad.anchor_left = 0
	grad.anchor_right = 1
	grad.anchor_top = 1
	grad.anchor_bottom = 1
	grad.offset_top = -190
	add_child(grad)

	# Top: hero header | turn + last action | enemy header.
	var top := UI.hbox(16)
	top.anchor_right = 1
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 12
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	hero_head = _header_box()
	top.add_child(hero_head)
	var mid := UI.vbox(2)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(mid)
	turn_label = _outlined(UI.heading("", 18, UI.DIM))
	turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(turn_label)
	# The action line is gone (user: text in battle looks like ads); it lives in the log (L).
	last_label = _outlined(UI.label("", 15, UI.INK))
	last_label.visible = false
	mid.add_child(last_label)
	enemy_head = _header_box()
	top.add_child(enemy_head)

	# Intent billboard (positioned over the enemy's head every frame).
	intent_box = UI.vbox(2)
	intent_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(intent_box)

	# The d20: above the action buttons.
	var dv := UI.vbox(0)
	die_box = dv
	dv.anchor_left = 0.5
	dv.anchor_right = 0.5
	dv.anchor_top = 1
	dv.anchor_bottom = 1
	dv.offset_left = -120
	dv.offset_right = 120
	dv.offset_top = -250
	dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dv)
	die_label = _outlined(UI.heading("", 48, UI.ACCENT))
	die_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(die_label)
	tier_label = _outlined(UI.heading("", 18))
	tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(tier_label)

	# Bottom left: three slots (Меч / Щит / Огонь). A click on Меч turns all three slots into
	# swords with its moves, Щит into shields, Огонь into flames; Esc / ПКМ / «Назад» go back.
	main_col = Control.new()
	main_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill_rect(main_col)
	add_child(main_col)
	# Above the slots: the back link, the wind (tutorial only), the result.
	extra_box = UI.vbox(6)
	extra_box.anchor_top = 1
	extra_box.anchor_bottom = 1
	extra_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	extra_box.offset_left = 16
	extra_box.offset_right = 16 + MAIN_W + 120
	extra_box.offset_bottom = _slots_top() - 8
	extra_box.offset_top = extra_box.offset_bottom - 10
	add_child(extra_box)
	# Bottom right: the Shelf with the pawn and the description zone.
	shelf = ShelfHud.new()
	add_child(shelf)
	shelf.book_clicked.connect(func(i: int) -> void:
		if _choosing_sacrifice:
			_on_sacrifice(i))
	result_box = UI.vbox(8)
	result_box.visible = false

	# Flyuger tutorial bubble, above the shelf (right), clear of the slots (left).
	tut_box = UI.panel(UI.PANEL_LIGHT, 10, LibraryTheme.BRASS)
	tut_box.anchor_top = 1
	tut_box.anchor_bottom = 1
	tut_box.anchor_left = 1
	tut_box.anchor_right = 1
	tut_box.offset_left = -16 - 444
	tut_box.offset_top = -ShelfHud.height() - 12 - 90
	tut_box.offset_right = -16
	tut_box.offset_bottom = -ShelfHud.height() - 12
	tut_box.visible = false
	var tip_skin := "battle_tip_box"
	for n: String in ["battle_tip_box", "dialog_box_small", "dialog_box"]:
		if UISkin.panel(tut_box, n, 10):
			tip_skin = n
			break
	add_child(tut_box)
	var th := UI.hbox(10)
	tut_box.add_child(th)
	tut_portrait = Portrait.new()
	tut_portrait.custom_minimum_size = Vector2(84, 84)
	tut_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(tut_portrait)
	if tip_skin != "battle_tip_box" and UISkin.tex(tip_skin) != null:
		tut_portrait.modulate = Color(0.42, 0.3, 0.18)  # the light Flyuger vanishes on parchment: ink-brown
	tut_label = UI.label("", 18)
	tut_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tut_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tut_label.add_theme_color_override("font_color", UISkin.ink(tip_skin, UI.INK))
	th.add_child(tut_label)

	# Hidden log (L).
	log_panel = UI.panel(Color(UI.PANEL, 0.94), 10)
	log_panel.anchor_left = 1
	log_panel.anchor_right = 1
	log_panel.offset_left = -420
	log_panel.offset_right = -16
	log_panel.offset_top = 110
	log_panel.offset_bottom = 460
	log_panel.visible = false
	add_child(log_panel)
	log_box = UI.rich(14)
	log_panel.add_child(log_box)

	flash_rect = ColorRect.new()
	flash_rect.color = Color(1, 0.85, 0.4, 0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill_rect(flash_rect)
	add_child(flash_rect)


func _header_box() -> VBoxContainer:
	var p := UI.vbox(4)
	p.custom_minimum_size = Vector2(300, 0)
	return p


func _outlined(l: Label) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 6)
	return l


# --- refresh ------------------------------------------------------------------

func _refresh() -> void:
	_header(hero_head, deb.hero, false)
	_header(enemy_head, deb.enemy, true)
	turn_label.text = "Ход %d" % deb.turn
	turn_label.tooltip_text = "L — журнал спора"
	turn_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_pull_log()
	if deb.rolls > _rolls_shown:
		_rolls_shown = deb.rolls
		_animate_die(int(deb.last_roll.get("natural", 0)), int(deb.last_roll.get("tier", 0)), deb.last_roll)
	if _ev_shown < deb.events.size():
		var fresh := deb.events.slice(_ev_shown)
		arena.push(fresh)
		for e: Dictionary in fresh:
			if String(e.get("type", "")) == "phase" and deb.boss:
				_phase_talk()
			if String(e.get("side", "")) == "hero" and String(e.get("type", "")) in ["attack", "sacrifice"]:
				_fight_talk(String(e.get("kind", "sacrifice")), int(e.get("tier", -1)), String(e.get("line", "")))
		_ev_shown = deb.events.size()
	if deb.over and not _over_played:
		_over_played = true
		if deb.outcome == "lost":
			_screen_flash(Color(0.5, 0.0, 0.0), 0.5)
	_intent()
	_shelf()
	_actions()
	_tutorial()
	_marks()


## Rings of dots over the pieces (one dot = one turn left), applied after the animations.
func _marks() -> void:
	var hm := deb.hero_statuses()
	if deb.algo_charges > 0:
		hm["algorithm"] = deb.algo_charges
	if deb.double_next:
		hm["double"] = 1
	if deb.line_streak > 0:
		hm["line"] = deb.line_streak
	var em := {}
	if deb.stun_turns > 0:
		em["stun"] = deb.stun_turns
	if deb.irritate_turns > 0:
		em["irritate"] = deb.irritate_turns
	arena.set_marks(hm, em, deb.hero.shield > 0, deb.enemy.shield > 0)


func _header(box: VBoxContainer, c: Combatant, right: bool) -> void:
	UI.clear(box)
	var name_c := c.color.lightened(0.3) if c.color.get_luminance() < 0.35 else c.color
	var head := _outlined(UI.heading("%s  %s" % [c.glyph, c.name], 20, name_c))
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	if right:
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(head)
	var key := "hero" if c.is_hero else "enemy"
	box.add_child(UI.stat_bar("Ясность", c.clarity, c.max_clarity, Color(0.38, 0.68, 0.9) if not right else Color(0.85, 0.42, 0.33),
		int(_prev_clarity.get(key, c.clarity)), 0, "battle_hp_fill_" + key))
	_prev_clarity[key] = c.clarity
	var chips := UI.flow(4)
	if right:
		chips.alignment = FlowContainer.ALIGNMENT_END
	box.add_child(chips)
	if c.shield > 0:
		chips.add_child(UI.chip("Щит %d" % c.shield, INTENT_COLORS["shield"], "Щит: поглощает урон до конца следующего хода.", "status_shield"))
	# Every status reads the same way: glyph, name, turns left ("2 х."). The same colour rings
	# over the piece show one dot per turn left.
	if c.is_hero:
		for id: String in deb.hero_statuses():
			var hs: Array = HERO_STATUS[id]
			chips.add_child(_status_chip(hs[0], Debate.HERO_STATUS_NAMES[id], int(deb.hero_statuses()[id]), hs[1], hs[2], "status_" + id))
		if deb.algo_charges > 0:
			chips.add_child(_status_chip("⚙", "Алгоритм", deb.algo_charges, Color(1.0, 0.8, 0.3),
				"Алгоритм мыслей: следующие Доводы ×%s. Число — сколько Доводов осталось." % Books.fmt(float(GameData.balance("algo_mult", 1.5))), "status_algorithm", "Д."))
		if deb.line_streak > 0:
			chips.add_child(_status_chip("♖", "Линия", deb.line_streak, Color(0.45, 0.62, 1.0),
				"Прямая линия (Ладья): Доводы подряд. Следующий Довод ×%s.
Любой другой приём прерывает серию." % Books.fmt(deb.line_mult()), "status_line", "Д."))
		if deb.queen_armed:
			chips.add_child(UI.chip("Ферзь: ещё ход", UI.ACCENT, "Ферзь: враг не ответит на следующий приём, вы походите ещё раз."))
		if deb.double_next:
			chips.add_child(UI.chip("Жертва ×2", UI.ACCENT, "Жертва: следующее действие ×2.\nВопрос и Провокация: ярус d20 на ступень выше.", "status_double"))
		if deb.advantage() and not deb.over:
			chips.add_child(UI.chip(_st("⚄", "2d20", "status_advantage"), Color(0.6, 0.9, 0.6), "Преимущество: следующий Довод бросает 2d20 и берёт лучший.", "status_advantage"))
	else:
		if deb.stun_turns > 0:
			chips.add_child(_status_chip("?", "Ступор", deb.stun_turns, STUN_C, "Ступор: враг пропускает свои ходы, его цикл не сдвигается.\nДовод против него бросает 2d20.", "status_stun"))
		if deb.irritate_turns > 0:
			chips.add_child(_status_chip("✺", "Раздражение", deb.irritate_turns, IRRITATE_C, "Раздражение: −%d Ясности в начале каждого хода врага.\nЕсли он не пробьёт Алиби, Рикошет ×2." % deb.irritate_tick(), "status_irritate"))
		if c.boss and c.phase >= 2:
			chips.add_child(UI.chip("Фаза II", UI.DANGER, "Хранитель перешёл ко второй программе."))


## "? Ступор 2 х." chip: the count pulses when it changes.
func _status_chip(glyph: String, name: String, turns: int, col: Color, tip: String, icon_name: String, unit: String = "х.") -> Control:
	var ch := UI.chip(_st(glyph, "%s %d %s" % [name, turns, unit], icon_name), col, tip, icon_name)
	var key := name + str(turns)
	if not _chip_seen.has(key):
		_chip_seen[key] = true
		UI.pulse(ch, 1.25, 0.4)
	return ch


## Status text: with the artist's icon the glyph is dropped (the icon replaces it).
func _st(glyph: String, text: String, icon_name: String) -> String:
	return text  # no glyphs in battle (user, 2026-12-04)


func _pull_log() -> void:
	var last := ""
	while _log_shown < deb.log.size():
		var e: Dictionary = deb.log[_log_shown]
		_log_shown += 1
		var tier := int(e.get("tier", -1))
		var txt := String(e["text"])
		match String(e["side"]):
			"hero":
				log_box.append_text(UI.colored("▶ " + txt, Rules.TIER_COLORS[tier] if tier >= 0 else UI.INK) + "\n")
				last = "▶ " + txt.get_slice("\n", 0)
			"enemy":
				log_box.append_text(UI.colored("◀ " + txt, UI.DANGER.lightened(0.2)) + "\n")
				last += ("   " if last != "" else "") + "◀ " + txt.get_slice("\n", 0)
			_:
				log_box.append_text(UI.colored("   " + txt, UI.DIM) + "\n")
	if last != "":
		last_label.text = last
		UI.fade_in(last_label, 0.25)


# --- intent ---------------------------------------------------------------------

func _intent_chip(it: Dictionary, big: bool) -> Control:
	var t := String(it.get("t", "attack"))
	var c: Color = INTENT_COLORS.get(t, UI.INK)
	var ic := UISkin.icon("intent_" + t, 48.0 if big else 26.0)
	var s: String = INTENT_ICONS.get(t, "?") if ic == null else ""
	if t not in ["windup", "game", "unknown"]:
		s += ("" if s == "" else " ") + "%d" % deb.intent_value(it)
		if int(it.get("hits", 1)) > 1:
			s += "×%d" % int(it["hits"])
	if t == "windup":
		s += ("" if s == "" else " ") + "Замах"
	elif t == "game":
		s += ("" if s == "" else " ") + "Игра"
	var l := _outlined(UI.heading(s, 34 if big else 18, c))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_constant_override("outline_size", 10 if big else 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.tooltip_text = "%s\n%s" % [Debate.intent_text(it, deb.intent_value(it)), Debate.intent_hint(it)]
	if not big:
		l.modulate.a = 0.7
	if ic == null:
		return l
	# Artist icon before the number; the row carries the tooltip.
	var row := UI.hbox(4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = l.tooltip_text
	ic.tooltip_text = l.tooltip_text
	ic.modulate.a = l.modulate.a
	row.add_child(ic)
	row.add_child(l)
	return row


func _intent() -> void:
	var queue := deb.intent_queue(1) if not deb.over else []
	var key := str(queue) + str(deb.enemy_turns) + str(deb.stun_turns)
	if key == _intent_key:
		return
	_intent_key = key
	UI.clear(intent_box)
	if queue.is_empty():
		return
	var now := UI.hbox(10)
	now.alignment = BoxContainer.ALIGNMENT_CENTER
	intent_box.add_child(now)
	for it: Dictionary in queue[0]:
		now.add_child(_intent_chip(it, true))
	if deb.stun_turns > 0:
		# Stunned: the intent is struck out and will be skipped.
		now.modulate = Color(STUN_C, 0.45)
		var st := _outlined(UI.heading("?", 30, STUN_C))
		st.tooltip_text = "Ступор: этот ход враг пропустит."
		st.mouse_filter = Control.MOUSE_FILTER_PASS
		now.add_child(st)
	# Only this turn's action is shown: no look-ahead (decision of 2026-12-04).
	intent_box.reset_size()
	UI.pulse(now, 1.12, 0.6)


## Damage of the enemy turn that follows the hero's action (attacks only).
func _incoming() -> int:
	var n := 0
	for it: Dictionary in deb.next_intents():
		if String(it.get("t", "")) in ["attack", "heavy", "purge", "reshuffle", "muddle", "mute"]:
			n += deb.intent_value(it) * int(it.get("hits", 1))
	return n


# --- shelf and actions ----------------------------------------------------------

func _shelf() -> void:
	shelf.sync(deb.hero.clarity, deb.hero.max_clarity, deb.hero.books, _choosing_sacrifice)


## Short effect of a book for a 62 px card: "+2 ⚔", "+4 ⛉", "↩×1", "шум".
func _book_short(inst: Dictionary) -> String:
	if Books.is_junk(inst):
		return "шум"
	var v := Books.value(inst)
	match Books.kind(inst):
		"arg":
			return "+%s ⚔" % Books.fmt(v)
		"alibi":
			return "+%s ⛉" % Books.fmt(v)
		"ricochet":
			return "↩%s%%" % Books.fmt(v * 100.0)
		"opener":
			return "+%s ⚔¹" % Books.fmt(v)
		"maxhp":
			return "+%s ♥" % Books.fmt(v)
		"ash":
			return "✹+%s" % Books.fmt(v)
		"desperate":
			return "+%s d20" % Books.fmt(v)
	return Books.fmt(v)


func _actions() -> void:
	# The slot buttons are rebuilt on every refresh: a description one of them put up would stay stale.
	shelf.clear_under(main_col)
	UI.clear(main_col)
	UI.clear(extra_box)
	if deb.over:
		_fan = ""
		_result()
		return
	if _choosing_sacrifice:
		_fan = ""
		var l := _outlined(UI.heading("Какую книгу сжечь? Нажмите на книгу на Полке.", 18, Color(1.0, 0.6, 0.3)))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		extra_box.add_child(l)
		main_col.add_child(_slot_button(0, "fire", "Отмена", "", "Вернуться, книга останется на Полке.", _on_sacrifice_back, false))
		return
	var lists := {"sword": Debate.SWORD.filter(_available), "shield": Debate.SHIELD.filter(_available), "fire": Debate.FIRE.filter(_available)}
	if _fan != "" and (lists[_fan] as Array).is_empty():
		_fan = ""
	if _fan == "":
		# Three group buttons, each in its own slot.
		for slot in GROUPS.size():
			var g: String = GROUPS[slot]
			var list: Array = lists[g]
			if list.is_empty():
				continue
			main_col.add_child(_group_button(slot, g, list))
	else:
		# The chosen group fills the slots with its moves (same sprite in every slot).
		var list: Array = lists[_fan]
		for i in mini(list.size(), GROUPS.size()):
			var b := _action_button(i, _fan, list[i])
			main_col.add_child(b)
			UI.fade_in(b, 0.15, 0.04 * i)
		var back := _outlined(UI.label("Назад (Esc, ПКМ)", 16, UI.INK))
		back.mouse_filter = Control.MOUSE_FILTER_STOP
		back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		back.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_on_fan(""))
		extra_box.add_child(back)
	if Game.tutorial:
		extra_box.add_child(_wind())


## ПКМ anywhere closes an open group (like Esc).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		if talk != null and talk.visible:
			return
		if _choosing_sacrifice:
			_on_sacrifice_back()
		elif _fan != "":
			_on_fan("")


## Top of the three slots, as an offset from the bottom edge.
func _slots_top() -> float:
	return (ShelfHud.rect("btn_sword").position.y - 1080.0) * ShelfHud.S


## One slot button: the group's sprite (sword / shield / flame) at the slot's place, the title and
## a small second line drawn on it; hovering prints `tip` in the Shelf's description zone.
func _slot_button(slot: int, group: String, title: String, sub: String, tip: String, cb: Callable, disabled: bool) -> Control:
	var slot_r := ShelfHud.rect("btn_" + GROUPS[slot])
	var spr_r := ShelfHud.rect("btn_" + group)
	var s := ShelfHud.S
	var sz := spr_r.size * s
	var tex := UISkin.tex("hud/btn_" + group)
	var b: BaseButton
	if tex != null:
		var tb := TextureButton.new()
		tb.texture_normal = tex
		tb.ignore_texture_size = true
		tb.stretch_mode = TextureButton.STRETCH_SCALE
		b = tb
	else:
		var fb := Button.new()
		fb.add_theme_stylebox_override("normal", UI.style({"sword": Color("#b9b3aa"), "shield": Color("#8fa3ab"), "fire": Color("#d8732f")}[group], 8, 0, Color(0, 0, 0, 0.6)))
		for st: String in ["hover", "pressed", "disabled", "focus"]:
			fb.add_theme_stylebox_override(st, fb.get_theme_stylebox("normal"))
		b = fb
	b.anchor_top = 1
	b.anchor_bottom = 1
	var x := spr_r.position.x * s
	var y := (slot_r.position.y + slot_r.size.y / 2.0 - 1080.0) * s - sz.y / 2.0
	b.offset_left = x
	b.offset_right = x + sz.x
	b.offset_top = y
	b.offset_bottom = y + sz.y
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.modulate = Color(0.55, 0.52, 0.5) if disabled else Color(1, 1, 1)
	# Text on the sprite.
	var m: Array = SLOT_TEXT[group]
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.anchor_right = 1
	v.anchor_bottom = 1
	v.offset_left = sz.x * float(m[0])
	v.offset_top = sz.y * float(m[1])
	v.offset_right = -sz.x * float(m[2])
	v.offset_bottom = -sz.y * float(m[3])
	b.add_child(v)
	var t := UI.label(title, 22, SLOT_INK)
	t.add_theme_font_override("font", LibraryTheme.serif())
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub != "":
		var sl := UI.label(sub, 14, Color(SLOT_INK, 0.8))
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sl)
	b.mouse_entered.connect(func() -> void:
		shelf.describe(title, tip, b)
		if not b.disabled:
			b.modulate = Color(1.15, 1.12, 1.05)
			b.create_tween().tween_property(b, "offset_left", x + 10.0, 0.08)
			b.create_tween().tween_property(b, "offset_right", x + sz.x + 10.0, 0.08))
	b.mouse_exited.connect(func() -> void:
		shelf.clear(b)
		if not b.disabled:
			b.modulate = Color(1, 1, 1)
			b.create_tween().tween_property(b, "offset_left", x, 0.1)
			b.create_tween().tween_property(b, "offset_right", x + sz.x, 0.1))
	return b


func _available(action: String) -> bool:
	if action == "queen":
		return deb.fxv("queen") > 0
	return not deb.is_locked(action)


func _enabled(action: String) -> bool:
	if not deb.can_act():
		return false
	match action:
		"rethink":
			return deb.can_rethink()
		"decrypt":
			return deb.can_decrypt()
		"algorithm":
			return deb.can_algorithm()
		"sacrifice":
			return deb.can_sacrifice()
		"queen":
			return deb.can_queen()
	return true


## Меч / Щит / Огонь in its own slot. With one open move (tutorial) the button acts at once,
## otherwise it fills the slots with the group's moves.
func _group_button(slot: int, group: String, list: Array) -> Control:
	if list.size() == 1 and list[0] != "decrypt":
		return _action_button(slot, group, list[0])
	return _slot_button(slot, group, GROUP_TITLES[group], "", GROUP_TIPS[group] + ("
На вас знаки врага: их снимает Дешифровка." if group == "shield" and deb.can_decrypt() else ""), _on_fan.bind(group), not deb.can_act())


func _action_name(action: String) -> String:
	return Debate.ACTION_NAMES.get(action, {"queen": "Ферзь"}.get(action, "Жертва"))


## Move button in a slot: name and hotkey, below only the numbers that matter; the details go to
## the Shelf's description zone on hover.
func _action_button(slot: int, group: String, action: String) -> Control:
	var name := _action_name(action)
	var r := deb.preview(action) if action not in ["sacrifice", "queen"] else Vector2i.ZERO
	var sub := ""
	var tip := ""
	match action:
		"argument":
			sub = "Урон %s" % _range(r) + (", бросок 2d20" if deb.advantage() else "")
			tip = "Урон: %d + книги, умноженный на ярус d20 (×0.5 … ×1.5).\nПосле Вопроса или против врага в Ступоре бросает 2d20 и берёт лучший.\nАлгоритм мыслей: ×1.5." % int(GameData.balance("base_argument", 6))
		"question":
			sub = "Урон %s" % _range(r) + (", Ступор на 15+" if deb.can_stun() else "")
			tip = "Урон: %d + половина книг Довода.\nСтупор: d20 15–19 — враг пропустит 1 ход, 20 — 2 хода (Хранитель: 1 ход, раз за фазу).\nСледующий Довод бросает 2d20 и берёт лучший." % int(GameData.balance("base_question", 3))
		"provoke":
			sub = "Раздражение на %s х." % _range(r)
			tip = "Без урона. Раздражение: −%d Ясности врагу в начале каждого его хода.\nСколько ходов, решает d20: 2–7 → 2, 8–14 → 3, 15–19 → 4, 20 → 5. Новая Провокация обновляет срок.\nЕсли Раздражённый враг не пробьёт Алиби, Рикошет ×2." % deb.irritate_tick()
		"alibi":
			var inc := _incoming()
			sub = "Щит %s" % _range(r) + ((", Рикошет гарантирован" if r.x >= inc else "") if inc > 0 else "")
			tip = "Щит до конца хода врага. Поглотит удар целиком — Рикошет вернёт врагу часть урона.\nПротив Раздражённого врага Рикошет ×2."
		"rethink":
			sub = "Лечение %s, осталось %d из %d" % [_range(r), deb.rethink_left, deb.rethink_max()]
			tip = "Лечение: %d + половина книг Алиби, умноженное на ярус d20. Два раза за спор.\nБиблиотекарь и Эхо повторяют его как своё лечение." % int(GameData.balance("base_rethink", 4))
		"decrypt":
			sub = ("Снять знаки, щит %d" % r.x) if deb.can_decrypt() else "Знаков нет"
			tip = "Без броска: снимает с вас все знаки врага (Смятение, Немота, Слепота) и ставит щит в половину Алиби."
		"sacrifice":
			sub = "Сжечь книгу, следующее действие ×2" if deb.can_sacrifice() else "Уже сгорела"
			tip = "Раз за спор (у Хранителя раз за фазу), бесплатно: сжечь книгу с Полки.\nСледующее действие ×2; у Вопроса и Провокации ярус d20 на ступень выше.\nШум (мусор) горит без потерь."
		"queen":
			sub = "Ещё один приём" if deb.can_queen() else ("Действует сейчас" if deb.queen_armed else "Использован")
			tip = "Ферзь, раз за спор, бесплатно: после следующего приёма враг не отвечает, и вы сразу ходите ещё раз."
		"algorithm":
			sub = "Доводы ×1.5, %d шт." % r.x if deb.can_algorithm() else "Уже работает"
			tip = "Без броска, занимает ход: следующие %d Довода ×%s.\nЛучше всего, когда враг закрывается щитом или замахивается.\nЖертва остаётся на следующее действие." % [r.x, Books.fmt(float(GameData.balance("algo_mult", 1.5)))]
	var cb := _on_sacrifice_open if action == "sacrifice" else (_on_queen if action == "queen" else _on_act.bind(action))
	return _slot_button(slot, group, name, "", "%s.
%s" % [sub, tip], cb, not _enabled(action))


func _on_fan(group: String) -> void:
	_fan = "" if _fan == group else group
	_refresh()


## Flyuger's wind (tutorial only): the bonus the next roll gets after bad rolls.
func _wind() -> Control:
	var h := UI.hbox(6)
	var p := Portrait.new()
	p.custom_minimum_size = Vector2(40, 40)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_face("flyuger", "amused" if deb.wind > 0 else "neutral")
	h.add_child(p)
	var l := _outlined(UI.label("Ветер +%d" % deb.wind if deb.wind > 0 else "Штиль", 16, UI.ACCENT if deb.wind > 0 else UI.DIM))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.tooltip_text = "Флюгер: каждый бросок ниже 8 добавляет +4 к следующему (до +12). Бросок 15+ сбрасывает ветер. Единица не выпадет дважды подряд."
	h.add_child(l)
	return h


func _range(r: Vector2i) -> String:
	return str(r.x) if r.x == r.y else "%d–%d" % [r.x, r.y]


func _result() -> void:
	var won := deb.outcome == "won"
	var res := _outlined(UI.heading("Убедил!" if won else "Вы потеряли нить.", 34, UI.GOOD if won else UI.DANGER))
	extra_box.add_child(res)
	var cont := _slot_button(0, "sword", "Продолжить", "", "Спор окончен.", _on_finish, false)
	main_col.add_child(cont)
	UI.fade_in(res, 0.4, 0.6)
	UI.fade_in(cont, 0.3, 1.0)


# --- Guardian phase II exchange --------------------------------------------------

## The Guardian's phase II line and the player's answer (story.json scenes "<enemy>_phase").
var talk: DialogOverlay


func _phase_talk() -> void:
	var d := Game.scene(String(Game.pending_debate.get("enemy", "")) + "_phase")
	if d.is_empty():
		return
	if talk == null:
		talk = DialogOverlay.new()
		talk.standalone = true
		add_child(talk)
	move_child(talk, -1)
	# Shown once the enemy turn's animations had a moment to play.
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_inside_tree() and not deb.over:
			talk.show_dialog(d))


# --- Guardian fight talk ----------------------------------------------------------

## A Guardian argues back on every move, staged like the map dialogs: both arts slide in at the
## screen edges (hero left above the buttons, Guardian right above the Shelf), the lines sit in a
## box at the bottom centre between them. Hero's line first, the Guardian's reply under it a moment
## later; the one speaking is lit, the other dimmed (story.json "fight_talk".<enemy>).
var _ft: Dictionary = {}
var _ft_used: Dictionary = {}
var ft_box: PanelContainer
var ft_hero: Control
var ft_enemy: Control
var ft_hero_art: Portrait
var ft_enemy_art: Portrait
var _ft_tw: Tween
var _ft_skin := "dialog_box"
const FT_W := 500.0
const FT_X := 352.0  # between the action buttons (left) and the Shelf (right)
const FT_ART := Vector2(220, 300)
const FT_LIT := Color(1, 1, 1, 1)
const FT_DIM := Color(0.6, 0.6, 0.6, 1)
## Faces in the fight talk by move; a pair in story.json may set "hero_expr" / "boss_expr" itself.
const FT_HERO_FACE := {"provoke": "angry", "question": "thinking", "alibi": "worried", "rethink": "thinking",
	"nonsense": "worried", "revelation": "angry"}
const FT_BOSS_FACE := {"provoke": "angry", "question": "thinking", "rethink": "amused", "nonsense": "amused",
	"revelation": "worried"}


func _build_fight_talk() -> void:
	if not deb.boss:
		return
	var eid := String(Game.pending_debate.get("enemy", ""))
	_ft = (GameData.dict("story").get("fight_talk", {}) as Dictionary).get(eid, {})
	if _ft.is_empty():
		return
	# Hero art on the left standing on the slot buttons, Guardian's on the right standing on the Shelf:
	# both end where those begin, so nothing is covered.
	ft_hero_art = _ft_art(false, 0.0, _slots_top() - 4.0)
	ft_hero_art.set_face("hero_" + (Game.hero.piece if Game.hero != null else "pawn"))
	ft_enemy_art = _ft_art(true, 1.0, -ShelfHud.height() - 4.0)
	ft_enemy_art.set_face(eid)
	ft_box = UI.panel(UI.PANEL_LIGHT, 10, LibraryTheme.BRASS)
	# Smaller parchment in the debate (same art, finer edges), dark ink on it.
	_ft_skin = "dialog_box"
	if UISkin.panel(ft_box, "dialog_box_small", 10):
		_ft_skin = "dialog_box_small"
	else:
		UISkin.panel(ft_box, "dialog_box", 10)
	ft_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ft_box.visible = false
	var v := UI.vbox(8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ft_box.add_child(v)
	var on_paper := UISkin.tex(_ft_skin) != null
	ft_hero = _talk_row(v, deb.hero.name, Color(0.45, 0.3, 0.08) if on_paper else UI.ACCENT)
	ft_enemy = _talk_row(v, deb.enemy.name, deb.enemy.color.darkened(0.45) if on_paper else deb.enemy.color.lightened(0.35))
	add_child(ft_box)


## Portrait at a screen edge (side 0 = left, 1 = right), hidden until someone speaks;
## `bottom` is an offset from the bottom edge of the screen.
func _ft_art(flip: bool, side: float, bottom: float) -> Portrait:
	var p := Portrait.new()
	p.flip = flip
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.anchor_left = side
	p.anchor_right = side
	p.offset_left = 8.0 if side == 0.0 else -8.0 - FT_ART.x
	p.offset_right = p.offset_left + FT_ART.x
	p.anchor_top = 1
	p.anchor_bottom = 1
	p.offset_bottom = bottom
	p.offset_top = bottom - FT_ART.y
	p.visible = false
	add_child(p)
	return p


func _talk_row(parent: Control, who: String, c: Color) -> Control:
	var row := UI.vbox(0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(UI.heading(who, 15, c))
	var t := UI.label("", 17, UISkin.ink(_ft_skin, UI.INK))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(FT_W - 40, 0)
	row.add_child(t)
	row.set_meta("text", t)
	parent.add_child(row)
	return row


func _ft_next(key: String) -> Variant:
	var pool: Array = _ft.get(key, [])
	if pool.is_empty():
		return null
	var i := int(_ft_used.get(key, 0))
	_ft_used[key] = i + 1
	return pool[i % pool.size()]


func _fight_talk(kind: String, tier: int, absurd: String) -> void:
	if _ft.is_empty():
		return
	var hero_t := ""
	var boss_t := ""
	var face := kind
	var pair: Dictionary = {}
	if tier == Rules.Tier.NONSENSE:
		hero_t = absurd
		face = "nonsense"
		var b: Variant = _ft_next("nonsense")
		boss_t = String(b) if b != null else ""
	else:
		var pr: Variant = _ft_next(kind)
		if pr == null:
			return
		pair = pr as Dictionary
		hero_t = String(pair["hero"])
		boss_t = String(pair["boss"])
		if tier == Rules.Tier.REVELATION:
			face = "revelation"
			var r: Variant = _ft_next("revelation")
			if r != null:
				boss_t = String(r)
	ft_hero_art.set_face(ft_hero_art.id, String(pair.get("hero_expr", FT_HERO_FACE.get(face, "neutral"))))
	ft_enemy_art.set_face(ft_enemy_art.id, String(pair.get("boss_expr", FT_BOSS_FACE.get(face, "neutral"))))
	if _ft_tw != null:
		_ft_tw.kill()
	(ft_hero.get_meta("text") as Label).text = "«%s»" % hero_t
	(ft_enemy.get_meta("text") as Label).text = "«%s»" % boss_t
	ft_hero.visible = hero_t != ""
	ft_enemy.visible = false
	ft_box.modulate.a = 1.0
	ft_box.visible = true
	_ft_place()
	UI.pop_in(ft_box, 0.2)
	var was_shown := ft_hero_art.visible
	for p: Portrait in [ft_hero_art, ft_enemy_art]:
		p.visible = true
	ft_hero_art.modulate = FT_LIT if hero_t != "" else FT_DIM
	ft_enemy_art.modulate = FT_DIM
	if not was_shown:
		_ft_slide_in()
	_ft_tw = create_tween()
	_ft_tw.tween_interval(1.1)
	_ft_tw.tween_callback(func() -> void:
		ft_enemy.visible = boss_t != ""
		_ft_place()
		UI.fade_in(ft_enemy, 0.2)
		if boss_t != "":
			ft_enemy_art.modulate = FT_LIT
			ft_hero_art.modulate = FT_DIM)
	_ft_tw.tween_interval(maxf(4.0, (hero_t.length() + boss_t.length()) / 28.0))
	# Fade all three together once the pause is over.
	_ft_tw.tween_property(ft_box, "modulate:a", 0.0, 0.4)
	_ft_tw.parallel().tween_property(ft_hero_art, "modulate:a", 0.0, 0.4)
	_ft_tw.parallel().tween_property(ft_enemy_art, "modulate:a", 0.0, 0.4)
	_ft_tw.tween_callback(func() -> void:
		for c: CanvasItem in [ft_box, ft_hero_art, ft_enemy_art]:
			c.visible = false)


## Box bottom edge stays put, it grows upward with the second line.
func _ft_place() -> void:
	ft_box.reset_size()
	ft_box.position = Vector2(FT_X, size.y - 12.0 - ft_box.size.y)


## Both arts slide in from their edges, as in the map dialogs.
func _ft_slide_in() -> void:
	var tw := create_tween().set_parallel()
	for p: Portrait in [ft_hero_art, ft_enemy_art]:
		var dx := -24.0 if p == ft_hero_art else 24.0
		var target := p.modulate
		p.position.x += dx
		p.modulate.a = 0.0
		tw.tween_property(p, "position:x", p.position.x - dx, 0.15)
		tw.tween_property(p, "modulate", target, 0.15)


# --- tutorial -------------------------------------------------------------------

func _tutorial() -> void:
	var key := Game.tutorial_line(deb) if not deb.over else ""
	if key == _tut_key:
		return
	_tut_key = key
	if key == "":
		tut_box.visible = false
		return
	var d := Game.flyuger(key)
	var pages: Array = d.get("pages", [])
	if pages.is_empty():
		tut_box.visible = false
		return
	tut_portrait.set_face("flyuger", String(pages[0].get("expr", "neutral")))
	tut_label.text = String(pages[0].get("text", ""))
	tut_box.visible = true
	UI.pop_in(tut_box, 0.25)


# --- d20 ------------------------------------------------------------------------

## The 3D Roman d20 rolls across the book (Arena3D.roll_die); when it lands, the big Arabic
## number and the tier pop up in the UI for readability.
func _animate_die(natural: int, tier: int, roll: Dictionary) -> void:
	var c: Color = Rules.TIER_COLORS[tier]
	tier_label.text = ""
	die_label.text = ""
	arena.roll_die(natural)
	var tw := create_tween()
	tw.tween_interval(Die3D.DURATION)
	tw.tween_callback(func() -> void:
		var total := int(roll.get("total", natural))
		die_label.text = str(natural) if total == natural else "%d+%d" % [natural, total - natural]
		die_label.add_theme_color_override("font_color", c if natural in [1, 20] else UI.ACCENT)
		UI.pulse(die_label, 1.35, 0.35)
		_show_tier(tier, roll))


func _show_tier(tier: int, roll: Dictionary) -> void:
	var txt := Rules.tier_name(tier)
	if tier > Rules.Tier.NONSENSE:
		var act := String(roll.get("action", ""))
		match act:
			"provoke":
				txt += " · ✺ %d х." % deb.irritate_turns
			"rethink":
				txt += " · +%d" % int(roll.get("value", 0))
			_:
				var what := "урон" if act in ["argument", "question"] else "щит"
				txt += " · %s %d" % [what, int(roll.get("value", 0))]
	tier_label.text = txt
	tier_label.add_theme_color_override("font_color", Rules.TIER_COLORS[tier])
	UI.pulse(tier_label, 1.3, 0.3)
	if tier == Rules.Tier.NONSENSE:
		UI.shake(tier_label, 6.0, 0.3)


func _screen_flash(c: Color, peak: float) -> void:
	flash_rect.color = Color(c, peak)
	flash_rect.create_tween().tween_property(flash_rect, "color:a", 0.0, 0.5)


# --- input ------------------------------------------------------------------------

func _on_act(action: String) -> void:
	_fan = ""
	if not deb.act(action):
		_refresh()


func _on_sacrifice_open() -> void:
	_fan = ""
	_choosing_sacrifice = true
	_refresh()


func _on_sacrifice_back() -> void:
	_choosing_sacrifice = false
	_refresh()


func _on_sacrifice(i: int) -> void:
	_choosing_sacrifice = false
	Sfx.play("burn", randf_range(0.96, 1.04))
	deb.sacrifice(i)
	_refresh()


func _on_queen() -> void:
	_fan = ""
	deb.queen()
	_refresh()


func _on_finish() -> void:
	var res := Game.finish_debate(deb)
	Game.goto(String(res.get("next", Game.SCENE_MAP)))
