class_name Combatant
extends RefCounted
## One side of a debate. The hero side is built from Hero, the enemy side from enemy data.
## An enemy runs an Algorithm: a cycle of intents it executes one after another.

var id: String = ""
var name: String = ""
var glyph: String = "♟"
var color: Color = Color.WHITE
var is_hero: bool = false
var clarity: int = 10
var max_clarity: int = 10
## Hero: Clarity without books. Books with the "maxhp" property add to it.
var base_max: int = 10
## Alibi / enemy Shield: absorbs damage until the end of the owner's next turn.
var shield: int = 0
## Hero shelf (shared with Hero.shelf, so burning a book is permanent).
var books: Array = []
## Enemy: books whose lines it quotes (flavour only).
var quote_books: Array = []
var boss: bool = false
var program: Array = []
var program_b: Array = []
var phase: int = 1
## Position in the cycle of the next intent.
var pc: int = 0
## Intents executed per enemy turn (the Censor does two).
var actions: int = 1
## Intents per turn in the second phase.
var actions_b: int = 1
## Librarian / Echo: no program of its own, copies the hero's previous actions.
var mirror: Dictionary = {}
var portrait: String = ""
## Boss mini-game id for the special intent "game" (see Debate.game_requested).
var game_id: String = ""


func alive() -> bool:
	return clarity > 0


func heal(amount: int) -> int:
	var before := clarity
	clarity = mini(max_clarity, clarity + amount)
	return clarity - before


## Damage goes through the shield first. Returns {taken, absorbed}.
func take_damage(amount: int) -> Dictionary:
	var absorbed := mini(shield, maxi(0, amount))
	shield -= absorbed
	var taken := maxi(0, amount) - absorbed
	clarity = maxi(0, clarity - taken)
	return {"taken": taken, "absorbed": absorbed}


## The next `count` intents of the cycle, without advancing it.
func peek(count: int = -1) -> Array:
	var n := actions if count < 0 else count
	var out: Array = []
	if program.is_empty():
		return out
	for i in n:
		out.append(program[(pc + i) % program.size()])
	return out


## HP and damage multiplier of ordinary enemies by wing (bosses carry their own numbers).
static func wing_mult(wing: int) -> float:
	return float(GameData.wing(wing).get("mult", 1.0)) if wing >= 1 else 1.0


## `wing` > 0 scales an ordinary enemy (HP and damage, rounded up); 0 = as written (bosses, tests).
static func from_enemy(enemy_id: String, wing: int = 0) -> Combatant:
	var e := GameData.enemy(enemy_id)
	var c := Combatant.new()
	var mult := wing_mult(wing) if not bool(e.get("boss", false)) else 1.0
	c.id = enemy_id
	c.name = String(e.get("name", enemy_id))
	c.glyph = String(e.get("glyph", "♟"))
	c.color = Color(String(e.get("color", "#bbbbbb")))
	c.boss = bool(e.get("boss", false))
	c.portrait = String(e.get("portrait", ""))
	c.game_id = String(e.get("game", ""))
	c.max_clarity = _up(float(e.get("clarity", 20)) * mult)
	c.clarity = c.max_clarity
	c.actions = int(e.get("actions", 1))
	c.actions_b = int(e.get("actions2", c.actions))
	c.program = normalize_program(_scaled(e.get("program", []), mult))
	c.program_b = normalize_program(_scaled(e.get("program2", []), mult))
	c.mirror = (e.get("mirror", {}) as Dictionary).duplicate()
	for k: String in ["default", "fixed"]:
		if c.mirror.has(k):
			c.mirror[k] = _up(float(c.mirror[k]) * mult)
	c.quote_books = (e.get("books", []) as Array).duplicate()
	return c


## Round up, ignoring float noise (5 * 1.2 must stay 6).
static func _up(v: float) -> int:
	return ceili(v - 0.0001)


static func _scaled(src: Array, mult: float) -> Array:
	var out: Array = []
	for it: Dictionary in src:
		var copy := it.duplicate()
		copy["n"] = _up(float(copy.get("n", 0)) * mult) if int(copy.get("n", 0)) > 0 else 0
		out.append(copy)
	return out


## Fairness rule: a heavy hit always comes directly after a windup (cyclic). Missing windups are inserted.
static func normalize_program(prog: Array) -> Array:
	var out: Array = []
	for i in prog.size():
		var it: Dictionary = prog[i]
		if String(it.get("t", "")) == "heavy":
			var prev: Dictionary = out.back() if not out.is_empty() else prog[prog.size() - 1]
			if String(prev.get("t", "")) != "windup":
				out.append({"t": "windup", "n": 0})
		out.append(it)
	return out


## Program with every windup removed and re-inserted before heavy hits (used after a shuffle).
static func rebuild_windups(prog: Array) -> Array:
	var core: Array = prog.filter(func(it: Dictionary) -> bool: return String(it.get("t", "")) != "windup")
	return normalize_program(core)


## Intent of the k-th enemy turn from now (k = 0 is the one executed after the hero's next action).
func turn_intents(k: int) -> Array:
	var out: Array = []
	if program.is_empty():
		return out
	for i in actions:
		out.append(program[(pc + k * actions + i) % program.size()])
	return out
