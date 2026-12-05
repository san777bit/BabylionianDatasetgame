class_name GameData
extends RefCounted
## Static store for all JSON content in res://data. Loaded lazily, usable without autoloads
## (core tests and the balance simulator depend on that).

const FILES := ["books", "enemies", "events", "branches", "wings", "pieces", "endings", "story", "balance", "paths"]

static var _cache: Dictionary = {}


static func table(name: String) -> Variant:
	if not _cache.has(name):
		var path := "res://data/%s.json" % name
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			push_error("GameData: cannot open %s" % path)
			_cache[name] = {}
		else:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed == null:
				push_error("GameData: bad JSON in %s" % path)
				parsed = {}
			_cache[name] = parsed
	return _cache[name]


static func dict(name: String) -> Dictionary:
	var t: Variant = table(name)
	return t if t is Dictionary else {}


static func book(id: String) -> Dictionary:
	return dict("books").get(id, {})


static func enemy(id: String) -> Dictionary:
	return dict("enemies").get(id, {})


static func event(id: String) -> Dictionary:
	return dict("events").get(id, {})


static func branch(id: String) -> Dictionary:
	return dict("branches").get(id, {})


static func wing(index: int) -> Dictionary:
	var arr: Array = dict("wings").get("wings", [])
	if index >= 1 and index <= arr.size():
		return arr[index - 1]
	return {}


static func piece(id: String) -> Dictionary:
	return dict("pieces").get(id, {})


static func balance(key: String, default: Variant = null) -> Variant:
	return dict("balance").get(key, default)


## Path node {name, text, fx} of a branch tree; "queen" is shared by all branches.
static func path_node(branch_id: String, slot: String) -> Dictionary:
	var p := dict("paths")
	if slot == "queen":
		return p.get("queen", {})
	return ((p.get("branches", {}) as Dictionary).get(branch_id, {}) as Dictionary).get("nodes", {}).get(slot, {})


static func path_xp(key: String, default: Variant = 0) -> Variant:
	return (dict("paths").get("xp", {}) as Dictionary).get(key, default)


static func branch_ids() -> Array:
	return dict("branches").keys()


static func nonsense_line(dice: Dice) -> String:
	var lines: Array = dict("story").get("nonsense", ["axaxaxas mlö"])
	return String(dice.pick(lines))
