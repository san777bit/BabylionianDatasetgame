class_name Hex
extends RefCounted
## Axial hex coordinates (pointy-top). Vector2i(q, r).

const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]
## Hex "diagonals": distance 2, between two neighbour directions.
const DIAGONALS: Array[Vector2i] = [
	Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -1),
	Vector2i(-2, 1), Vector2i(-1, 2), Vector2i(1, 1),
]


static func neighbors(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		out.append(c + d)
	return out


static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius == 0:
		out.append(center)
		return out
	var c := center + DIRS[4] * radius
	for i in 6:
		for j in radius:
			out.append(c)
			c += DIRS[i]
	return out


static func to_pixel(c: Vector2i, size: float) -> Vector2:
	var x := size * (sqrt(3.0) * c.x + sqrt(3.0) / 2.0 * c.y)
	var y := size * (1.5 * c.y)
	return Vector2(x, y)


static func from_pixel(p: Vector2, size: float) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * p.x - 1.0 / 3.0 * p.y) / size
	var r := (2.0 / 3.0 * p.y) / size
	return round_axial(q, r)


static func round_axial(qf: float, rf: float) -> Vector2i:
	var sf := -qf - rf
	var q := roundi(qf)
	var r := roundi(rf)
	var s := roundi(sf)
	var dq := absf(q - qf)
	var dr := absf(r - rf)
	var ds := absf(s - sf)
	if dq > dr and dq > ds:
		q = -r - s
	elif dr > ds:
		r = -q - s
	return Vector2i(q, r)


static func key(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]


static func parse(k: String) -> Vector2i:
	return Vector2i(int(k.get_slice(",", 0)), int(k.get_slice(",", 1)))
