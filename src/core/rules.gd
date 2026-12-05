class_name Rules
extends RefCounted
## Pure rule formulas from the design doc (v3). No state, no randomness.

enum Tier { NONSENSE, CONFUSION, ARGUMENT, STRONG, REVELATION }

const TIER_NAMES: Array[String] = ["Бессмыслица", "Путаница", "Довод", "Сильный довод", "Откровение"]
const TIER_COLORS: Array[Color] = [
	Color(0.55, 0.5, 0.5), Color(0.8, 0.65, 0.4), Color(0.85, 0.85, 0.8),
	Color(0.55, 0.8, 1.0), Color(1.0, 0.85, 0.35),
]
## Multiplier by tier. Nonsense fails the action entirely.
const TIER_MULT: Array[float] = [0.0, 0.5, 1.0, 1.25, 1.5]
## Flyuger (wind): each roll below WIND_LOW adds WIND_STEP to the next roll (cap WIND_CAP);
## a roll of WIND_RESET or more clears it. A natural 1 never comes twice in a row.
const WIND_STEP := 4
const WIND_CAP := 12
const WIND_LOW := 8
const WIND_RESET := 15


## Raw d20 to tier: 1 / 2-7 / 8-14 / 15-19 / 20.
static func tier_for(roll: int) -> int:
	if roll <= 1:
		return Tier.NONSENSE
	if roll >= 20:
		return Tier.REVELATION
	if roll >= 15:
		return Tier.STRONG
	if roll >= 8:
		return Tier.ARGUMENT
	return Tier.CONFUSION


## Base power times the tier multiplier, rounded down, at least 1 unless the action failed.
static func scale(base: int, tier: int) -> int:
	if tier <= Tier.NONSENSE:
		return 0
	return maxi(1, floori(base * TIER_MULT[tier]))


static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, 4)]


## Roll after wind: only a natural 20 is a Revelation, a natural 1 stays a failure.
static func total_for(natural: int, wind: int, bonus: int = 0) -> int:
	if natural <= 1 or natural >= 20:
		return natural
	return mini(19, natural + wind + bonus)


## Wind after a roll with this natural/total.
static func next_wind(natural: int, total: int, wind: int) -> int:
	if natural <= 1 or total < WIND_LOW:
		return mini(WIND_CAP, wind + WIND_STEP)
	if total >= WIND_RESET:
		return 0
	return wind


## Lowest and highest outcome of an action (without the natural-1 failure) for the button label.
static func outcome_range(base: int, wind: int, mult: float = 1.0) -> Vector2i:
	var lo_tier := tier_for(total_for(2, wind))
	var lo := floori(scale(base, lo_tier) * mult)
	var hi := floori(scale(base, Tier.REVELATION) * mult)
	return Vector2i(lo, hi)
