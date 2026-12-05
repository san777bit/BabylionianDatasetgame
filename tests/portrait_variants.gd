extends Node
## Shows each Flyuger colour variant in the real map dialog and saves a screenshot per variant.
##   godot --path . res://tests/portrait_variants.tscn   (PNGs from .shots/flyuger_var/)

func _ready() -> void:
	Game.suppress_scenes = true
	Meta.persist = false
	Game.start_new_run(4242)
	Game.queued_dialogs.clear()
	var dir := ProjectSettings.globalize_path("res://.shots/flyuger_var/")
	for f: String in DirAccess.get_files_at(dir):
		if not f.begins_with("flyuger_") or f == "flyuger_variants.png":
			continue
		var n: Node = load("res://src/ui/map_screen.tscn").instantiate()
		add_child(n)
		await get_tree().process_frame
		n.dialog.show_dialog(Game.scene("intro_why"))
		n.dialog._skip_talk()
		var p: Portrait = n.dialog._portrait
		p._tex = ImageTexture.create_from_image(Image.load_from_file(dir + f))
		p.queue_redraw()
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.shots/flyuger_var/ingame_" + f)
		n.queue_free()
		await get_tree().process_frame
	Game.abandon_run()
	get_tree().quit()
