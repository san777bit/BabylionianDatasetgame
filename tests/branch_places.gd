extends Node
## Captures the screens where the branch shows up (for placing the branch icons).
##   godot --path . res://tests/branch_places.tscn   -> .shots/branch_places/

func _ready() -> void:
	Game.suppress_scenes = true
	Meta.persist = false
	Settings.persist = false
	Game.start_new_run(4242)
	Game.queued_dialogs.clear()
	await _shot("res://src/ui/map_screen.tscn", "1_choice", func(n: Node) -> void:
		n.dialog.show_dialog(Game.branch_dialog())
		n.dialog._skip_talk())
	Game.hero.choose_branch("rationalism")
	await _shot("res://src/ui/map_screen.tscn", "3_map", func(n: Node) -> void:
		n.dialog.visible = false)
	Game.ending = {"won": true, "branch": "rationalism", "outcome": "mate", "beats": GameData.dict("endings")["rationalism"]["win"], "title": "Каталог", "finale": true, "piece": "king", "wing": 4, "guardians": 4, "books": 5}
	await _shot("res://src/ui/ending_screen.tscn", "4_ending", func(n: Node) -> void: pass, 5.5)
	Meta.endings.append("rationalism")
	await _shot("res://src/ui/main_menu.tscn", "5_menu", func(n: Node) -> void: n._endings())
	Game.abandon_run()
	get_tree().quit()


func _shot(path: String, name: String, setup: Callable, wait: float = 1.2) -> void:
	var n: Node = load(path).instantiate()
	add_child(n)
	await get_tree().process_frame
	setup.call(n)
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://.shots/branch_places/%s.png" % name)
	n.queue_free()
	await get_tree().process_frame
