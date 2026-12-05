extends Node
## Run state and flow (v4): click-to-walk map, hall events, sanctuaries, Decryption, debates,
## the Flyuger tutorial at the start of Wing I, wing transitions, endings. Screens read state from here and send player decisions back.
##
## Dialog format shown by the UI: {title, text, choices: [{text, ...}], die?, tag?, tag_color?,
## speaker?, expr?, pages?: [{text, expr}]}. `speaker` is a portrait id (res://assets/portraits/).
## A choice carries an `action` string handled by choose().

signal state_changed
signal log_added(text: String)

const SAVE_PATH := "user://run.json"
const SAVE_VERSION := 5
const SCENE_MAP := "res://src/ui/map_screen.tscn"
const SCENE_DEBATE := "res://src/ui/debate_screen.tscn"
const SCENE_ENDING := "res://src/ui/ending_screen.tscn"
const SCENE_MENU := "res://src/ui/main_menu.tscn"

var active: bool = false
var hero: Hero
var map: HexMap
var dice: Dice
var seed_value: int = 0
var wing: int = 1
var turn: int = 0
var pos: Vector2i = Vector2i.ZERO
var prev_pos: Vector2i = Vector2i.ZERO
## Halls the hero can walk to with one click: {cell: {cost, path}}.
var reachable: Dictionary = {}
## Tutorial (Wing I start, led by the Flyuger). Step counts finished tutorial halls.
var tutorial: bool = false
var tut_seen: Dictionary = {}
## {enemy, boss, finale, squad: [ids still to fight], ambush}
var pending_debate: Dictionary = {}
var log_lines: Array = []
## Dialog the map screen must show next (wing transitions, post-debate, story).
var queued_dialogs: Array = []
## Set when the run is over: {won, branch, outcome, lines, piece, wing, guardians, books}.
var ending: Dictionary = {}
## Opponent just beaten: {cell, enemy}. The board plays its fall when the map reopens.
var last_victory: Dictionary = {}
## Tests drive the flow without switching scenes.
var suppress_scenes: bool = false
## A dialog asked to open the Paths screen; the map opens it once the dialogs are done.
var paths_request: bool = false
## Dialog to show again once the Paths screen closes (the lair or sanctuary that sent the hero there).
var after_paths: Dictionary = {}


# --- run lifecycle -----------------------------------------------------------

## `heir` is the book chosen from the fallen pawn's shelf ({} for none).
func start_new_run(seed_in: int, heir: Dictionary = {}, with_tutorial: bool = true) -> void:
	seed_value = seed_in if seed_in != 0 else randi() % 1000000 + 1
	dice = Dice.new(seed_value)
	hero = Hero.create(GameData.balance("start_books", []), heir)
	active = true
	log_lines = []
	queued_dialogs = []
	ending = {}
	pending_debate = {}
	last_victory = {}
	after_paths = {}
	paths_request = false
	tutorial = with_tutorial
	tut_seen = {}
	_enter_wing(1)
	if tutorial:
		queued_dialogs.push_front(scene("intro"))
	if not heir.is_empty():
		add_log("Наследник: «%s» переходит от погибшей пешки." % Books.title(heir))
	save_run()


func _enter_wing(w: int) -> void:
	wing = w
	turn = 0
	map = HexMap.generate(w, seed_value * 31 + w * 7, {"tutorial": tutorial and w == 1})
	pos = map.start
	prev_pos = pos
	map.cells[map.lair]["revealed"] = true
	refresh_reachable()
	var wd := GameData.wing(w)
	add_log("— %s —" % wd.get("name", ""))
	queued_dialogs.append({"title": String(wd.get("name", "")), "text": String(wd.get("intro", "")), "choices": [{"text": "Идти дальше"}]})


func abandon_run() -> void:
	active = false
	if not suppress_scenes and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func add_log(text: String) -> void:
	log_lines.append(text)
	if log_lines.size() > 60:
		log_lines.pop_front()
	log_added.emit(text)


var _fade: ColorRect
var _switching := false


func _ready() -> void:
	# Merged into the engine default theme so it reaches every Control, whatever its parents are.
	ThemeDB.get_default_theme().merge_with(LibraryTheme.build())
	ThemeDB.get_default_theme().default_font = LibraryTheme.sans()


## Scene change through a short fade to black.
func goto(scene: String) -> void:
	if suppress_scenes or _switching:
		return
	_switching = true
	if _fade == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		_fade = ColorRect.new()
		_fade.color = Color(0.02, 0.015, 0.01, 0.0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_fade)
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.22)
	tw.tween_callback(func() -> void: get_tree().change_scene_to_file(scene))
	tw.tween_interval(0.05)
	tw.tween_property(_fade, "color:a", 0.0, 0.3)
	tw.tween_callback(func() -> void:
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_switching = false)


# --- map turn ----------------------------------------------------------------

## Halls reachable with one click (up to `reach_steps`, stopping at debates and the lair).
func refresh_reachable() -> void:
	reachable = Movement.reachable(map, pos, int(GameData.balance("reach_steps", 3)))


## Steps from the hero to the lair (over halls), for the HUD and the Flyuger.
func steps_to_lair() -> int:
	return int(map.distances(pos).get(map.lair, -1))


## First hall on the shortest way to the lair: the Flyuger points there.
func lair_direction() -> Vector2i:
	var r := map.route(pos, map.lair)
	return r[1] if r.size() > 1 else pos


## Walks to a reachable hall and resolves it. Returns a dialog to show (may be empty).
func move_to(target: Vector2i) -> Dictionary:
	if not reachable.has(target):
		return {}
	var path: Array = reachable[target]["path"]
	for c: Vector2i in path:
		map.reveal(c, 1)
	prev_pos = pos
	pos = target
	turn += 1
	map.cells[pos]["visited"] = true
	map.reveal(pos, 1)
	var d := _resolve_cell(pos)
	refresh_reachable()
	save_run()
	state_changed.emit()
	return d


func cell_display_type(c: Vector2i) -> String:
	return String(map.cell(c).get("type", ""))


func _resolve_cell(c: Vector2i) -> Dictionary:
	var cl := map.cell(c)
	match String(cl.get("type", "")):
		"empty":
			if tutorial and not tut_seen.has("quiet"):
				tut_seen["quiet"] = true
				return flyuger("quiet")
			if not bool(cl.get("used", false)):
				cl["used"] = true
				if dice.chance(float(GameData.balance("empty_heal_chance", 0.3))):
					var h := hero.max_clarity() - hero.clarity
					h = mini(h, int(GameData.balance("empty_heal", 3)))
					if h > 0:
						hero.clarity += h
						add_log("В тихом зале вы переводите дух (+%d Ясности)." % h)
						var ev := GameData.event("empty_calm")
						return {"title": ev.get("title", ""), "text": "%s\n+%d Ясности." % [ev.get("text", ""), h], "choices": [{"text": "Дальше"}], "portrait": "event_calm"}
			return {}
		"shelf":
			return _search_shelf(c)
		"encounter":
			return _encounter_dialog(c)
		"lair":
			return _lair_dialog(c)
		"sanctuary":
			return _sanctuary_dialog(c)
		"stairs":
			return {"title": "Лестница", "portrait": "event_stairs", "text": "Винтовая лестница уходит сквозь ярусы. Она выводит в далёкий зал этого же крыла.",
				"choices": [{"text": "Подняться", "action": "stairs"}, {"text": "Остаться"}]}
	return {}


# --- dialogs ----------------------------------------------------------------

func _awakening_dialog() -> Dictionary:
	var st: Dictionary = GameData.dict("story").get("awakening", {})
	return {"title": st.get("title", ""), "text": st.get("text", ""), "choices": st.get("choices", [{"text": "Идти дальше"}])}


func _encounter_dialog(c: Vector2i) -> Dictionary:
	var eid := String(map.cell(c).get("enemy", ""))
	var e := GameData.enemy(eid)
	var text := String(e.get("intro", ""))
	var th := thesis(c)
	if th != "":
		text += "\n\n«%s»" % th
	return {"title": String(e.get("name", "Встреча")), "text": text, "portrait": eid,
		"choices": [{"text": "Вступить в спор", "action": "fight", "data": eid}]}


func _lair_dialog(c: Vector2i) -> Dictionary:
	var eid := String(map.cell(c).get("enemy", ""))
	var e := GameData.enemy(eid)
	var start := {"text": "Начать спор с Хранителем", "action": "boss", "data": eid}
	if has_scene(eid + "_intro"):
		start = {"text": "Подойти к Хранителю", "action": "scene", "data": eid + "_intro"}
	return {"title": "Логово: " + String(e.get("name", "")), "text": String(e.get("intro", "")), "portrait": eid,
		"choices": [start] + _paths_choice("lair") + [{"text": "Ещё не время"}]}


## "Spend the points" choice when the hero has unspent Paths points; `back` names the dialog that
## reopens after the Paths screen closes ("lair", "sanctuary").
func _paths_choice(back: String) -> Array:
	if hero == null or not hero.paths_open or hero.unspent() <= 0:
		return []
	return [{"text": "Сначала вложить очки пути (%d)" % hero.unspent(), "action": "paths", "data": back}]


## Thesis a common opponent opens with: wing politics or a general topic (story.json "theses").
## Picked by the hall and the seed, so it never touches the dice.
func thesis(c: Vector2i) -> String:
	var th: Dictionary = GameData.dict("story").get("theses", {})
	var pool: Array = (th.get("common", []) as Array) + (th.get("wing%d" % wing, []) as Array)
	if pool.is_empty():
		return ""
	return String(pool[absi(hash("%s|%d" % [Hex.key(c), seed_value])) % pool.size()])


func _search_shelf(c: Vector2i) -> Dictionary:
	var tut := int(map.cell(c).get("tutorial", -1))
	map.clear_cell(c)
	if tutorial and tut == 0:
		var d := decrypt_dialog("pocket_logic", 11)
		return _with_flyuger(d, "shelf1", "shelf1_after")
	if tutorial and tut == 2:
		var d := decrypt_dialog(random_book(), 4)
		return _with_flyuger(d, "", "shelf2_after")
	return decrypt_dialog(random_book(), dice.d(20))


## Random book from the loot pool.
func random_book() -> String:
	var pool: Array = []
	for id: String in GameData.dict("books"):
		if bool(GameData.book(id).get("pool", true)):
			pool.append(id)
	return String(dice.pick(pool))


## Decryption: a d20 decides the quality hidden inside the book. `roll` 0 means a fixed quality.
func decrypt_dialog(id: String, roll: int, prefix: String = "", fixed_q: int = -1) -> Dictionary:
	var q := fixed_q if fixed_q >= 0 else Books.quality_for(roll)
	var inst := Books.make(id, q)
	var b := GameData.book(id)
	var text := prefix + "\n" if prefix != "" else ""
	if fixed_q < 0:
		text += "Дешифровка: d20 = %d. Внутри: %s.\n" % [roll, Books.QUALITY_NAMES[q].to_lower()]
	text += "«%s» — %s\n%s" % [b.get("name", ""), b.get("author", ""), Books.describe(inst)]
	var d := {"title": "Дешифровка", "portrait": "event_decrypt", "text": text, "tag": Books.QUALITY_NAMES[q], "tag_color": Books.QUALITY_COLORS[q].to_html(false)}
	# Shown as the book card (DialogOverlay): cover colour by property, glow by quality.
	d["book"] = {"id": id, "q": q, "kind": Books.kind(inst), "art": 1 + absi(hash(id)) % 2,
		"name": String(b.get("name", "")), "author": String(b.get("author", "")), "desc": Books.describe(inst),
		"intro": prefix if fixed_q >= 0 else ("%sДешифровка: d20 = %d." % [prefix + " " if prefix != "" else "", roll])}
	if fixed_q < 0:
		d["die"] = roll
	var payload := "%s|%d" % [id, q]
	var choices: Array = []
	if hero.shelf.size() < Hero.SHELF_MAX:
		choices.append({"text": "Взять на Полку" if q > 0 else "Взять как топливо для Жертвы", "action": "take_book", "data": payload})
		choices.append({"text": "Оставить"})
	else:
		d["text"] += "\nПолка полна. Заменить книгу?"
		d["book"]["full"] = true
		for i in hero.shelf.size():
			choices.append({"text": "Заменить «%s» (%s)" % [Books.info(hero.shelf[i]).get("name", "?"), Books.QUALITY_NAMES[Books.quality(hero.shelf[i])].to_lower()],
				"action": "replace_book", "data": "%d|%s" % [i, payload]})
		choices.append({"text": "Оставить книгу (выбросить)"})
	d["choices"] = choices
	return d


func _sanctuary_dialog(c: Vector2i) -> Dictionary:
	var cl := map.cell(c)
	if tutorial and not tut_seen.has("sanctuary"):
		tut_seen["sanctuary"] = true
		queued_dialogs.push_front(_sanctuary_dialog(c))
		return flyuger("sanctuary")
	var choices: Array = []
	var text := "Тихое место: лампа горит ровно, в очаге тлеет бумага. Здесь можно прийти в себя."
	if not bool(cl.get("used", false)):
		choices.append({"text": "Отдохнуть: Ясность до максимума (%d)" % hero.max_clarity(), "action": "rest"})
	else:
		text += "\nВы уже отдыхали в этом святилище."
	choices.append_array(_paths_choice("sanctuary"))
	choices.append({"text": "Уйти"})
	return {"title": "Святилище", "portrait": "event_sanctuary", "text": text, "choices": choices}


# --- choices ---------------------------------------------------------------------

## Applies a choice from a dialog. Returns the next dialog or {}.
func choose(choice: Dictionary) -> Dictionary:
	if choice.has("disabled"):
		return {}
	var result := {}
	if choice.has("once"):
		tut_seen[String(choice["once"])] = true
	if choice.has("action"):
		result = _action(String(choice["action"]), choice)
	save_run()
	state_changed.emit()
	return result


func _action(action: String, choice: Dictionary) -> Dictionary:
	var data := String(choice.get("data", ""))
	match action:
		"fight":
			begin_debate(data, false)
		"boss":
			begin_debate(data, true, false, [], false, String(choice.get("opening", "")))
		"scene":
			return scene(data)
		"stairs":
			var to := map.stairs_partner(pos)
			prev_pos = to
			pos = to
			map.reveal(pos, 2)
			map.cells[pos]["visited"] = true
			refresh_reachable()
			add_log("Лестница выводит в далёкий зал.")
		"take_book":
			var parts := data.split("|")
			if hero.add_book(Books.make(parts[0], int(parts[1]))):
				add_log("На Полку: «%s» (%s)." % [GameData.book(parts[0]).get("name", ""), Books.QUALITY_NAMES[int(parts[1])].to_lower()])
		"replace_book":
			var parts := data.split("|")
			if hero.replace_book(int(parts[0]), Books.make(parts[1], int(parts[2]))):
				add_log("Книга заменена: «%s»." % GameData.book(parts[1]).get("name", ""))
		"rest":
			map.cells[pos]["used"] = true
			hero.clarity = hero.max_clarity()
			add_log("Святилище: Ясность восстановлена.")
			return _sanctuary_dialog(pos)
		"drop_book":
			var i := int(data)
			if i >= 0 and i < hero.shelf.size():
				add_log("С Полки убрана книга «%s»." % Books.title(hero.shelf[i]))
				hero.remove_book(i)
			return _sanctuary_dialog(pos)
		"branch":
			_resolve_branch(data)
		"paths":
			paths_request = true
			match data:
				"lair":
					after_paths = _lair_dialog(pos)
				"sanctuary":
					after_paths = _sanctuary_dialog(pos)
		"next_wing":
			tutorial = false
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.play("page")
			_enter_wing(wing + 1)
		"finale":
			begin_debate("librarian", true, true, [], false, String(choice.get("opening", "")))
		"ending":
			goto(SCENE_ENDING)
	return {}


# --- debates ---------------------------------------------------------------------

## `opening`: the argument chosen in the Guardian's pre-fight dialog ("argument" | "question" | "provoke").
func begin_debate(enemy_id: String, boss: bool, finale: bool = false, squad: Array = [], ambush: bool = false, opening: String = "") -> void:
	pending_debate = {"enemy": enemy_id, "boss": boss, "finale": finale, "squad": squad, "ambush": ambush, "opening": opening}
	save_run()
	goto(SCENE_DEBATE)


## v5 moves the tutorial opens after its halls (design/COMBAT_V5.md).
const V5_MOVES := ["question", "provoke", "rethink", "algorithm", "decrypt"]


func make_debate() -> Debate:
	var eid := String(pending_debate.get("enemy", "pilgrim_pawn"))
	var boss := bool(pending_debate.get("boss", false))
	var finale := bool(pending_debate.get("finale", false))
	var e := Combatant.from_enemy(eid, 0 if boss else wing)
	if finale:
		var ed: Dictionary = GameData.dict("endings").get(hero.branch, {})
		e.name = String(ed.get("librarian", e.name))
		var bc := Color(String(GameData.branch(hero.branch).get("color", "#111111")))
		e.color = bc.darkened(0.6)
	var d := Debate.new(hero.to_combatant(), e, dice, hero.branch)
	d.apply_paths(hero.fx())
	d.boss = boss
	d.finale = finale
	if boss:
		d.apply_opening(String(pending_debate.get("opening", "")))
	var tut := tutorial_debate()
	if tut == 1:
		d.locks = ["alibi", "sacrifice"] + V5_MOVES
		d.unlock_turn = {"alibi": 9999, "sacrifice": 9999, "question": 9999, "provoke": 9999, "rethink": 9999, "algorithm": 9999, "decrypt": 9999}
	elif tut == 3:
		d.locks = ["sacrifice"] + V5_MOVES
		d.unlock_turn = {"sacrifice": 3, "question": 9999, "provoke": 9999, "rethink": 9999, "algorithm": 9999, "decrypt": 9999}
	elif tutorial and not tut_seen.has("v5_moves"):
		# First debate after the tutorial halls: Вопрос, Провокация, Переосмысление open one per turn.
		tut_seen["v5_moves"] = true
		d.teach = true
		d.locks = V5_MOVES.duplicate()
		d.unlock_turn = {"question": 1, "provoke": 2, "rethink": 3, "algorithm": 4, "decrypt": 1}
	return d


## 1 = first tutorial debate (Довод only), 3 = second (Алиби, Жертва from turn 3), -1 = none.
func tutorial_debate() -> int:
	if not tutorial or pending_debate.is_empty():
		return -1
	return int(map.cell(pos).get("tutorial", -1))


## Applies a finished debate to the run. Returns {text, next}.
func finish_debate(d: Debate) -> Dictionary:
	var eid := String(pending_debate.get("enemy", ""))
	var boss := bool(pending_debate.get("boss", false))
	var finale := bool(pending_debate.get("finale", false))
	pending_debate = {}
	hero.absorb_combatant(d.hero)

	if d.outcome != "won" and _respawn(eid, finale):
		return {"text": "", "next": SCENE_MAP}
	if finale:
		_finish_run(d.outcome == "won", d.outcome, true, eid)
		return {"text": "", "next": SCENE_ENDING}
	if d.outcome != "won":
		_finish_run(false, "lost", false, eid)
		return {"text": String(GameData.dict("story").get("defeat", "")), "next": SCENE_ENDING}

	var e := GameData.enemy(eid)
	var lines: PackedStringArray = []
	last_victory = {"cell": pos, "enemy": eid}
	map.clear_cell(pos)
	if boss:
		hero.defeat_guardian()
		lines.append("Хранитель повержен: +%d к максимуму Ясности, Ясность восстановлена." % int(GameData.balance("guardian_bonus", 5)))
		lines.append(String(e.get("defeat", "")))
		var loot: Array = e.get("loot", [])
		if not loot.is_empty():
			queued_dialogs.append(decrypt_dialog(String(loot[0]), 0, "Трофей Хранителя.", 2))
		_after_boss(eid)
		if has_scene(eid + "_defeat"):
			queued_dialogs.push_front(scene(eid + "_defeat"))
	else:
		var rest := mini(hero.max_clarity() - hero.clarity, int(GameData.balance("win_heal", 3)))
		hero.clarity += rest
		var lost: Array = GameData.dict("story").get("enemy_lost", [])
		if not lost.is_empty():
			lines.append("%s: «%s»" % [String(e.get("name", "")), String(lost[absi(hash("%s|%d|lost" % [Hex.key(pos), seed_value])) % lost.size()])])
		lines.append("Спор выигран. +%d Ясности (передышка)." % rest)
		if dice.chance(float(GameData.balance("drop_chance", 0.3))):
			queued_dialogs.append(decrypt_dialog(random_book(), dice.d(20), "У побеждённого осталась зашифрованная книга."))
	lines.append_array(_grant_xp(d, boss))
	add_log(" ".join(lines))
	if not hero.paths_open:
		hero.paths_open = true
		var pt: Dictionary = GameData.dict("story").get("paths_open", {})
		queued_dialogs.append({"title": String(pt.get("title", "Пути")), "portrait": "flyuger",
			"text": String(pt.get("text", "")),
			"choices": [{"text": "Открыть пути (P)", "action": "paths"}, {"text": "Позже"}]})
	var res_choices: Array = [{"text": "Дальше"}]
	if hero.paths_open and hero.unspent() > 0:
		res_choices = [{"text": "Вложить очки пути (%d)" % hero.unspent(), "action": "paths"}, {"text": "Позже"}]
	queued_dialogs.push_front({"title": "Итог спора", "portrait": "event_result", "text": "\n".join(lines), "choices": res_choices})
	save_run()
	return {"text": "\n".join(lines), "next": SCENE_MAP}


## A lost debate costs one random book from the Shelf: the pawn wakes at the start of the current
## wing (beaten halls stay beaten, the winner keeps its hall) with full Clarity and keeps its Paths.
## A lost finale sends it back to the Black Hall door. With an empty Shelf the run ends (false).
func _respawn(enemy_id: String, finale: bool) -> bool:
	if hero.shelf.is_empty():
		return false
	var idx := dice.range_i(0, hero.shelf.size() - 1)
	var lost_title := Books.title(hero.shelf[idx])
	hero.remove_book(idx)
	hero.clarity = hero.max_clarity()
	var e := GameData.enemy(enemy_id)
	var st: Dictionary = GameData.dict("story").get("respawn", {})
	var left := hero.shelf.size()
	var text := String(st.get("text", "")).format({"enemy": String(e.get("name", "")), "book": lost_title, "left": left})
	if left == 0:
		text += "\n\n" + String(st.get("last", ""))
	add_log("Спор проигран: «%s» потеряна, пешка вернулась к началу крыла." % lost_title)
	if finale:
		var bh: Dictionary = GameData.dict("story").get("black_hall", {})
		queued_dialogs.append({"title": "Флюгер", "portrait": "flyuger", "text": text, "choices": [{"text": "Дальше"}]})
		queued_dialogs.append({"title": bh.get("title", ""), "text": bh.get("text", ""),
			"choices": [{"text": "Войти в Чёрный Зал", "action": "finale"}]})
	else:
		pos = map.start
		prev_pos = pos
		refresh_reachable()
		queued_dialogs.push_front({"title": String(st.get("title", "Нить оборвалась")), "portrait": "flyuger", "text": text,
			"choices": [{"text": "Начать крыло заново"}]})
	save_run()
	return true


## Experience of a won debate goes to the shared Paths pool (a Guardian adds a bonus); the player
## spends the points on any branch. Returns lines for the result dialog.
func _grant_xp(d: Debate, boss: bool) -> PackedStringArray:
	var gain := d.xp_total()
	if boss:
		gain += int(GameData.path_xp("guardian", 15))
	var out: PackedStringArray = []
	if gain <= 0:
		return out
	var got := hero.add_xp(gain)
	out.append("+%d опыта%s." % [gain, (" (+%d очко пути, P)" % got) if got > 0 else ""])
	return out


func _after_boss(_eid: String) -> void:
	var fl := flyuger("after_wing%d" % wing)
	match wing:
		4:
			var st: Dictionary = GameData.dict("story").get("black_hall", {})
			# The endings follow a branch: without an evolution the hero leans to the most used one.
			if hero.branch == "":
				hero.branch = hero.dominant_branch()
			hero.evolve("king")
			if not (fl["pages"] as Array).is_empty():
				queued_dialogs.append(fl)
			var enter := {"text": "Войти в Чёрный Зал", "action": "finale"}
			if has_scene("librarian_intro"):
				enter = {"text": "Войти в Чёрный Зал", "action": "scene", "data": "librarian_intro"}
			queued_dialogs.append({"title": st.get("title", ""), "text": st.get("text", ""), "choices": [enter]})
			return
	if not (fl["pages"] as Array).is_empty():
		queued_dialogs.append(fl)
	queued_dialogs.append({"title": "Дальше вглубь", "text": "Перед вами лестница в следующее крыло.",
		"choices": [{"text": "Спуститься", "action": "next_wing"}]})


func branch_dialog() -> Dictionary:
	var st: Dictionary = GameData.dict("story").get("branch_choice", {})
	var choices: Array = []
	for b: String in GameData.branch_ids():
		var br := GameData.branch(b)
		choices.append({"text": "%s · %s\n%s" % [br.get("name", b), br.get("subtitle", ""), br.get("rule", "")],
			"action": "branch", "data": b})
	return {"title": st.get("title", ""), "text": st.get("text", ""), "choices": choices}


func _resolve_branch(branch_id: String) -> void:
	if not hero.choose_branch(branch_id):
		return
	var br := GameData.branch(branch_id)
	add_log("Выбрана ветка: %s." % br.get("name", ""))
	queued_dialogs.push_front({"title": String(hero.piece_info().get("name", "")),
		"text": "Вы становитесь фигурой «%s». %s\n\nПравило ветки: %s" % [hero.piece_info().get("name", ""), br.get("desc", ""), br.get("rule", "")],
		"choices": [{"text": "Дальше"}]})


## Ending cutscene: `beats` ({who, expr, text, fx}, see EndingScreen) from endings.json by branch
## (a won finale opens with story.json "finale_win"), or story.json "defeat_scene" for a run lost
## before the Black Hall. `lines` keeps the plain texts.
func _finish_run(won: bool, outcome: String, finale: bool, enemy_id: String = "") -> void:
	var st: Dictionary = GameData.dict("story")
	var ed: Dictionary = GameData.dict("endings").get(hero.branch, {})
	var beats: Array = []
	var title := ""
	if not finale:
		var ds: Dictionary = st.get("defeat_scene", {})
		beats = (ds.get("beats", []) as Array).duplicate()
		title = String(ds.get("title", ""))
		if beats.is_empty():
			beats = [{"who": "", "text": String(st.get("defeat", ""))}]
	else:
		if won:
			beats.append_array(st.get("finale_win", []))
		beats.append_array(ed.get("win" if won else "lose", []))
		title = String(ed.get("win_title" if won else "lose_title", ""))
	var lines: Array = []
	for b: Variant in beats:
		lines.append(String((b as Dictionary).get("text", "")) if b is Dictionary else String(b))
	Meta.record_run(hero.branch, won, hero.shelf)
	ending = {"won": won, "branch": hero.branch, "outcome": outcome, "lines": lines, "beats": beats, "title": title,
		"finale": finale, "enemy": enemy_id, "piece": hero.piece, "hero_name": String(hero.piece_info().get("name", "Пешка")),
		"wing": wing, "guardians": hero.guardians, "books": hero.shelf.size(), "perks": hero.perks.size(), "earned": hero.earned}
	abandon_run()


# --- save ------------------------------------------------------------------------

func save_run() -> void:
	if not active or suppress_scenes:  # tests never touch the player's save
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"v": SAVE_VERSION, "seed": seed_value, "rng_state": str(dice.rng.state), "wing": wing, "turn": turn,
		"tutorial": tutorial, "tut_seen": tut_seen,
		"pos": Hex.key(pos), "prev_pos": Hex.key(prev_pos), "hero": hero.to_dict(), "map": map.to_dict(),
		"pending_debate": pending_debate, "queued": queued_dialogs, "log": log_lines,
	}))


func has_save() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d is Dictionary and int(d.get("v", 0)) == SAVE_VERSION


func load_run() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	seed_value = int(d["seed"])
	dice = Dice.new(seed_value)
	dice.rng.state = int(String(d.get("rng_state", "0")))
	wing = int(d["wing"])
	turn = int(d["turn"])
	tutorial = bool(d.get("tutorial", false))
	tut_seen = d.get("tut_seen", {})
	pos = Hex.parse(String(d["pos"]))
	prev_pos = Hex.parse(String(d["prev_pos"]))
	hero = Hero.from_dict(d["hero"])
	map = HexMap.from_dict(d["map"])
	pending_debate = d.get("pending_debate", {})
	queued_dialogs = d.get("queued", [])
	log_lines = d.get("log", [])
	refresh_reachable()
	ending = {}
	active = true
	_repair_progression()
	return true


## Kept for old hooks: the branch and the evolution now come from the Paths, nothing to repair.
func _repair_progression() -> void:
	pass


func continue_scene() -> String:
	return SCENE_DEBATE if not pending_debate.is_empty() else SCENE_MAP


# --- Flyuger (companion, tutorial) -------------------------------------------------

## Dialog spoken by the Flyuger: lines from story.json "tutorial".<key>, one page per line.
func flyuger(key: String) -> Dictionary:
	var lines: Array = (GameData.dict("story").get("tutorial", {}) as Dictionary).get(key, [])
	var pages: Array = []
	for l: Dictionary in lines:
		pages.append({"text": String(l.get("text", "")), "expr": String(l.get("expr", "neutral")),
			"hero_expr": String(l.get("hero", "neutral"))})
	return {"title": "Флюгер", "speaker": "flyuger", "expr": String(pages[0]["expr"]) if not pages.is_empty() else "neutral",
		"pages": pages, "text": String(pages[0]["text"]) if not pages.is_empty() else "", "choices": [{"text": "Дальше"}]}


## Scripted dialog from story.json "scenes".<id>: pages spoken by `speaker`, choices that lead to
## other scenes ("action": "scene") or start a fight. A choice with "once" hides after it was
## picked (tut_seen), one with "branch" shows only on that branch.
func has_scene(id: String) -> bool:
	return (GameData.dict("story").get("scenes", {}) as Dictionary).has(id)


func scene(id: String) -> Dictionary:
	var sc: Dictionary = (GameData.dict("story").get("scenes", {}) as Dictionary).get(id, {})
	if sc.is_empty():
		return {}
	var pages: Array = []
	# "hero" on a page (or on the whole scene) is the listening hero's face.
	var hero_expr := String(sc.get("hero", "neutral"))
	for pg: Dictionary in sc.get("pages", []):
		pages.append({"text": String(pg.get("text", "")), "expr": String(pg.get("expr", "neutral")),
			"hero_expr": String(pg.get("hero", hero_expr))})
	var choices: Array = []
	for ch: Dictionary in sc.get("choices", []):
		if ch.has("once") and tut_seen.has(String(ch["once"])):
			continue
		if ch.has("branch") and hero != null and String(ch["branch"]) != hero.branch:
			continue
		choices.append(ch.duplicate())
	return {"title": String(sc.get("title", "")), "speaker": String(sc.get("speaker", "")),
		"expr": String(pages[0]["expr"]) if not pages.is_empty() else "neutral", "hero_expr": hero_expr,
		"pages": pages, "text": String(pages[0]["text"]) if not pages.is_empty() else "", "choices": choices}


## Wraps a hall dialog with the Flyuger's lines before (`before`) and after (`after`).
func _with_flyuger(d: Dictionary, before: String, after: String) -> Dictionary:
	if after != "":
		queued_dialogs.push_front(flyuger(after))
	if before == "":
		return d
	queued_dialogs.push_front(d)
	return flyuger(before)


## Line for the current tutorial debate, if any: key in story.json "tutorial" or "".
func tutorial_line(d: Debate) -> String:
	match tutorial_debate():
		1:
			if d.turn == 1:
				return "spor1_start"
			var nx: Array = d.next_intents()
			if not nx.is_empty() and String(nx[0].get("t", "")) == "windup":
				return "spor1_windup"
		3:
			if d.turn == 1:
				return "spor2_start"
			if d.turn == 3:
				return "spor2_sacrifice"
	if d.teach:
		match d.turn:
			1:
				return "spor3_question"
			2:
				return "spor3_provoke"
			3:
				return "spor3_rethink"
			4:
				return "spor3_algorithm"
	if tutorial and d.first_status_turn > 0 and d.turn == d.first_status_turn:
		return "spor_decrypt"
	return ""
