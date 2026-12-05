extends Node
## Plays the ending cutscenes and saves a frame per beat to res://.shots/ending (not headless).
##   godot --path . res://tests/ending_shots.tscn   (ENDINGS=rationalism_win,absurdism_lose,defeat)

func _ready() -> void:
	Game.suppress_scenes = true
	Meta.persist = false
	Settings.persist = false
	DirAccess.make_dir_recursive_absolute("res://.shots/ending")
	var only := OS.get_environment("ENDINGS").split(",", false)
	if only.is_empty():
		only = PackedStringArray(["absurdism_win", "skepticism_lose", "defeat"])
	for key: String in only:
		Game.start_new_run(4242)
		var parts := key.split("_")
		if parts[0] == "defeat":
			Game.hero.branch = "rationalism"
			Game._finish_run(false, "lost", false, "bully")
		else:
			Game.hero.branch = parts[0]
			Game.hero.evolve("king")
			Game._finish_run(parts[1] == "win", "mate", true)
		var n: Node = load("res://src/ui/ending_screen.tscn").instantiate()
		add_child(n)
		await get_tree().create_timer(3.4).timeout
		var i := 0
		while n._group < n._groups.size() and i < 30:
			await get_tree().create_timer(2.2).timeout
			n.talk._skip_talk()
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://.shots/ending/%s_%02d.png" % [key, i])
			i += 1
			n.talk._advance_talk()
			await get_tree().process_frame
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.shots/ending/%s_end.png" % key)
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
