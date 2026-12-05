extends SceneTree
## Prints the node tree of imported models (helper for wiring animations to parts).
##   godot --headless --path . -s res://tests/inspect_models.gd

const PATHS := [
	"res://assets/models/bosses/rook_archivist.glb", "res://assets/models/bosses/knight_heretic.glb",
	"res://assets/models/bosses/queen_censor.glb", "res://assets/models/bosses/bishop_commentator.glb",
	"res://assets/models/pieces/pawn.glb", "res://assets/models/pieces/king.glb", "res://assets/models/halls/w1_shrine.glb",
]


func _init() -> void:
	for p: String in PATHS:
		var n: Node = (load(p) as PackedScene).instantiate()
		print(p)
		_dump(n, 1)
		n.free()
	quit()


func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		extra = " aabb=%s surf=%d" % [mi.get_aabb(), mi.mesh.get_surface_count()]
	if n is Node3D:
		extra += " pos=%s" % (n as Node3D).position
	print("  ".repeat(d), n.name, " <", n.get_class(), ">", extra)
	for c in n.get_children():
		_dump(c, d + 1)
