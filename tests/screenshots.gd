extends Node
## Renders each screen in a real window and saves PNGs to res://.shots (not headless).
##   godot --path . res://tests/screenshots.tscn

func _ready() -> void:
	Game.suppress_scenes = true
	Meta.persist = false
	Settings.persist = false
	DirAccess.make_dir_recursive_absolute("res://.shots")
	Game.start_new_run(4242)
	await _shot("res://src/ui/main_menu.tscn", "menu", func(n: Node) -> void: pass, 1.6)
	await _shot("res://src/ui/main_menu.tscn", "new_run", func(n: Node) -> void: n._new_run(), 0.8)
	await _shot("res://src/ui/main_menu.tscn", "settings", func(n: Node) -> void: n._settings(), 0.8)
	await _shot("res://src/ui/map_screen.tscn", "map_dialog", func(n: Node) -> void: pass, 1.5)
	Game.queued_dialogs.clear()
	await _shot("res://src/ui/map_screen.tscn", "map", func(n: Node) -> void:
		n.dialog.visible = false, 1.2)
	await _shot("res://src/ui/map_screen.tscn", "map_hop", func(n: Node) -> void:
		n.dialog.visible = false
		if not Game.reachable.is_empty():
			n._on_cell(Game.reachable.keys().back()), 0.9)
	# Paths: Rationalism to the Rook with a point left, a started Skepticism, closed lower trees.
	var h: Hero = Game.hero
	var keep := h.to_dict()
	h.paths_open = true
	h.points = 5
	for s: String in ["top", "b1", "evo"]:
		h.take("rationalism", s)
	h.take("skepticism", "top")
	h.xp = 22
	h.earned = 4
	await _shot("res://src/ui/map_screen.tscn", "paths", func(n: Node) -> void:
		n.dialog.visible = false
		n._open_paths(), 0.8)
	Game.hero = Hero.from_dict(keep)
	await _shot("res://src/ui/map_screen.tscn", "decrypt", func(n: Node) -> void:
		n.dialog.show_dialog(Game.decrypt_dialog(Game.random_book(), 17)), 1.3)
	# Full Shelf: the card stretches down for the replace choices.
	var shelf0: Array = Game.hero.shelf.duplicate()
	while Game.hero.shelf.size() < Hero.SHELF_MAX:
		Game.hero.shelf.append(Books.make("pocket_logic", 1))
	await _shot("res://src/ui/map_screen.tscn", "decrypt_full", func(n: Node) -> void:
		n.dialog.show_dialog(Game.decrypt_dialog("doubt_manual", 20)), 1.3)
	Game.hero.shelf = shelf0
	await _shot("res://src/ui/map_screen.tscn", "lair_dialog", func(n: Node) -> void:
		n.dialog.show_dialog(Game._lair_dialog(Game.map.lair)), 1.0)
	await _shot("res://src/ui/map_screen.tscn", "boss_talk", func(n: Node) -> void:
		n.dialog.show_dialog(Game.scene("knight_heretic_arg3"))
		n.dialog._skip_talk(), 1.0)
	await _shot("res://src/ui/map_screen.tscn", "intro_talk", func(n: Node) -> void:
		n.dialog.show_dialog(Game.scene("intro_why"))
		n.dialog._skip_talk(), 1.0)
	var tut := Game.tutorial
	Game.tutorial = false
	await _shot("res://src/ui/map_screen.tscn", "sanctuary_dialog", func(n: Node) -> void:
		n.dialog.show_dialog(Game._sanctuary_dialog(Game.pos)), 1.4)
	Game.tutorial = tut
	for c: Vector2i in Game.map.cells:
		if int(Game.map.cell(c).get("tutorial", -1)) == 1:
			Game.pos = c
	Game.pending_debate = {"enemy": "bully", "boss": false, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "debate_tutorial", func(n: Node) -> void: pass, 1.5)
	# First debate after the tutorial halls: the v5 moves open with Flyuger lines.
	for c: Vector2i in Game.map.cells:
		if int(Game.map.cell(c).get("tutorial", -1)) == -1:
			Game.pos = c
			break
	Game.tut_seen.erase("v5_moves")
	Game.pending_debate = {"enemy": "shieldbearer", "boss": false, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "debate_teach", func(n: Node) -> void:
		n._on_fan("sword"), 1.5)
	Game.tutorial = false
	Game.pending_debate = {"enemy": "arsonist", "boss": false, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "debate", func(n: Node) -> void:
		n.deb.forced_rolls = [12, 16]
		n._on_act("provoke")
		n._on_act("question")
		n._on_fan("sword"), 2.0)
	# Statuses on both sides: rings around the bases, chips under Clarity.
	Game.pending_debate = {"enemy": "babbler", "boss": false, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "debate_status", func(n: Node) -> void:
		n.deb.forced_rolls = [12, 16]
		n._on_act("provoke")
		n._on_act("algorithm")
		n.deb.muddle_turns = 2
		n.deb.stun_turns = 2
		n._marks()
		n._on_fan("shield"), 9.0)
	Game.pending_debate = {"enemy": "arsonist", "boss": false, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "debate_ink_fly", func(n: Node) -> void:
		n._on_act("argument"), 0.97)
	await _shot("res://src/ui/debate_screen.tscn", "debate_ink", func(n: Node) -> void:
		n._on_act("argument"), 1.05)
	Game.pending_debate = {"enemy": "knight_heretic", "boss": true, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "debate_boss", func(n: Node) -> void:
		n._on_act("alibi")
		n._on_fan("shield"), 1.0)
	# Scribe desk look per wing (Desk.LOOKS).
	var wing0 := Game.wing
	var pd: Dictionary = Game.pending_debate
	for w in [2, 3, 4]:
		Game.wing = w
		Game.pending_debate = {"enemy": "arsonist", "boss": false, "finale": false}
		await _shot("res://src/ui/debate_screen.tscn", "desk_w%d" % w, func(n: Node) -> void: pass, 0.8)
	Game.wing = wing0
	Game.pending_debate = pd

	Game.pending_debate = {"enemy": "rook_archivist", "boss": true, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "fight_talk", func(n: Node) -> void:
		n.deb.forced_rolls = [12]
		n._on_act("question"), 2.0)
	Game.pending_debate = {"enemy": "knight_heretic", "boss": true, "finale": false}
	await _shot("res://src/ui/debate_screen.tscn", "phase_talk", func(n: Node) -> void:
		n._phase_talk()
		n.get_tree().create_timer(0.7).timeout.connect(func() -> void: n.talk._skip_talk()), 1.6)
	Game.ending = {"won": true, "branch": "absurdism", "outcome": "mate", "beats": GameData.dict("endings")["absurdism"]["win"], "title": "Смешная книга", "finale": true, "piece": "king", "wing": 4, "guardians": 4, "books": 5}
	await _shot("res://src/ui/ending_screen.tscn", "ending", func(n: Node) -> void: pass, 5.5)
	Game.abandon_run()
	print("shots: ", ProjectSettings.globalize_path("res://.shots"))
	get_tree().quit()


## SHOTS=menu,settings renders only the named frames.
var _only: PackedStringArray = OS.get_environment("SHOTS").split(",", false)


func _shot(path: String, name: String, setup: Callable, wait: float = 0.3) -> void:
	if not _only.is_empty() and not name in _only:
		return
	var n: Node = load(path).instantiate()
	add_child(n)
	await get_tree().process_frame
	setup.call(n)
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://.shots/%s.png" % name)
	n.queue_free()
	await get_tree().process_frame
