extends Control
## Ending as a short cutscene on the debate arena: the two Kings at their lecterns over the
## finale's book (or the hero and the one who beat him on that fight's arena), the beats of Game.ending played in the map's dialog window, each
## beat may move the camera or the light and topple a piece; then the title card with the stats.
##
## Beat: {"who": "librarian" | "hero" | "flyuger" | "" (narration), "expr", "text", "fx"}.
## fx, several separated by spaces: cam_wide, cam_hero, cam_king, king_falls, hero_falls,
## hero_glow, celebrate, light, dark.

const PIECE_SCALE := 0.85
var arena: Arena3D
var _wide: Array = []  # [camera position, target] of the arena's own shot
var talk: DialogOverlay
var hero_p: PieceAnim
var foe_p: PieceAnim
var _e: Dictionary
var _bc: Color
var _groups: Array = []
var _group := -1
var _done_fx: Dictionary = {}
var _motes: CPUParticles2D
var _black: ColorRect


func _ready() -> void:
	UI.fill_rect(self)
	Music.play_theme()
	_e = Game.ending
	var br := GameData.branch(String(_e.get("branch", "")))
	_bc = Color(String(br.get("color", "#e0c070")))
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.03)
	UI.fill_rect(bg)
	add_child(bg)
	_build_stage()
	_motes = _falling(Color(0.75, 0.68, 0.55))
	add_child(_motes)
	talk = DialogOverlay.new()
	talk.standalone = true
	add_child(talk)
	talk.page_shown.connect(_on_page)
	talk.closed.connect(_next_group)
	# Starts from black: the hall comes out of the dark, then the first line.
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill_rect(_black)
	add_child(_black)
	_groups = _make_groups(_beats())
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 0.0, 1.6)
	tw.tween_interval(0.4)
	tw.tween_callback(_next_group)


func _finale() -> bool:
	return bool(_e.get("finale", true)) and not _e.is_empty()


## Beats from the ending; old saves and tests may carry only plain `lines`.
func _beats() -> Array:
	var out: Array = _e.get("beats", [])
	if out.is_empty():
		for l: Variant in _e.get("lines", []):
			out.append({"who": "", "text": String(l)})
	return out


func _build_stage() -> void:
	arena = Arena3D.new()
	UI.fill_rect(arena)
	arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(arena)
	var piece := String(_e.get("piece", "king"))
	var eid := "librarian"
	var boss := true
	if not _finale():
		eid = String(_e.get("enemy", "bully"))
		if eid == "":
			eid = "bully"
		boss = bool(GameData.enemy(eid).get("boss", false))
	var hc := _bc if _finale() else (Game.hero.color() if Game.hero != null else Color(0, 0, 0, 0))
	arena.setup(piece, hc, eid, clampi(int(_e.get("wing", 4)), 1, 4), boss, _finale())
	hero_p = arena.hero
	foe_p = arena.enemy
	# A bit smaller than in the debate: here they are seen whole, not over the buttons.
	# (on the model: the spawn-in tween owns the piece's own scale)
	for p: PieceAnim in [hero_p, foe_p]:
		if p.model != null:
			p.model.scale *= PIECE_SCALE
	_wide = [arena.cam_pos, arena.cam_target]


## Consecutive beats of one speaker make one dialog (pages); fx stay on their page.
func _make_groups(beats: Array) -> Array:
	var out: Array = []
	var hero_name := String(_e.get("hero_name", "Пешка"))
	for i in beats.size():
		var b: Dictionary = beats[i] if beats[i] is Dictionary else {"text": String(beats[i])}
		var who := String(b.get("who", ""))
		var expr := String(b.get("expr", "neutral"))
		var pg := {"id": i, "text": String(b.get("text", "")), "expr": expr, "fx": String(b.get("fx", ""))}
		if who == "hero":
			pg["hero_expr"] = expr
		if out.is_empty() or String(out.back()["_who"]) != who:
			var d := {"_who": who, "pages": [], "choices": [{"text": "Дальше"}]}
			match who:
				"":
					d["title"] = ""
					d["art"] = "listen"  # narration: only the hero's art, dimmed
				"hero":
					d["title"] = hero_name
					d["art"] = "hero"
				"librarian":
					d["title"] = String((GameData.dict("endings").get(String(_e.get("branch", "")), {}) as Dictionary).get("librarian", "Король Разиэль"))
					d["speaker"] = "librarian"
				_:
					d["title"] = String(Portrait.NAMES.get(who, GameData.enemy(who).get("name", who)))
					d["speaker"] = who
			out.append(d)
		(out.back()["pages"] as Array).append(pg)
	return out


func _next_group() -> void:
	# Cues of pages skipped with Esc still happen, in order.
	if _group >= 0 and _group < _groups.size():
		for pg: Dictionary in _groups[_group]["pages"]:
			_on_page(pg)
	_group += 1
	if _group >= _groups.size():
		_title_card()
		return
	talk.show_dialog(_groups[_group])


func _on_page(pg: Dictionary) -> void:
	var id := int(pg.get("id", -1))
	if id < 0 or _done_fx.has(id):
		return
	_done_fx[id] = true
	for fx: String in String(pg.get("fx", "")).split(" ", false):
		_cue(fx)


## Gentle push-in from the arena's shot halfway towards `p` (`side` +1 for the hero on the left,
## -1 for the one on the right): the speaker is bigger, the other one stays in the frame.
func _close_up(p: PieceAnim, side: float) -> void:
	var head := p.position + Vector3(0, 0.7, 0)
	var near := Vector3(head.x + 0.9 * side, head.y + 2.0, head.z + 3.2)
	arena.frame((_wide[0] as Vector3).lerp(near, 0.45), (_wide[1] as Vector3).lerp(head, 0.55), 2.2)


## Slow fall away from `from`: the piece tips over and lies down, no bounce.
func _fall(p: PieceAnim, from: Vector3) -> void:
	p.alive = false
	var side := -1.0 if (p.global_position - from).x >= 0.0 else 1.0
	var tw := p.create_tween().set_parallel()
	tw.tween_property(p.model, "rotation:z", side * 0.18, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(p.model, "rotation:z", side * PI / 2.05, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(p.model, "position:y", 0.25, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _cue(fx: String) -> void:
	match fx:
		"cam_wide":
			arena.frame(_wide[0], _wide[1])
		"cam_hero":
			if hero_p != null:
				_close_up(hero_p, 1.0)
		"cam_king":
			if foe_p != null:
				_close_up(foe_p, -1.0)
		"king_falls":
			if foe_p != null and hero_p != null:
				FX.burst(arena.world, foe_p.global_position + Vector3(0, 1.2, 0), _bc.lightened(0.4), 40, 1.5)
				_fall(foe_p, hero_p.global_position)
		"hero_falls":
			if hero_p != null:
				FX.burst(arena.world, hero_p.global_position + Vector3(0, 1.0, 0), Color(0.5, 0.5, 0.5), 30, 1.2)
				_fall(hero_p, foe_p.global_position if foe_p != null else Vector3(1, 0, 0))
		"hero_glow":
			if hero_p != null:
				hero_p.flash(_bc.lightened(0.3), 1.6)
		"celebrate":
			if hero_p != null:
				hero_p.lean(0.14, 0.5, 0.4, 0.8)
		"light":
			arena.set_light(2.6, Color(1.0, 0.85, 0.6).lerp(_bc, 0.25))
			create_tween().tween_property(_motes, "modulate", Color(1.0, 0.85, 0.45), 1.5)
		"dark":
			arena.set_light(0.35, Color(0.6, 0.62, 0.7))
			create_tween().tween_property(_motes, "modulate", Color(0.5, 0.5, 0.5), 1.5)


## Title of the ending in the middle of the darkened hall, then the run's numbers and the way out.
func _title_card() -> void:
	var won := bool(_e.get("won", false))
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill_rect(shade)
	add_child(shade)
	create_tween().tween_property(shade, "color:a", 0.55, 1.2)
	arena.frame(_wide[0], _wide[1], 3.0)
	var center := CenterContainer.new()
	UI.fill_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var v := UI.vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	var br := GameData.branch(String(_e.get("branch", "")))
	var delay := 0.6
	var kicker := "Концовка" if _finale() else "Забег окончен"
	if _finale():
		kicker = "%s · %s" % [br.get("name", ""), "победа" if won else "поражение"]
	var k := UI.label(kicker.to_upper(), 16, UI.DIM)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	UI.fade_in(k, 0.6, delay)
	var title := String(_e.get("title", ""))
	if title == "":
		title = "Победа" if won else "Поражение"
	var t := UI.heading(title, 54, _bc.lightened(0.3) if _finale() else UI.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", LibraryTheme.serif())
	v.add_child(t)
	UI.fade_in(t, 1.0, delay + 0.4)
	delay += 1.6
	if not _e.is_empty():
		var stats := UI.label("Крыло %d · %s · Хранителей %d · книг на Полке %d" % [int(_e.get("wing", 1)),
			GameData.piece(String(_e.get("piece", "pawn"))).get("name", ""), int(_e.get("guardians", 0)), int(_e.get("books", 0))], 15, UI.DIM)
		stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats.custom_minimum_size = Vector2(720, 0)
		v.add_child(stats)
		UI.fade_in(stats, 0.5, delay)
		var note: Label
		if won:
			note = UI.label("Концовка открыта (%d / 3)." % Meta.endings.size(), 15, UI.GOOD)
		else:
			note = UI.label("Наследник: следующая пешка выберет одну книгу с вашей Полки.", 15, UI.ACCENT)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.custom_minimum_size = Vector2(720, 0)
		v.add_child(note)
		UI.fade_in(note, 0.5, delay + 0.3)
	var b := UI.primary(UI.button("В меню", func() -> void: Game.goto(Game.SCENE_MENU), 18))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(220, 46)
	v.add_child(b)
	UI.fade_in(b, 0.4, delay + 0.7)


## Motes drifting down over the screen: grey at first, gold after "light", ash after "dark".
func _falling(c: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 70
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(700, 10)
	p.position = Vector2(640, -20)
	p.direction = Vector2(0.2, 1)
	p.spread = 20
	p.gravity = Vector2(0, 12)
	p.initial_velocity_min = 15
	p.initial_velocity_max = 40
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	p.color = Color.WHITE
	p.modulate = c
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.15, Color(1, 1, 1, 0.8))
	g.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	return p
