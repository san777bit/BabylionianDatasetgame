extends Node
## Smoke test with autoloads (v3): plays whole runs through Game with the bot (no scene switches),
## checks the run-level rules (Decryption, branch choice, sanctuary, squads, Heir), then opens
## every screen and presses its main buttons. Run:
##   godot --headless --path . res://tests/smoke_run.tscn

const SimTool := preload("res://tools/simulate.gd")

var failures := 0
var _branch_pick := ["rationalism", "skepticism", "absurdism"]


func _ready() -> void:
	Game.suppress_scenes = true
	Meta.persist = false
	Settings.persist = false
	Meta.reset()
	run_rules()
	run_respawn()
	var wins := 0
	var ended := 0
	for s in [11, 22, 33, 44, 55, 66, 77, 88, 99]:
		var r := play_run(s)
		ended += 1
		if r.begins_with("WIN"):
			wins += 1
		print("seed %d: %s" % [s, r])
	print("bot runs: %d finished, %d won" % [ended, wins])
	check(Meta.runs == ended, "every run was recorded in Meta")
	await screens()
	Game.abandon_run()
	print("smoke: %d failures" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	if not cond:
		failures += 1
		print("FAIL: ", what)


# --- run-level rules -------------------------------------------------------------

func run_rules() -> void:
	Game.start_new_run(5)
	check(Game.hero.shelf.size() == 1 and Game.hero.max_clarity() == 30 and Game.hero.piece == "pawn", "fresh pawn: 1 book, 30 Clarity")
	# Decryption.
	var junk := Game.decrypt_dialog("pocket_logic", 3)
	check(int(junk["die"]) == 3 and junk["tag"] == "Шум", "d20 3 decrypts to junk")
	var normal := Game.decrypt_dialog("pocket_logic", 10)
	var strong := Game.decrypt_dialog("pocket_logic", 17)
	var rare := Game.decrypt_dialog("pocket_logic", 20)
	check(normal["tag"] == "Обычная" and strong["tag"] == "Сильная" and rare["tag"] == "Редкая", "decryption tags by d20")
	var take: Dictionary = (strong["choices"] as Array)[0]
	check(take["action"] == "take_book" and String(take["data"]) == "pocket_logic|2", "take the decrypted book")
	Game.choose(take)
	check(Game.hero.shelf.size() == 2 and int(Game.hero.shelf[1]["q"]) == 2, "the book lands on the shelf with its quality")
	while Game.hero.shelf.size() < Hero.SHELF_MAX:
		Game.hero.add_book(Books.make("great_index", 1))
	var full := Game.decrypt_dialog("happy_stone", 20)
	check(String((full["choices"] as Array)[0]["action"]) == "replace_book" and (full["choices"] as Array).size() == Hero.SHELF_MAX + 1, "full shelf: choose a book to replace or discard")
	Game.choose((full["choices"] as Array)[1])
	check(Game.hero.shelf.size() == Hero.SHELF_MAX and Game.hero.shelf[1]["id"] == "happy_stone" and int(Game.hero.shelf[1]["q"]) == 3, "replace keeps five books")
	# Sanctuary: restore to max, remove a book.
	Game.hero.clarity = 5
	Game.pos = Game.map.cells_of("sanctuary")[0]
	if Game.tutorial:
		var intro := Game._sanctuary_dialog(Game.pos)
		check(String(intro.get("speaker", "")) == "flyuger", "tutorial: Flyuger explains the sanctuary first")
		Game.queued_dialogs.clear()
	var sd := Game._sanctuary_dialog(Game.pos)
	var has_rest := false
	for ch: Dictionary in sd["choices"]:
		has_rest = has_rest or ch.get("action", "") == "rest"
	check(has_rest, "sanctuary offers rest")
	var after_rest := Game.choose({"action": "rest"})
	check(Game.hero.clarity == Game.hero.max_clarity(), "rest restores Clarity to the maximum")
	var rest_again := false
	for ch: Dictionary in after_rest["choices"]:
		rest_again = rest_again or ch.get("action", "") == "rest"
	check(not rest_again, "a sanctuary rests once")
	Game.choose({"action": "drop_book", "data": "0"})
	check(Game.hero.shelf.size() == Hero.SHELF_MAX - 1, "sanctuary removes a book")
	Game.abandon_run()
	# Paths replace the branch choice: no dialog after Wing I, no automatic Queen after Wing II.
	Game.start_new_run(6)
	Game.hero.defeat_guardian()
	Game._after_boss("rook_archivist")
	var bd := false
	for qd: Dictionary in Game.queued_dialogs:
		bd = bd or qd.get("title", "") == "Выбор ветки"
	check(not bd and Game.hero.branch == "", "no branch dialog after the Wing I Guardian")
	Game.wing = 2
	Game._after_boss("bishop_commentator")
	check(Game.hero.piece == "pawn", "no automatic Queen after Wing II")
	# The first won debate opens the Paths and offers to look at them.
	Game.queued_dialogs.clear()
	Game.pending_debate = {"enemy": "bully", "boss": false}
	var fd := Game.make_debate()
	fd.start()
	fd.forced_rolls = [20, 20, 20, 20, 20, 20, 20, 20]
	var fg := 0
	while not fd.over and fg < 30:
		fg += 1
		fd.act("argument")
	check(fd.outcome == "won" and int(fd.xp_gain.get("rationalism", 0)) > 0, "Доводы give Rationalism experience")
	Game.finish_debate(fd)
	var po := false
	for qd: Dictionary in Game.queued_dialogs:
		for ch: Dictionary in qd.get("choices", []):
			po = po or String(ch.get("action", "")) == "paths"
	check(Game.hero.paths_open and po, "first win opens the Paths")
	check(Game.hero.xp > 0 or Game.hero.earned > 0, "experience reaches the hero")
	Game.hero.points = 3
	check(Game.hero.take("absurdism", "top") and Game.hero.take("absurdism", "b1") and Game.hero.take("absurdism", "evo"), "absurdism to the evolution")
	check(Game.hero.branch == "absurdism" and Game.hero.piece == "knight", "evolution makes a knight")
	check(Game.hero.node_state("rationalism", "evo") == "closed", "one evolution per run")
	Game.wing = 4
	Game._after_boss("queen_censor")
	check(Game.hero.piece == "king", "after Wing IV the pawn becomes a king")
	Game.abandon_run()
	# Heir: a defeat leaves the shelf, the next run starts with the chosen book.
	Meta.heir_pool = [Books.make("great_index", 2), Books.make("happy_stone", 0)]
	var heir := Meta.take_heir(0)
	Game.start_new_run(7, heir)
	check(Game.hero.shelf.size() == 2 and Game.hero.shelf[1]["id"] == "great_index" and int(Game.hero.shelf[1]["q"]) == 2, "Heir book starts on the shelf")
	Game.abandon_run()
	run_scenes()


## Death (2026-12-05): a lost debate costs a book and restarts the wing; an empty Shelf ends the run.
func run_respawn() -> void:
	# A lost debate with books on the Shelf: one book is gone, the pawn is back at the wing start.
	Game.start_new_run(4242, {}, false)
	Game.queued_dialogs = []
	Game.hero.add_book(Books.make("pocket_logic", 2))
	var books_before := Game.hero.shelf.size()
	Game.pos = Game.map.lair
	Game.pending_debate = {"enemy": "rook_archivist", "boss": true}
	var ld := Game.make_debate()
	ld.hero.clarity = 0
	ld.over = true
	ld.outcome = "lost"
	var lres := Game.finish_debate(ld)
	check(lres["next"] == Game.SCENE_MAP and Game.ending.is_empty(), "a lost debate sends the pawn back to the map")
	check(Game.hero.shelf.size() == books_before - 1 and Game.pos == Game.map.start, "a lost debate costs a book and returns to the wing start")
	check(Game.hero.clarity == Game.hero.max_clarity() and Game.map.cell(Game.map.lair).get("type", "") == "lair", "full Clarity, the Guardian still waits")
	Game.hero.shelf.clear()
	Game.pending_debate = {"enemy": "bully", "boss": false}
	var ld2 := Game.make_debate()
	ld2.over = true
	ld2.outcome = "lost"
	check(Game.finish_debate(ld2)["next"] == Game.SCENE_ENDING and not Game.ending.is_empty(), "a lost debate with an empty Shelf ends the run")
	# Unspent points: the lair offers to spend them first.
	Game.start_new_run(4243, {}, false)
	Game.hero.paths_open = true
	Game.hero.points = 2
	var lair_texts := ((Game._lair_dialog(Game.map.lair)["choices"] as Array).map(func(c: Dictionary) -> String: return String(c.get("action", ""))))
	check(lair_texts.has("paths"), "the lair offers to spend unspent points")
	Game.abandon_run()
	Meta.reset()  # the empty-Shelf loss above counted as a run


## Scripted dialogs (story.json "scenes", design/DIALOGUES.md).
func run_scenes() -> void:
	var scenes: Dictionary = GameData.dict("story").get("scenes", {})
	for id: String in scenes:
		check(not (scenes[id]["pages"] as Array).is_empty() and not (scenes[id]["choices"] as Array).is_empty(), "scene %s has pages and choices" % id)
		for ch: Dictionary in scenes[id]["choices"]:
			if String(ch.get("action", "")) == "scene":
				check(scenes.has(String(ch["data"])), "scene %s leads to %s" % [id, ch["data"]])
	for eid in ["rook_archivist", "bishop_commentator", "knight_heretic", "queen_censor", "librarian"]:
		for part in ["_intro", "_phase", "_defeat"]:
			check(scenes.has(eid + part), "Guardian scene %s%s" % [eid, part])
		var ft: Dictionary = (GameData.dict("story").get("fight_talk", {}) as Dictionary).get(eid, {})
		for key in ["argument", "question", "provoke", "alibi", "rethink", "sacrifice", "nonsense", "revelation"]:
			check(not (ft.get(key, []) as Array).is_empty(), "fight talk %s.%s" % [eid, key])
	# Intro: the Flyuger's menu hides answered questions.
	Game.start_new_run(8, {}, true)
	var intro: Dictionary = Game.queued_dialogs[0]
	check(String(intro["speaker"]) == "flyuger" and (intro["choices"] as Array).size() == 3, "intro: Flyuger with three questions")
	var why := Game.choose((intro["choices"] as Array)[0])
	var why_a := Game.choose((why["choices"] as Array)[0])
	var menu := Game.choose((why_a["choices"] as Array)[0])
	check((menu["choices"] as Array).size() == 2, "intro menu drops the answered question")
	# Lair: the weak-spot Вопрос starts the Guardian in Stupor.
	var lair := Game._lair_dialog(Game.map.lair)
	check(String((lair["choices"] as Array)[0]["action"]) == "scene", "lair leads into the Guardian's talk")
	var talk := Game.choose((lair["choices"] as Array)[0])
	check((talk["choices"] as Array).size() == 3, "three arguments before the Guardian fight")
	var reply := Game.choose((talk["choices"] as Array)[1])
	Game.choose((reply["choices"] as Array)[0])
	check(String(Game.pending_debate.get("opening", "")) == "question", "argument choice reaches the debate")
	var d := Game.make_debate()
	d.start()
	check(d.stun_turns == 1 and not d.can_stun(), "weak-spot Вопрос: Stupor on the first turn")
	Game.pending_debate = {}
	# Finale phase answers follow the branch.
	Game.hero.choose_branch("skepticism")
	check((Game.scene("librarian_phase")["choices"] as Array).size() == 1, "Разиэль phase II: one answer for the branch")
	check(Game.thesis(Game.pos) != "", "common opponents open with a thesis")
	Game.abandon_run()


# --- full bot runs ---------------------------------------------------------------

func play_run(seed_value: int) -> String:
	var heir := Meta.take_heir(0) if Meta.has_heir() and seed_value % 2 == 0 else {}
	Game.start_new_run(seed_value, heir, seed_value % 3 != 0)
	Meta.heir_pool = []
	var steps := 0
	var debates := 0
	var max_wing := 1
	var trail: Array = []
	while Game.ending.is_empty() and steps < 2500:
		steps += 1
		max_wing = maxi(max_wing, Game.wing)
		if not Game.pending_debate.is_empty():
			debates += 1
			var d := Game.make_debate()
			d.start()
			var g := 0
			while not d.over and g < 200:
				g += 1
				SimTool._policy(d)
			check(d.over, "debate over (seed %d)" % seed_value)
			trail.append("%s:%s" % [String(Game.pending_debate["enemy"]).left(8), d.outcome.left(3)])
			Game.finish_debate(d)
			_spend_points()
			continue
		if not Game.queued_dialogs.is_empty():
			_play_dialog(Game.queued_dialogs.pop_front())
			continue
		if Game.reachable.is_empty():
			check(false, "nowhere to go (seed %d)" % seed_value)
			break
		_play_dialog(Game.move_to(_pick_target()))
	check(not Game.ending.is_empty(), "run %d ended (steps %d, wing %d)" % [seed_value, steps, Game.wing])
	print("   ", " ".join(PackedStringArray(trail.slice(-12))))
	var won := bool(Game.ending.get("won", false))
	if not won:
		check(Meta.has_heir() or Game.hero.shelf.is_empty(), "a defeat leaves an Heir pool (seed %d)" % seed_value)
	return "%s wing %d, %s, debates %d, steps %d, piece %s, branch %s, guardians %d, perks %d %s" % ["WIN" if won else "LOSS", max_wing,
		Game.ending.get("outcome", "?"), debates, steps, Game.ending.get("piece", "?"), Game.ending.get("branch", "?"), int(Game.ending.get("guardians", 0)), int(Game.ending.get("perks", 0)), str(Game.ending.get("earned", {}))]


func _pick_target() -> Vector2i:
	# Fill the shelf first, rest when hurt, then head for the lair.
	var hurt := Game.hero.clarity < Game.hero.max_clarity() * 0.6
	var goal := Game.map.lair
	var want_books := Game.hero.shelf.size() < Hero.SHELF_MAX and Game.turn < 22 + 8 * Game.wing
	var near := 999
	for c: Vector2i in Game.map.cells:
		var t := Game.map.type_at(c)
		var wanted := (want_books and t == "shelf") or (hurt and t == "sanctuary" and not bool(Game.map.cell(c).get("used", false)))
		if wanted and Hex.distance(c, Game.pos) < near:
			near = Hex.distance(c, Game.pos)
			goal = c
	var dist := Game.map.bfs(goal)
	var best: Vector2i = Game.reachable.keys()[0]
	var best_score := 99999.0
	for c: Vector2i in Game.reachable:
		var score := float(dist.get(c, 500))
		var t := Game.map.type_at(c)
		if t == "lair" and goal != Game.map.lair:
			score += 60
		if t == "encounter" and goal != c and goal != Game.map.lair:
			score += 3
		score += randf() * 3.0
		if score < best_score:
			best_score = score
			best = c
	return best


## Bot: spends every point in its branch down the tree (the evolution branch, else the most used).
## The bot puts every point into one branch per seed, down to the Queen, then the rest.
func _spend_points() -> void:
	var h := Game.hero
	var order: Array = Hero.BRANCH_PIECES.keys()
	var main := String(order[absi(Game.seed_value) % order.size()])
	order.erase(main)
	order.push_front(main)
	for b: String in order:
		for slot: String in ["top", "a1", "evo", "a2", "queen", "b1", "b2"]:
			h.take(b, slot)


func _play_dialog(d: Dictionary) -> void:
	var guard := 0
	while not d.is_empty() and guard < 30 and Game.pending_debate.is_empty():
		guard += 1
		var choices: Array = d.get("choices", [])
		if choices.is_empty():
			return
		var pick: Dictionary = choices[0]
		var title := String(d.get("title", ""))
		if title == "Святилище":
			pick = choices.back()
			for ch: Dictionary in choices:
				if String(ch.get("action", "")) == "rest":
					pick = ch
		elif title == "Дешифровка":
			pick = choices[0] if Game.hero.shelf.size() < Hero.SHELF_MAX else choices.back()
			if Game.hero.shelf.size() >= Hero.SHELF_MAX and String(d.get("tag", "")) in ["Сильная", "Редкая"]:
				pick = _weakest_replace(choices)
		else:
			for ch: Dictionary in choices:
				if String(ch.get("action", "")) in ["boss", "fight", "squad", "next_wing", "finale", "stairs"]:
					pick = ch
					break
			if title == "Выбор ветки":
				pick = choices[Game.seed_value % choices.size()]
		d = Game.choose(pick)


func _weakest_replace(choices: Array) -> Dictionary:
	var weakest := 0
	var weakest_q := 9
	for i in Game.hero.shelf.size():
		var q := Books.quality(Game.hero.shelf[i])
		if q < weakest_q:
			weakest_q = q
			weakest = i
	return choices[weakest]


# --- screens ---------------------------------------------------------------------

func screens() -> void:
	Meta.heir_pool = [Books.make("great_index", 2), Books.make("happy_stone", 0)]
	Game.start_new_run(777)
	Meta.heir_pool = [Books.make("great_index", 2), Books.make("happy_stone", 0)]
	var menu: Control = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._endings()
	menu._new_run()
	await get_tree().process_frame
	menu._pick_heir(1)
	check(menu.heir_idx == 1, "heir choice in the new run screen")
	menu._pick_heir(-1)
	menu._main()
	await get_tree().process_frame
	menu.queue_free()
	Meta.heir_pool = []

	var map: Control = load("res://src/ui/map_screen.tscn").instantiate()
	add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame
	check(map.dialog.visible, "map shows queued awakening dialog")
	var guard := 0
	while map.dialog.visible and guard < 20:
		guard += 1
		map.dialog._on_choice({"text": "Дальше"})
		for i in 15:
			await get_tree().process_frame
	check(not map.dialog.visible, "dialogs close (fade-out)")
	# VN input: nothing in the dialog but buttons catches the mouse (the text box used to eat
	# clicks), so a click on the box reaches the overlay; it finishes the typing, the next one
	# turns the page; choices appear only on the last page and a click past them picks nothing.
	map.dialog.show_dialog({"speaker": "flyuger", "pages": [{"text": "Первая страница, довольно длинная."}, {"text": "Вторая."}],
		"choices": [{"text": "A", "action": "scene", "data": "__none__"}, {"text": "B", "action": "scene", "data": "__none__"}]})
	await get_tree().process_frame
	var at: Vector2 = (map.dialog._box as Control).get_global_rect().get_center()
	var catcher: Control = null
	for n: Node in map.dialog.find_children("*", "Control", true, false):
		var c := n as Control
		if c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(at):
			catcher = c
	check(catcher == null, "no control inside the dialog swallows a click on the text box")
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	map.dialog._gui_input(e)
	check(map.dialog._talk_text.visible_ratio == 1.0 and map.dialog._page == 0, "click shows the page at once")
	map.dialog._gui_input(e)
	check(map.dialog._page == 1, "second click turns the page")
	map.dialog._skip_talk()
	await get_tree().process_frame
	check(map.dialog._talk_choices.get_child_count() == 2, "choices in a column on the last page")
	map.dialog._advance_talk()
	check(map.dialog.visible and map.dialog._talk_choices.get_child_count() == 2, "click past real choices picks nothing")
	map.dialog.visible = false
	# Decryption popup and branch choice dialog render.
	map.dialog.show_dialog(Game.decrypt_dialog("pocket_logic", 17))
	await get_tree().process_frame
	check(map.dialog.visible, "decryption popup shows")
	map.dialog.visible = false
	# Paths screen renders with points to spend and takes a node.
	Game.hero.paths_open = true
	Game.hero.points = 1
	map._open_paths()
	await get_tree().process_frame
	check(map.paths_overlay.visible, "Paths screen opens")
	map.paths_overlay._on_node("skepticism", "top")
	check(Game.hero.has_perk("skepticism", "top"), "Paths screen takes a node")
	map.paths_overlay._close()
	check(not Game.reachable.is_empty(), "lit halls to walk to without a roll")
	if not Game.reachable.is_empty():
		var before := Game.turn
		await map._on_cell(Game.reachable.keys()[0])
		check(Game.turn == before + 1 and not map.view.busy, "hop animation finished and turn advanced")
	map.dialog.visible = false
	map.view.hover = Game.pos
	check(map.view.hover_text() != "", "hover text")
	map.queue_free()
	await get_tree().process_frame

	# Debate screen: Довод, Алиби, Жертва through the UI (Rationalism: Straight line).
	Game.hero.choose_branch("rationalism")
	Game.pending_debate = {"enemy": "knight_heretic", "boss": true, "finale": false}
	var deb: Control = load("res://src/ui/debate_screen.tscn").instantiate()
	add_child(deb)
	await get_tree().process_frame
	check(not deb.deb.next_intents().is_empty(), "debate screen shows the next intent")
	deb._on_sacrifice_open()
	await get_tree().process_frame
	deb._on_sacrifice(0)
	var g := 0
	while not deb.deb.over and g < 150:
		g += 1
		deb._on_act("alibi" if g % 3 == 0 else "argument")
		await get_tree().process_frame
	check(deb.deb.over, "UI debate reached an outcome: %s" % deb.deb.outcome)
	await get_tree().process_frame
	deb.queue_free()

	Game.hero.clarity = Game.hero.max_clarity()
	Game.pending_debate = {"enemy": "librarian", "boss": true, "finale": true, "squad": [], "ambush": false}
	var fin: Control = load("res://src/ui/debate_screen.tscn").instantiate()
	add_child(fin)
	await get_tree().process_frame
	g = 0
	while not fin.deb.over and g < 200:
		g += 1
		fin._on_act("argument" if g % 2 == 0 else "alibi")
	await get_tree().process_frame
	check(fin.deb.over, "finale reached an outcome: %s" % fin.deb.outcome)
	fin._on_finish()
	fin.queue_free()
	var end: Control = load("res://src/ui/ending_screen.tscn").instantiate()
	add_child(end)
	await get_tree().process_frame
	check(not Game.ending.is_empty(), "ending recorded")
	end.queue_free()
	await get_tree().process_frame
