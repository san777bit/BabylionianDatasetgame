class_name HexMap
extends RefCounted
## One wing of the Library: a hex grid of halls, generated from a seed and room templates.

## Halls the piece may stop in but not pass through.
const BLOCKING: Array[String] = ["encounter", "lair"]
## Halls that stay after being resolved.
const PERMANENT: Array[String] = ["sanctuary", "stairs", "lair"]

var wing: int = 1
var cells: Dictionary = {}
var start: Vector2i = Vector2i.ZERO
var lair: Vector2i = Vector2i.ZERO


func has(c: Vector2i) -> bool:
	return cells.has(c)


func cell(c: Vector2i) -> Dictionary:
	return cells.get(c, {})


func type_at(c: Vector2i) -> String:
	return String(cell(c).get("type", ""))


func is_blocking(c: Vector2i) -> bool:
	return type_at(c) in BLOCKING


func reveal(center: Vector2i, radius: int) -> void:
	for c: Vector2i in cells:
		if Hex.distance(c, center) <= radius:
			cells[c]["revealed"] = true


func clear_cell(c: Vector2i) -> void:
	if not has(c):
		return
	var t := type_at(c)
	if t in PERMANENT:
		return
	cells[c]["type"] = "empty"
	cells[c]["event"] = ""
	cells[c]["enemy"] = ""
	cells[c]["used"] = true


func stairs_partner(c: Vector2i) -> Vector2i:
	var pair := int(cell(c).get("pair", -1))
	for o: Vector2i in cells:
		if o != c and type_at(o) == "stairs" and int(cells[o].get("pair", -2)) == pair:
			return o
	return c


func cells_of(t: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in cells:
		if type_at(c) == t:
			out.append(c)
	return out


## Shortest plain-adjacency path from `a` to `b`, both included (empty if unreachable).
func route(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var prev := {a: a}
	var queue: Array[Vector2i] = [a]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == b:
			break
		for n in Hex.neighbors(c):
			if cells.has(n) and not prev.has(n):
				prev[n] = c
				queue.append(n)
	var out: Array[Vector2i] = []
	if not prev.has(b):
		return out
	var c: Vector2i = b
	while c != a:
		out.push_front(c)
		c = prev[c]
	out.push_front(a)
	return out


## Distance (in steps over halls) from `from` to every hall.
func distances(from: Vector2i) -> Dictionary:
	return bfs(from)


## BFS distance over plain adjacency, ignoring blocking (used for generation checks).
func bfs(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for n in Hex.neighbors(c):
			if cells.has(n) and not dist.has(n):
				dist[n] = int(dist[c]) + 1
				queue.append(n)
	return dist


# --- generation ------------------------------------------------------------

static func generate(wing_index: int, seed_value: int, opts: Dictionary = {}) -> HexMap:
	var m := HexMap.new()
	m.wing = wing_index
	var w := GameData.wing(wing_index)
	var dice := Dice.new(seed_value)
	var size := int(w.get("size", 40))
	var symmetric := bool(opts.get("symmetric", false))

	# 1. Grow a connected blob of halls.
	var list: Array[Vector2i] = [Vector2i.ZERO]
	m.cells[Vector2i.ZERO] = _blank()
	var guard := 0
	while m.cells.size() < size and guard < size * 200:
		guard += 1
		var base: Vector2i = list[dice.range_i(0, list.size() - 1)]
		var n: Vector2i = base + Hex.DIRS[dice.range_i(0, 5)]
		if m.cells.has(n):
			continue
		# Prefer corridors: avoid cells with many existing neighbours.
		var around := 0
		for nn in Hex.neighbors(n):
			if m.cells.has(nn):
				around += 1
		if around >= 3 and dice.chance(0.55):
			continue
		m.cells[n] = _blank()
		list.append(n)
		if symmetric and not m.cells.has(-n):
			m.cells[-n] = _blank()
			list.append(-n)

	# 2. Start far from centre; lair farthest from start.
	var far := 0
	for c in list:
		far = maxi(far, Hex.distance(c, Vector2i.ZERO))
	var edge: Array = list.filter(func(c: Vector2i) -> bool: return Hex.distance(c, Vector2i.ZERO) >= far - 1)
	m.start = dice.pick(edge)
	var dist := m.bfs(m.start)
	var best := 0
	for c: Vector2i in dist:
		if int(dist[c]) > best:
			best = int(dist[c])
			m.lair = c
	m.cells[m.start]["type"] = "empty"
	m.cells[m.start]["used"] = true
	m.cells[m.lair]["type"] = "lair"
	m.cells[m.lair]["enemy"] = String(w.get("boss", ""))

	# 3. Islands reachable only by a jump (Wing III).
	var islands := int(w.get("islands", 0))
	var tries := 0
	while islands > 0 and tries < 400:
		tries += 1
		var from: Vector2i = dice.pick(list)
		var to: Vector2i = from + Hex.DIRS[dice.range_i(0, 5)] * 2
		if m.cells.has(to):
			continue
		var touching := false
		for nn in Hex.neighbors(to):
			if m.cells.has(nn):
				touching = true
		if touching:
			continue
		m.cells[to] = _blank()
		m.cells[to]["type"] = "shelf"
		m.cells[to]["island"] = true
		islands -= 1

	var free := func(c: Vector2i) -> bool:
		return m.cells.has(c) and String(m.cells[c]["type"]) == "" and c != m.start and c != m.lair

	# 4. Room templates.
	for t: Dictionary in w.get("templates", []):
		var count := int(t.get("count", 1))
		var placed := 0
		var attempts := 0
		while placed < count and attempts < 200:
			attempts += 1
			var anchor: Vector2i = dice.pick(list)
			var ok := true
			for part: Dictionary in t.get("cells", []):
				var off: Array = part.get("offset", [0, 0])
				if not free.call(anchor + Vector2i(int(off[0]), int(off[1]))):
					ok = false
					break
			if not ok:
				continue
			for part: Dictionary in t.get("cells", []):
				var off: Array = part.get("offset", [0, 0])
				m.cells[anchor + Vector2i(int(off[0]), int(off[1]))]["type"] = String(part.get("type", "empty"))
			placed += 1

	# 5. Stairs pairs between distant halls.
	for p in int(w.get("stairs", 1)):
		var a: Vector2i = Vector2i.ZERO
		var b: Vector2i = Vector2i.ZERO
		var found := false
		for attempt in 100:
			a = dice.pick(list)
			b = dice.pick(list)
			if free.call(a) and free.call(b) and Hex.distance(a, b) >= 5:
				found = true
				break
		if found:
			m.cells[a]["type"] = "stairs"
			m.cells[a]["pair"] = p
			m.cells[b]["type"] = "stairs"
			m.cells[b]["pair"] = p

	# 6. Fixed composition of the wing ("layout": {type: count}).
	var layout: Dictionary = (w.get("layout", {}) as Dictionary).duplicate()
	# Tutorial (Wing I): shelf, debate, shelf, debate along the route from the start.
	var route := m.route(m.start, m.lair)
	if bool(opts.get("tutorial", false)):
		var script := ["shelf", "encounter", "shelf", "encounter"]
		# Route halls first (spread out), then the closest free halls to the start.
		var spots: Array = []
		var on_route: Array = route.slice(1, route.size() - 2).filter(func(c: Vector2i) -> bool: return free.call(c))
		var step := maxf(1.0, float(on_route.size()) / script.size())
		for j in script.size():
			var idx := int(j * step)
			if idx < on_route.size() and not spots.has(on_route[idx]):
				spots.append(on_route[idx])
		var near: Array = list.filter(func(c: Vector2i) -> bool: return free.call(c) and not spots.has(c) and not route.has(c))
		near.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return Hex.distance(x, m.start) < Hex.distance(y, m.start))
		while spots.size() < script.size() and not near.is_empty():
			spots.append(near.pop_front())
		spots.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return int(dist.get(x, 0)) < int(dist.get(y, 0)))
		for k in mini(spots.size(), script.size()):
			var c: Vector2i = spots[k]
			m.cells[c]["type"] = script[k]
			m.cells[c]["tutorial"] = k
			layout[script[k]] = maxi(0, int(layout.get(script[k], 0)) - 1)
	# A sanctuary right before the lair.
	if int(layout.get("sanctuary", 0)) > 0 and route.size() >= 3:
		var by_lair: Array = []
		if free.call(route[route.size() - 2]):
			by_lair.append(route[route.size() - 2])
		else:
			# The hall before the lair is taken (stairs): any free neighbour of the lair.
			for nb in Hex.neighbors(m.lair):
				if free.call(nb):
					by_lair.append(nb)
		if not by_lair.is_empty():
			m.cells[dice.pick(by_lair)]["type"] = "sanctuary"
			layout["sanctuary"] = int(layout["sanctuary"]) - 1
	# A second sanctuary about halfway along the way (on the route, +-1 hall; else the closest free hall).
	if int(layout.get("sanctuary", 0)) > 0 and route.size() >= 5:
		var half := floori((route.size() - 1) / 2.0)
		var spots: Array = []
		for j in range(half - 1, half + 2):
			if free.call(route[j]):
				spots.append(route[j])
		if spots.is_empty():
			var near: Array = list.filter(func(c: Vector2i) -> bool: return free.call(c) and Hex.distance(c, m.start) >= 2)
			near.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return Hex.distance(x, route[half]) < Hex.distance(y, route[half]))
			if not near.is_empty():
				spots.append(near[0])
		if not spots.is_empty():
			m.cells[dice.pick(spots)]["type"] = "sanctuary"
			layout["sanctuary"] = int(layout["sanctuary"]) - 1
	var pool: Array = []
	for c: Vector2i in m.cells:
		if free.call(c) and Hex.distance(c, m.start) >= 2:
			pool.append(c)
	dice.shuffle(pool)
	for t: String in layout:
		for i in int(layout[t]):
			if pool.is_empty():
				break
			m.cells[pool.pop_back()]["type"] = t
	for c: Vector2i in m.cells:
		if free.call(c):
			m.cells[c]["type"] = "empty"

	# At least one sanctuary halfway along the route.
	if m.cells_of("sanctuary").is_empty():
		var mid := 0
		var mid_cell := m.start
		for c: Vector2i in dist:
			if absi(int(dist[c]) - floori(best / 2.0)) < absi(mid - floori(best / 2.0)) and free_or_plain(m, c):
				mid = int(dist[c])
				mid_cell = c
		m.cells[mid_cell]["type"] = "sanctuary"

	# Gate debates: encounters on choke points of the way to the lair, so it cannot be skipped.
	m._place_gates(int(w.get("gates", 0)), dice)

	# 7. Contents: enemies.
	for c: Vector2i in m.cells:
		m.populate(c, dice)
	m.reveal(m.start, 2)
	m.cells[m.start]["visited"] = true
	return m


## Most halls a gate line may have: the player picks one of these debates to get through.
const GATE_MAX := 3


## Neighbours of a hall for gate checks: plain adjacency plus the stairs partner.
func _links(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for n in Hex.neighbors(c):
		if cells.has(n):
			out.append(n)
	if type_at(c) == "stairs":
		out.append(stairs_partner(c))
	return out


## Smallest set of halls inside the distance window [lo, hi] from the start that every way
## from start to lair (stairs included) passes through. Vertex max-flow on split nodes.
## Returns [] when the smallest such set is larger than GATE_MAX or the window cannot cut.
func _min_cut(dist: Dictionary, to_lair: Dictionary, lo: int, hi: int) -> Array[Vector2i]:
	var cuttable := func(c: Vector2i) -> bool:
		var d := int(dist.get(c, -1))
		return d >= lo and d <= hi and int(to_lair.get(c, 0)) >= 2 and c != start and c != lair \
			and type_at(c) in ["empty", "shelf", "encounter"] and not cell(c).has("tutorial")
	# Node ids: in = 2i, out = 2i+1. Capacity 1 through a cuttable hall, "infinite" otherwise.
	var ids := {}
	var order: Array[Vector2i] = []
	for c: Vector2i in cells:
		ids[c] = order.size()
		order.append(c)
	var big := 1000
	var cap := {}  # Vector2i(u, v) -> int
	var adj := {}  # u -> Array[int]
	var add := func(u: int, v: int, w: int) -> void:
		var k := Vector2i(u, v)
		if not cap.has(k):
			cap[k] = 0
			cap[Vector2i(v, u)] = cap.get(Vector2i(v, u), 0)
			if not adj.has(u):
				adj[u] = []
			if not adj.has(v):
				adj[v] = []
			adj[u].append(v)
			adj[v].append(u)
		cap[k] = int(cap[k]) + w
	for c in order:
		var i: int = ids[c]
		add.call(2 * i, 2 * i + 1, 1 if cuttable.call(c) else big)
		for n in _links(c):
			add.call(2 * i + 1, 2 * int(ids[n]), big)
	var src: int = 2 * int(ids[start]) + 1
	var dst: int = 2 * int(ids[lair])
	var flow := 0
	while flow <= GATE_MAX:
		var prev := {src: src}
		var q: Array[int] = [src]
		while not q.is_empty() and not prev.has(dst):
			var u: int = q.pop_front()
			for v: int in adj.get(u, []):
				if not prev.has(v) and int(cap[Vector2i(u, v)]) > 0:
					prev[v] = u
					q.append(v)
		if not prev.has(dst):
			break
		var v := dst
		while v != src:
			var u: int = prev[v]
			cap[Vector2i(u, v)] = int(cap[Vector2i(u, v)]) - 1
			cap[Vector2i(v, u)] = int(cap[Vector2i(v, u)]) + 1
			v = u
		flow += 1
	var out: Array[Vector2i] = []
	if flow == 0 or flow > GATE_MAX:
		return out
	# Residual reach from the source: halls whose in-node is reached but out-node is not form the cut.
	var seen := {src: true}
	var q2: Array[int] = [src]
	while not q2.is_empty():
		var u: int = q2.pop_front()
		for v: int in adj.get(u, []):
			if not seen.has(v) and int(cap[Vector2i(u, v)]) > 0:
				seen[v] = true
				q2.append(v)
	for c in order:
		var i: int = ids[c]
		if seen.has(2 * i) and not seen.has(2 * i + 1):
			out.append(c)
	return out


## Gate lines: up to `count` small cuts across the way to the lair, spread evenly, turned into
## encounters. The player has to win one debate of each line. The encounter total stays the same
## where possible: for each new encounter a free-standing one elsewhere becomes an empty hall.
func _place_gates(count: int, dice: Dice) -> void:
	if count <= 0:
		return
	var dist := bfs(start)
	var to_lair := bfs(lair)
	var total := int(dist.get(lair, 0))
	var taken := {}
	for k in count:
		var want := roundi(float(total) * float(k + 1) / float(count + 1))
		var line: Array[Vector2i] = []
		for spread in [1, 2, 3, total]:
			line = _min_cut(dist, to_lair, maxi(3, want - spread), want + spread)
			if not line.is_empty():
				break
		for c in line:
			if taken.has(c):
				continue
			taken[c] = true
			cells[c]["gate"] = true
			if type_at(c) == "encounter":
				continue
			# A shelf on the line moves to a quiet hall elsewhere, so the wing keeps its shelf count.
			if type_at(c) == "shelf":
				var quiet: Array = []
				for o: Vector2i in cells:
					if type_at(o) == "empty" and o != start and not cell(o).has("gate") and int(dist.get(o, 0)) >= 2:
						quiet.append(o)
				if not quiet.is_empty():
					cells[dice.pick(quiet)]["type"] = "shelf"
			cells[c]["type"] = "encounter"
			var spare: Array = []
			for o: Vector2i in cells:
				if type_at(o) == "encounter" and not cell(o).has("gate") and not cell(o).has("tutorial"):
					spare.append(o)
			if not spare.is_empty():
				cells[dice.pick(spare)]["type"] = "empty"


static func free_or_plain(m: HexMap, c: Vector2i) -> bool:
	return c != m.start and c != m.lair and m.type_at(c) in ["empty", "shelf", ""]


static func _blank() -> Dictionary:
	return {"type": "", "revealed": false, "visited": false, "enemy": "", "event": "", "pair": -1, "used": false}


## Fills a hall's content according to its type. Only encounters carry an enemy.
## Tutorial debates: the first is a Bully, the second a Babbler.
func populate(c: Vector2i, dice: Dice) -> void:
	var w := GameData.wing(wing)
	var cl: Dictionary = cells[c]
	if String(cl["type"]) == "encounter":
		match int(cl.get("tutorial", -1)):
			1:
				cl["enemy"] = "bully"
			3:
				cl["enemy"] = "babbler"
			_:
				cl["enemy"] = String(dice.weighted(w.get("enemies", {})))


# --- dynamic changes ---------------------------------------------------------

## Wing III: unvisited halls swap their contents.
func reshuffle(dice: Dice, count: int) -> int:
	var pool: Array = []
	for c: Vector2i in cells:
		if not bool(cells[c]["visited"]) and c != lair and not cell(c).has("gate") and not (type_at(c) in ["stairs", "lair"]):
			pool.append(c)
	dice.shuffle(pool)
	var n := mini(count, pool.size() - pool.size() % 2)
	for i in range(0, n - 1, 2):
		var a: Vector2i = pool[i]
		var b: Vector2i = pool[i + 1]
		for k: String in ["type", "enemy", "event"]:
			var tmp: Variant = cells[a][k]
			cells[a][k] = cells[b][k]
			cells[b][k] = tmp
	return n


## Converts a random hall of type `from` into `to`. Returns the cell or (9999,9999).
func convert_random(dice: Dice, from: String, to: String, avoid: Vector2i) -> Vector2i:
	var pool: Array = []
	for c: Vector2i in cells:
		if type_at(c) == from and c != avoid and not bool(cells[c]["visited"]):
			pool.append(c)
	if pool.is_empty():
		return Vector2i(9999, 9999)
	var c: Vector2i = dice.pick(pool)
	cells[c]["type"] = to
	cells[c]["used"] = false
	populate(c, dice)
	return c


# --- save ------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out := {}
	for c: Vector2i in cells:
		out[Hex.key(c)] = cells[c]
	return {"wing": wing, "start": Hex.key(start), "lair": Hex.key(lair), "cells": out}


static func from_dict(d: Dictionary) -> HexMap:
	var m := HexMap.new()
	m.wing = int(d.get("wing", 1))
	m.start = Hex.parse(String(d.get("start", "0,0")))
	m.lair = Hex.parse(String(d.get("lair", "0,0")))
	var cs: Dictionary = d.get("cells", {})
	for k: String in cs:
		var cl: Dictionary = cs[k]
		cl["pair"] = int(cl.get("pair", -1))
		m.cells[Hex.parse(k)] = cl
	return m
