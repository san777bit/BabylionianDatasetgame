class_name Movement
extends RefCounted
## Piece movement on the hex map (v4): no dice. The hero walks up to `steps` halls per click,
## through neighbouring halls, and must stop on a debate or a lair (they block the way).
## The piece form only changes the look.


## Returns {cell: {"cost": int, "path": Array[Vector2i]}} of reachable halls (excluding origin).
static func reachable(m: HexMap, from: Vector2i, steps: int) -> Dictionary:
	var best := {from: 0}
	var prev := {}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c != from and m.is_blocking(c):
			continue
		for d in Hex.DIRS:
			var t: Vector2i = c + d
			if not m.has(t) or best.has(t):
				continue
			var nc := int(best[c]) + 1
			if nc > steps:
				continue
			best[t] = nc
			prev[t] = c
			queue.append(t)
	var out := {}
	for t: Vector2i in best:
		if t == from:
			continue
		var path: Array[Vector2i] = []
		var c: Vector2i = t
		while c != from:
			path.push_front(c)
			c = prev[c]
		out[t] = {"cost": int(best[t]), "path": path}
	return out
