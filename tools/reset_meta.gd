extends SceneTree
## Deletes the player's meta progression (user://meta.json).
##   godot --headless --path . -s res://tools/reset_meta.gd

func _init() -> void:
	var path := ProjectSettings.globalize_path("user://meta.json")
	if FileAccess.file_exists("user://meta.json"):
		print("removed: ", path, " -> ", DirAccess.remove_absolute(path))
	else:
		print("no meta file at ", path)
	quit()
