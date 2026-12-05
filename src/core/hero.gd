class_name Hero
extends RefCounted
## Persistent hero state for one run: piece, branch, Clarity, the Shelf of up to 5 books and the Paths
## (data/paths.json): one shared experience pool, every full portion is a point, the player spends
## points on any branch's tree. The evolution node (one per run) sets the branch and the piece,
## the queen node below it makes the hero a Queen.

const SHELF_MAX := 5
const BRANCH_PIECES := {"rationalism": "rook", "skepticism": "bishop", "absurdism": "knight"}

var piece: String = "pawn"
## rationalism | skepticism | absurdism: set by the evolution node of the Paths ("" before it).
var branch: String = ""
## Paths: experience toward the next point, points earned so far, unspent points (shared by all branches).
var xp: int = 0
var earned: int = 0
var points: int = 0
## Taken nodes "branch:slot".
var perks: Array = []
## The Paths screen opens after the first won debate.
var paths_open: bool = false
var clarity: int = 30
var guardians: int = 0
## Shelf: Array of {id, q}.
var shelf: Array = []


## `heir` is the book inherited from the fallen pawn ({} for none).
static func create(start_books: Array, heir: Dictionary = {}) -> Hero:
	var h := Hero.new()
	for id: Variant in start_books:
		h.add_book(Books.make(String(id), 1))
	if not heir.is_empty():
		h.add_book(Books.make(String(heir.get("id", "")), int(heir.get("q", 1))))
	h.clarity = h.max_clarity()
	return h


# --- derived values -------------------------------------------------------

func piece_info() -> Dictionary:
	return GameData.piece(piece)


func base_clarity() -> int:
	return int(GameData.balance("hero_clarity", 30)) + guardians * int(GameData.balance("guardian_bonus", 5))


func max_clarity() -> int:
	return base_clarity() + int(Books.sum(shelf, "maxhp"))


func shelf_slots() -> int:
	return SHELF_MAX


func to_combatant() -> Combatant:
	var c := Combatant.new()
	var p := piece_info()
	c.is_hero = true
	c.name = String(p.get("name", "Пешка"))
	c.glyph = String(p.get("glyph", "♙"))
	c.color = color()
	c.base_max = base_clarity()
	c.max_clarity = max_clarity()
	c.clarity = mini(clarity, c.max_clarity)
	c.books = shelf  # shared on purpose: a burned book is gone for the whole run
	return c


func absorb_combatant(c: Combatant) -> void:
	clarity = clampi(c.clarity, 0, max_clarity())


## Branch colour on top of the paper white; plain paper before the choice.
func color() -> Color:
	var paper := Color(0.93, 0.91, 0.85)
	if branch == "":
		return paper
	var base := Color(String(GameData.branch(branch).get("color", "#ffffff")))
	return paper.lerp(base, 0.75)


# --- progression ---------------------------------------------------------

func add_book(inst: Dictionary) -> bool:
	if shelf.size() >= SHELF_MAX or GameData.book(String(inst.get("id", ""))).is_empty():
		return false
	shelf.append({"id": String(inst["id"]), "q": int(inst.get("q", 1))})
	return true


func replace_book(idx: int, inst: Dictionary) -> bool:
	if idx < 0 or idx >= shelf.size() or GameData.book(String(inst.get("id", ""))).is_empty():
		return false
	shelf[idx] = {"id": String(inst["id"]), "q": int(inst.get("q", 1))}
	clarity = mini(clarity, max_clarity())
	return true


func remove_book(idx: int) -> bool:
	if idx < 0 or idx >= shelf.size():
		return false
	shelf.remove_at(idx)
	clarity = mini(clarity, max_clarity())
	return true


## Defeated a Guardian: +5 max Clarity and a full heal.
func defeat_guardian() -> void:
	guardians += 1
	clarity = max_clarity()


## Chooses the branch once; the piece follows it.
func choose_branch(id: String) -> bool:
	if branch != "" or not BRANCH_PIECES.has(id):
		return false
	branch = id
	piece = String(BRANCH_PIECES[id])
	return true


func evolve(to_piece: String) -> void:
	piece = to_piece


# --- paths ---------------------------------------------------------------

## Experience needed for the next point.
func xp_cost() -> int:
	return int(GameData.path_xp("cost_base", 40)) + int(GameData.path_xp("cost_step", 5)) * earned


## Adds experience; every full portion is a point for any branch. Returns the points gained.
func add_xp(n: int) -> int:
	if n <= 0:
		return 0
	xp += n
	var gained := 0
	while xp >= xp_cost():
		xp -= xp_cost()
		earned += 1
		points += 1
		gained += 1
	return gained


func has_perk(b: String, slot: String) -> bool:
	return perks.has("%s:%s" % [b, slot])


static func path_parents(slot: String) -> Array:
	var out: Array = []
	for l: Array in GameData.dict("paths").get("links", []):
		if String(l[1]) == slot:
			out.append(String(l[0]))
	return out


## taken | open (all requirements met, maybe no point yet) | locked | closed (another evolution taken).
func node_state(b: String, slot: String) -> String:
	if has_perk(b, slot):
		return "taken"
	if branch != "" and branch != b and slot in ["evo", "a2", "b2", "queen"]:
		return "closed"
	var parents := path_parents(slot)
	if parents.is_empty():
		return "open"
	for p: String in parents:
		if has_perk(b, p):
			return "open"
	return "locked"


func can_take(b: String, slot: String) -> bool:
	return points > 0 and node_state(b, slot) == "open"


## Spends a point. The evolution node sets the branch and its piece, the queen node the Queen.
func take(b: String, slot: String) -> bool:
	if not can_take(b, slot):
		return false
	points -= 1
	perks.append("%s:%s" % [b, slot])
	# The King (Black Hall) is the last form: later nodes only add their effects.
	if slot == "evo":
		branch = b
		if piece != "king":
			piece = String(BRANCH_PIECES[b])
	elif slot == "queen" and piece != "king":
		piece = "queen"
	clarity = mini(clarity, max_clarity())
	return true


## Effects of all taken nodes: numbers add up, "*_mult" keys multiply.
func fx() -> Dictionary:
	var out := {}
	for id: String in perks:
		var parts := id.split(":")
		var node := GameData.path_node(parts[0], parts[1])
		var f: Dictionary = node.get("fx", {})
		for k: String in f:
			if k.ends_with("_mult"):
				out[k] = float(out.get(k, 1.0)) * float(f[k])
			else:
				out[k] = float(out.get(k, 0.0)) + float(f[k])
	return out


func unspent() -> int:
	return points


## Branch the hero leans to: the evolution if taken, else the one with most taken nodes.
func dominant_branch() -> String:
	if branch != "":
		return branch
	var best := "rationalism"
	var best_v := -1
	for b: String in BRANCH_PIECES:
		var v := 0
		for id: String in perks:
			if id.begins_with(b + ":"):
				v += 1
		if v > best_v:
			best_v = v
			best = b
	return best


# --- save ----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"piece": piece, "branch": branch, "clarity": clarity, "guardians": guardians, "shelf": shelf,
		"xp": xp, "earned": earned, "points": points, "perks": perks, "paths_open": paths_open}


static func from_dict(d: Dictionary) -> Hero:
	var h := Hero.new()
	h.piece = String(d.get("piece", "pawn"))
	h.branch = String(d.get("branch", ""))
	h.clarity = int(d.get("clarity", 30))
	h.guardians = int(d.get("guardians", 0))
	h.shelf = d.get("shelf", [])
	for key: String in ["xp", "earned", "points"]:
		h.set(key, _sum_int(d.get(key, 0)))
	h.perks = (d.get("perks", []) as Array).duplicate()
	h.paths_open = bool(d.get("paths_open", false))
	for inst: Dictionary in h.shelf:
		inst["q"] = int(inst.get("q", 1))
	return h


## Old saves kept experience per branch: their sum becomes the shared pool.
static func _sum_int(v: Variant) -> int:
	if v is Dictionary:
		var n := 0
		for k: String in v:
			n += int(v[k])
		return n
	return int(v)
