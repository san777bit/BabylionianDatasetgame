class_name Books
extends RefCounted
## Book instances on the Shelf: {id, q}. Quality q: 0 junk (no property), 1 normal, 2 strong, 3 rare.
## Every book has exactly one passive property; its strength comes from the quality.

const QUALITY_NAMES: Array[String] = ["Шум", "Обычная", "Сильная", "Редкая"]
const QUALITY_COLORS: Array[Color] = [
	Color(0.5, 0.47, 0.44), Color(0.85, 0.85, 0.8), Color(0.55, 0.8, 1.0), Color(1.0, 0.85, 0.35),
]
const KIND_TEXT := {
	"arg": "+%s к Доводу",
	"alibi": "+%s к Алиби",
	"ricochet": "Рикошет %s%%",
	"desperate": "+%s к d20, пока Ясность ниже 10",
	"opener": "+%s к первому Доводу в споре",
	"maxhp": "+%s к максимуму Ясности",
	"ash": "Жертва этой книги лечит на %s",
}


## Decryption: d20 decides the quality hidden in the book.
static func quality_for(roll: int) -> int:
	if roll <= 7:
		return 0
	if roll <= 14:
		return 1
	if roll <= 19:
		return 2
	return 3


static func make(id: String, q: int) -> Dictionary:
	return {"id": id, "q": clampi(q, 0, 3)}


static func info(inst: Dictionary) -> Dictionary:
	return GameData.book(String(inst.get("id", "")))


static func quality(inst: Dictionary) -> int:
	return int(inst.get("q", 1))


static func is_junk(inst: Dictionary) -> bool:
	return quality(inst) <= 0


static func title(inst: Dictionary) -> String:
	if is_junk(inst):
		return "Шум: «%s»" % info(inst).get("name", "?")
	return String(info(inst).get("name", "?"))


static func kind(inst: Dictionary) -> String:
	if is_junk(inst):
		return ""
	return String((info(inst).get("prop", {}) as Dictionary).get("kind", ""))


static func value(inst: Dictionary) -> float:
	if is_junk(inst):
		return 0.0
	var vals: Array = (info(inst).get("prop", {}) as Dictionary).get("v", [0])
	return float(vals[clampi(quality(inst) - 1, 0, vals.size() - 1)])


static func fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else str(v)


## One-line description of the property at this quality.
static func describe(inst: Dictionary) -> String:
	if is_junk(inst):
		return "Свойства нет. Годится только как топливо для Жертвы."
	var v := value(inst)
	if kind(inst) == "ricochet":
		v *= 100.0
	return String(KIND_TEXT.get(kind(inst), "?")) % fmt(v)


## Sum of a property over the shelf (junk counts as nothing).
static func sum(books: Array, k: String) -> float:
	var total := 0.0
	for inst: Dictionary in books:
		if kind(inst) == k:
			total += value(inst)
	return total


## Ricochet share of the absorbed damage: 50% base, the best Ricochet book raises it (100/125/150%).
static func ricochet_mult(books: Array) -> float:
	var best := float(GameData.balance("ricochet_base", 0.5))
	for inst: Dictionary in books:
		if kind(inst) == "ricochet":
			best = maxf(best, value(inst))
	return best


## Flavour line for a tier from the book's text.
static func line(inst: Dictionary, tier: int) -> String:
	var lines: Array = info(inst).get("lines", [])
	return String(lines[clampi(tier, 0, lines.size() - 1)]) if not lines.is_empty() else ""
