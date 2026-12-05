class_name Debate
extends RefCounted
## Debate (combat) state machine, v4. UI-agnostic: the screen, the bots and the simulator drive it
## through the same calls.
##
## Hero turn:  sacrifice()* (free, once per debate) -> act(action)
## v5 actions: Sword = argument | question | provoke, Shield = alibi | rethink (design/COMBAT_V5.md).
## Two statuses, enemies only: Stupor (skips its intents, the cycle does not move) and
## Irritation (takes damage at the start of each enemy turn, doubles Alibi's Ricochet).
## act() rolls a d20 (with the Flyuger wind), resolves the hero action, then the enemy executes the
## intents that were visible when the hero chose, and the next hero turn begins.
## Enemies never roll: each runs a cycle of intents (its Algorithm) and shows the next two turns.
## Heavy hits always follow a windup and never exceed 40% of the hero's max Clarity.
## Bosses have the special intent "game": a hook for a mini-game (see game_requested).

signal changed
## A boss mini-game is due. The screen plays the scene for `game_id` and calls resolve_minigame(),
## or resolves with "half" at once when no scene exists (documented fallback).
signal game_requested(game_id: String)

const ACTION_NAMES := {"argument": "Довод", "question": "Вопрос", "provoke": "Провокация", "alibi": "Алиби", "rethink": "Переосмысление",
	"decrypt": "Дешифровка", "algorithm": "Алгоритм мыслей"}
const SWORD := ["argument", "question", "provoke"]
const SHIELD := ["alibi", "rethink", "decrypt"]
## Огонь: Жертва (free, not an act) and the Algorithm of thoughts.
const FIRE := ["sacrifice", "algorithm", "queen"]
## Actions without a d20 roll: they always work.
const NO_ROLL := ["decrypt", "algorithm"]
## Actions on oneself: with the Rationalism path perk they keep the Straight line.
const SELF_ACTIONS := ["alibi", "rethink", "decrypt", "algorithm"]
## Hero statuses (from enemy intents and boss games); Дешифровка removes them all.
const HERO_STATUS_NAMES := {"muddle": "Смятение", "mute": "Немота", "blind": "Слепота"}
## Irritation length by tier (Nonsense, Confusion, Argument, Strong, Revelation).
const IRRITATE_TURNS: Array[int] = [0, 2, 3, 4, 5]
const INTENT_NAMES := {"attack": "Удар", "heavy": "Тяжёлый", "shield": "Щит", "purge": "Очистка", "reshuffle": "Скачок темы",
	"windup": "Замах", "game": "Игра", "heal": "Лечение", "muddle": "Сбивка", "mute": "Цензура", "unknown": "?"}

var hero: Combatant
var enemy: Combatant
var dice: Dice
## Hero branch id: rationalism | skepticism | absurdism | "".
var branch: String = ""
var boss: bool = false
var finale: bool = false
var over: bool = false
## won | lost
var outcome: String = ""
var turn: int = 0
var log: Array = []
## Structured events for the screen to animate: attack, shield, damage, heal, burn, ricochet, windup, game, over.
var events: Array = []
## Flyuger: bonus added to the next roll (0..12).
var wind: int = 0
var last_nat: int = 0
## Sacrifice armed: the next action counts twice.
var double_next: bool = false
var sacrifice_used: bool = false
var free_sacrifice_used: bool = false
## Rook "Straight line" (Rationalism): Доводы in a row so far, each next one stronger (capped).
var line_streak: int = 0
## Path perk: actions on oneself (SELF_ACTIONS) do not break the line.
var line_keep_self: bool = false
## Paths (data/paths.json): summed node effects, set with apply_paths() before start().
var fx: Dictionary = {}
## Experience earned in this debate per branch; Game adds it to the hero.
var xp_gain: Dictionary = {}
## Жертвы left this debate (a boss: this phase).
var sacrifice_left: int = 1
## Queen: one double action per debate; armed = the next action gets no enemy answer.
var queen_left: int = 0
var queen_armed: bool = false
## Absurdism "Sacred nonsense": bonus for the next roll after a Nonsense.
var roll_bonus: int = 0
## Revelation: the enemy skips its next intent.
var skip_next: bool = false
var opener_used: bool = false
## {action, natural, total, tier, value, sacrificed, wind} of the last hero roll.
var last_roll: Dictionary = {}
## Hero actions so far: {kind, n}. The Librarian and the Echo copy them.
var history: Array = []
var tier_counts: Array[int] = [0, 0, 0, 0, 0]
var damage_dealt: int = 0
var damage_taken: int = 0
var ricochets: int = 0
var rolls: int = 0
var books_burned: int = 0
var enemy_turns: int = 0
## Tests: rolls consumed before the dice (each 1..20).
var forced_rolls: Array = []

## Tutorial: actions that are not available yet; unlock_turn maps an action to the debate turn it opens on.
var locks: Array = []
var unlock_turn: Dictionary = {}
## First debate after the tutorial: the v5 moves open one per turn with a Flyuger line each.
var teach: bool = false

## Boss mini-games. With interactive_games the enemy turn pauses on the "game" intent until
## resolve_minigame(); otherwise it resolves at once by game_policy ("half" | "success" | "fail" | float chance).
var interactive_games: bool = false
var game_policy: Variant = "half"
var awaiting_game: String = ""
var games_played: int = 0
var _pending: Array = []
## Effects of mini-games.
var arg_next_mult: float = 1.0
var mute_turns: int = 0
var blind_turns: int = 0
var reveal_turns: int = 0
var echo_boost: float = 1.0

## v5 statuses on the enemy and hero state.
## Stupor: enemy turns left to skip (the cycle does not move).
var stun_turns: int = 0
## A boss takes Stupor once per phase.
var stun_phase_used: bool = false
## Irritation: enemy turns left; damage at the start of each.
var irritate_turns: int = 0
## Last hero action was a successful Question: the next Довод rolls with Advantage.
var question_primed: bool = false
var rethink_left: int = 2
var stuns: int = 0
var irritate_damage: int = 0
## Algorithm of thoughts: the next Доводы that get x1.5.
var algo_charges: int = 0
## Смятение on the hero: rolls get -muddle_penalty while > 0 (hero turns).
var muddle_turns: int = 0
## Debate turn on which the hero first got a status (tutorial line about Дешифровка), 0 = never.
var first_status_turn: int = 0
var cleanses: int = 0
## Guardian pre-fight argument (design/DIALOGUES.md): "question" = Stupor 1 turn,
## "provoke" = Irritation 2 turns but the first enemy turn hits harder (opening_rage).
var opening: String = ""
var opening_rage: float = 1.0


func _init(h: Combatant, e: Combatant, d: Dice, branch_id: String = "") -> void:
	hero = h
	enemy = e
	dice = d
	branch = branch_id
	boss = e.boss
	rethink_left = int(GameData.balance("rethink_uses", 2))
	_refresh_max()


## Path node effects (Hero.fx()). Call before start().
func apply_paths(f: Dictionary) -> void:
	fx = f
	line_keep_self = fxv("line_keep_self") > 0
	rethink_left += int(fxv("rethink_extra"))
	sacrifice_left = 1 + int(fxv("sacrifice_extra"))
	queen_left = 1 if fxv("queen") > 0 else 0


func fxv(key: String, default: float = 0.0) -> float:
	return float(fx.get(key, default))


func rethink_max() -> int:
	return int(GameData.balance("rethink_uses", 2)) + int(fxv("rethink_extra"))


func algo_charge_count() -> int:
	return int(GameData.balance("algo_charges", 2)) + int(fxv("algo_extra"))


## Experience: the action's branch by its tier; a Nonsense feeds Absurdism instead.
const XP_BRANCH := {"argument": "rationalism", "question": "rationalism", "algorithm": "rationalism",
	"alibi": "skepticism", "rethink": "skepticism", "decrypt": "skepticism", "provoke": "absurdism", "sacrifice": "absurdism"}


## All experience of this debate: the Paths pool is shared, the per-branch split is only a record.
func xp_total() -> int:
	var n := 0
	for b: String in xp_gain:
		n += int(xp_gain[b])
	return n


func _xp(b: String, n: int) -> void:
	if n > 0:
		xp_gain[b] = int(xp_gain.get(b, 0)) + n


func _xp_for(action: String, tier: int) -> void:
	if tier == Rules.Tier.NONSENSE:
		_xp("absurdism", int(GameData.path_xp("nonsense_absurd", 6)))
		return
	var n: int
	if tier < 0:
		n = int(GameData.path_xp("plain", 3))
	else:
		var tiers: Array = GameData.path_xp("tier", [0, 2, 3, 4, 6])
		n = int(tiers[tier])
	_xp(String(XP_BRANCH.get(action, "")), n)


# --- flow ---------------------------------------------------------------------

## Applied before start(). Uses the boss's once-per-phase Stupor.
func apply_opening(kind: String) -> void:
	opening = kind
	match kind:
		"question":
			stun_turns = 1
			stun_phase_used = true
		"provoke":
			irritate_turns = int(GameData.balance("opening_irritate", 2))
			opening_rage = float(GameData.balance("opening_rage", 1.25))


func start() -> void:
	_sys("Спор начинается: %s против %s." % [hero.name, enemy.name])
	match opening:
		"question":
			_sys("Вопрос попал в цель: %s в Ступоре на первый ход." % enemy.name)
			_ev({"type": "status", "side": "enemy", "status": "stun", "turns": stun_turns})
		"provoke":
			_sys("Провокация: %s раздражён (%d хода), но первый ход бьёт сильнее." % [enemy.name, irritate_turns])
			_ev({"type": "status", "side": "enemy", "status": "irritate", "turns": irritate_turns})
	_hero_turn_start()
	changed.emit()


func can_act() -> bool:
	return not over and awaiting_game == ""


func is_locked(what: String) -> bool:
	return locks.has(what) and turn < int(unlock_turn.get(what, 9999))


func _muted_book() -> int:
	if mute_turns <= 0:
		return -1
	var best := -1
	var best_v := 0.0
	for i in hero.books.size():
		var k := Books.kind(hero.books[i])
		if k in ["arg", "alibi"] and Books.value(hero.books[i]) > best_v:
			best_v = Books.value(hero.books[i])
			best = i
	return best


func _prop(kind: String) -> int:
	var total := 0.0
	var muted := _muted_book()
	for i in hero.books.size():
		if i != muted and Books.kind(hero.books[i]) == kind:
			total += Books.value(hero.books[i])
	return int(total)


func argument_base() -> int:
	var base := int(GameData.balance("base_argument", 6)) + _prop("arg") + int(fxv("arg_flat"))
	if not opener_used:
		base += _prop("opener")
	return base


func alibi_base() -> int:
	return int(GameData.balance("base_alibi", 8)) + _prop("alibi") + int(fxv("alibi_flat"))


## Question: 3 + half of the Довод books.
func question_base() -> int:
	return int(GameData.balance("base_question", 3)) + floori(_prop("arg") / 2.0)


## Rethink: heal 4 + Alibi books, times the tier.
func rethink_base() -> int:
	return int(GameData.balance("base_rethink", 4)) + floori(_prop("alibi") * float(GameData.balance("rethink_books", 1.0)))


func irritate_tick() -> int:
	return int(GameData.balance("irritate_damage", 3)) + int(fxv("irritate_extra"))


func base_of(action: String) -> int:
	match action:
		"argument":
			return argument_base()
		"question":
			return question_base()
		"alibi":
			return alibi_base()
		"rethink":
			return rethink_base()
	return 0


## Довод rolls 2d20 (best) right after a Question or while the enemy is in Stupor.
func advantage() -> bool:
	return question_primed or stun_turns > 0 or (fxv("first_adv") > 0 and not opener_used)


## Sacrifice on a Question or a Provocation raises the tier by one step instead of x2.
static func tier_step_action(action: String) -> bool:
	return action in ["question", "provoke"]


func can_rethink() -> bool:
	return rethink_left > 0


## Statuses on the hero now: {id: turns left}.
func hero_statuses() -> Dictionary:
	var out := {}
	if muddle_turns > 0:
		out["muddle"] = muddle_turns
	if mute_turns > 0:
		out["mute"] = mute_turns
	if blind_turns > 0:
		out["blind"] = blind_turns
	return out


func can_decrypt() -> bool:
	return not hero_statuses().is_empty()


func can_algorithm() -> bool:
	return algo_charges <= 0


func muddle_penalty() -> int:
	return int(GameData.balance("muddle_penalty", 3)) if muddle_turns > 0 else 0


func algo_mult() -> float:
	return float(GameData.balance("algo_mult", 1.5)) if algo_charges > 0 else 1.0


## Shield that comes with a Дешифровка: half of the Alibi base.
func decrypt_shield() -> int:
	return floori(alibi_base() * float(GameData.balance("decrypt_shield", 0.5))) + int(fxv("decrypt_flat"))


## Can the enemy be stunned now (bosses: once per phase, 1 turn at most)?
func can_stun() -> bool:
	return not (enemy.boss and stun_phase_used)


## Stupor turns a Question of this tier gives (0: none).
func stun_for(tier: int) -> int:
	var n := 0
	if tier >= Rules.Tier.REVELATION:
		n = 2
	elif tier >= Rules.Tier.STRONG:
		n = 1
	if enemy.boss:
		n = mini(n, 1)
	return n if can_stun() else 0


## Current multiplier of the next action (Sacrifice x2, Archivist stun / Censor key x1.5 for Довод).
func action_mult(action: String) -> float:
	var m := 2.0 if double_next and not tier_step_action(action) else 1.0
	if action == "argument":
		m *= arg_next_mult * algo_mult() * line_mult()
	return m


## {lo, hi} outcome range shown on the button, wind included.
## Question: damage. Provocation: Irritation turns. Rethink: heal. Sacrifice on Question/Provocation
## lifts the tier by one step, so the range moves up a step.
func preview(action: String) -> Vector2i:
	if action == "decrypt":
		return Vector2i(decrypt_shield(), decrypt_shield())
	if action == "algorithm":
		var ch := algo_charge_count()
		return Vector2i(ch, ch)
	var step := 1 if double_next and tier_step_action(action) else 0
	if action == "provoke":
		var lo_t := mini(Rules.Tier.REVELATION, Rules.tier_for(Rules.total_for(2, wind)) + step)
		return Vector2i(IRRITATE_TURNS[lo_t], IRRITATE_TURNS[Rules.Tier.REVELATION])
	if step > 0:
		var lo_t2 := mini(Rules.Tier.REVELATION, Rules.tier_for(Rules.total_for(2, wind)) + step)
		return Vector2i(Rules.scale(base_of(action), lo_t2), Rules.scale(base_of(action), Rules.Tier.REVELATION))
	return Rules.outcome_range(base_of(action), wind, action_mult(action))


## Largest damage a heavy hit may deal to this hero.
func heavy_cap() -> int:
	return maxi(1, floori(hero.max_clarity * float(GameData.balance("heavy_cap", 0.4))))


## Damage an intent will really deal (heavy hits are capped).
func intent_value(it: Dictionary) -> int:
	var n := int(it.get("n", 0))
	if opening_rage > 1.0 and String(it.get("t", "")) in ["attack", "heavy", "purge", "reshuffle"]:
		n = ceili(n * opening_rage)
	if String(it.get("t", "")) == "heavy":
		return mini(n, heavy_cap())
	return n


## Intents the enemy executes after the hero's next action. Always visible.
func next_intents() -> Array:
	return intent_turn(0)


## Intents of the k-th enemy turn from now; [{"t": "unknown"}] when it cannot be known (copying enemies).
func intent_turn(k: int) -> Array:
	var game_every := int(enemy.mirror.get("game_every", 0))
	if game_every > 0 and (enemy_turns + 1 + k) % game_every == 0 and enemy.game_id != "":
		return [{"t": "game", "n": 0, "game": enemy.game_id}]
	if not enemy.mirror.is_empty():
		return _mirror_intents() if k == 0 else _unknown(enemy.actions)
	return enemy.turn_intents(k)


func _unknown(count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append({"t": "unknown", "n": 0})
	return out


## The next `depth` enemy turns, each an Array of intents. A blind hero (Heretic's trick) sees one.
func intent_queue(depth: int = 2) -> Array:
	var out: Array = []
	var d := 1 if blind_turns > 0 else depth
	for k in d:
		out.append(intent_turn(k))
	return out


## Rook "Straight line": multiplier of the next Довод from the Доводы in a row before it.
func line_mult() -> float:
	if branch != "rationalism":
		return 1.0
	var steps := mini(line_streak, int(GameData.balance("line_cap", 3)))
	return 1.0 + float(GameData.balance("line_step", 0.25)) * steps


## After a hero action: a landed Довод extends the line; anything else breaks it,
## except actions on oneself with the path perk. Free Жертва is not an action and keeps it.
func _update_line(action: String, tier: int) -> void:
	if branch != "rationalism":
		return
	var before := line_streak
	if action == "argument" and tier > Rules.Tier.NONSENSE:
		line_streak = mini(line_streak + 1, int(GameData.balance("line_cap", 3)))
	elif line_keep_self and action in SELF_ACTIONS:
		return
	else:
		line_streak = 0
	if line_streak == before:
		return
	_ev({"type": "buff", "side": "hero", "kind": "line", "charges": line_streak})
	if line_streak == 0:
		_sys("Прямая линия прервана.")


func can_sacrifice() -> bool:
	return not over and awaiting_game == "" and sacrifice_left > 0 and not double_next \
		and not hero.books.is_empty() and not is_locked("sacrifice")


## Free action, once per debate (a boss: once per phase): burns a shelf book, the next action counts twice.
func sacrifice(idx: int) -> bool:
	if not can_sacrifice() or idx < 0 or idx >= hero.books.size():
		return false
	var inst: Dictionary = hero.books[idx]
	var nm := Books.title(inst)
	sacrifice_left -= 1
	sacrifice_used = sacrifice_left <= 0
	if branch == "absurdism" and not free_sacrifice_used:
		free_sacrifice_used = true
		_sys("Жертва: «%s» остаётся на Полке (Абсурдизм). Следующее действие ×2." % nm)
	else:
		var ash := int(Books.sum([inst], "ash"))
		hero.books.remove_at(idx)
		books_burned += 1
		_ev({"type": "burn", "side": "hero", "book": nm})
		_sys("Жертва: «%s» сгорает навсегда. Следующее действие ×2." % nm)
		_refresh_max()
		if ash > 0:
			_heal(hero, ash)
	double_next = true
	_ev({"type": "sacrifice", "side": "hero"})
	_xp("absurdism", int(GameData.path_xp("sacrifice", 4)))
	if fxv("sacrifice_heal") > 0:
		_heal(hero, int(fxv("sacrifice_heal")))
	changed.emit()
	return true


func can_queen() -> bool:
	return queen_left > 0 and not queen_armed and not over and awaiting_game == ""


## Queen, free, once per debate: the next action gets no enemy answer, the hero acts again.
func queen() -> bool:
	if not can_queen():
		return false
	queen_left -= 1
	queen_armed = true
	_sys("Ферзь: следующий приём, и сразу ещё один.")
	_ev({"type": "buff", "side": "hero", "kind": "queen", "charges": 1})
	changed.emit()
	return true


## The hero's turn: roll, resolve the action, enemy turn, next hero turn.
func act(action: String) -> bool:
	if not can_act() or not ACTION_NAMES.has(action) or is_locked(action):
		return false
	if action == "rethink" and not can_rethink():
		return false
	if action == "decrypt" and not can_decrypt():
		return false
	if action == "algorithm" and not can_algorithm():
		return false
	var planned := next_intents()
	if action in NO_ROLL:
		_act_plain(action)
		_xp_for(action, -1)
		_update_line(action, -1)
		_after_action(planned)
		return true
	var adv := action == "argument" and advantage()
	var r := _roll_d20(adv)
	rolls += 1
	var tier := Rules.tier_for(int(r["total"]))
	tier_counts[tier] += 1
	var n := 0
	var head := "%s · d20 %d" % [ACTION_NAMES[action], int(r["natural"])]
	if adv:
		head = "%s · 2d20 %d/%d" % [ACTION_NAMES[action], int(r["natural"]), int(r["other"])]
	if action == "rethink":
		rethink_left -= 1
	var primed := false
	var stunned := false
	if int(r["total"]) != int(r["natural"]):
		head += " (+%d = %d)" % [int(r["total"]) - int(r["natural"]), int(r["total"])]
	if tier == Rules.Tier.NONSENSE:
		var absurd := GameData.nonsense_line(dice)
		_hero_line("%s · Бессмыслица. Действие срывается.\n«%s»" % [head, absurd], tier)
		_ev({"type": "attack", "side": "hero", "tier": tier, "kind": action, "line": absurd})
		history.append({"kind": action, "n": 0})
	else:
		var mult := action_mult(action)
		var doubled := double_next
		double_next = false
		var eff := tier
		if doubled and tier_step_action(action):
			eff = mini(Rules.Tier.REVELATION, tier + 1)
		var tag := (" (Жертва: ярус +1)" if tier_step_action(action) else " (Жертва ×2)") if doubled else ""
		_ev({"type": "attack", "side": "hero", "tier": tier, "kind": action, "line": ""})
		match action:
			"argument":
				arg_next_mult = 1.0
				n = floori(Rules.scale(argument_base(), tier) * mult)
				if algo_charges > 0:
					algo_charges -= 1
				opener_used = true
				_hero_line("%s · %s ×%s = %d урона%s" % [head, Rules.tier_name(tier), _mult_text(tier), n, tag], tier)
				_hit_enemy(n)
			"question":
				n = Rules.scale(question_base(), eff)
				var st := stun_for(eff)
				if st == 0 and fxv("stun_min") > 0 and int(r["total"]) >= int(fxv("stun_min")) and can_stun():
					st = 1
				_hero_line("%s · %s = %d урона%s%s" % [head, Rules.tier_name(eff), n, ", Ступор %d" % st if st > 0 else "", tag], tier)
				_hit_enemy(n)
				primed = true
				if st > 0 and not over:
					stun_turns = maxi(stun_turns, st)
					stunned = true
					stuns += 1
					if enemy.boss:
						stun_phase_used = true
					_ev({"type": "status", "side": "enemy", "status": "stun", "turns": stun_turns})
					_sys("Ступор: %s пропустит %d ход(а)." % [enemy.name, stun_turns])
				elif eff >= Rules.Tier.STRONG and not can_stun():
					_sys("%s не поддаётся Ступору второй раз за фазу." % enemy.name)
			"provoke":
				var turns := IRRITATE_TURNS[eff]
				var was_irritated := irritate_turns > 0
				irritate_turns = turns
				# The copying enemies answer a Provocation with a hit of its whole Irritation.
				n = turns * irritate_tick()
				_hero_line("%s · %s = Раздражение %d хода%s" % [head, Rules.tier_name(eff), turns, tag], tier)
				_ev({"type": "status", "side": "enemy", "status": "irritate", "turns": turns})
				if was_irritated and fxv("provoke_burst") > 0:
					_sys("Масло в огонь: Раздражение вспыхивает сразу.")
					_hit_enemy(irritate_tick())
			"alibi":
				n = floori(Rules.scale(alibi_base(), tier) * mult)
				hero.shield = n
				_hero_line("%s · %s ×%s = щит %d%s" % [head, Rules.tier_name(tier), _mult_text(tier), n, tag], tier)
				_ev({"type": "shield", "side": "hero", "amount": n})
			"rethink":
				n = floori(Rules.scale(rethink_base(), tier) * mult)
				var healed := hero.heal(n)
				_hero_line("%s · %s ×%s = +%d Ясности%s" % [head, Rules.tier_name(tier), _mult_text(tier), healed, tag], tier)
				if healed > 0:
					_ev({"type": "heal", "side": "hero", "amount": healed})
		history.append({"kind": action, "n": n})
		if tier == Rules.Tier.REVELATION and not stunned and not over:
			skip_next = true
			_sys("Откровение: %s пропускает следующее намерение." % enemy.name)
	question_primed = primed
	r["tier"] = tier
	r["value"] = n
	r["action"] = action
	r["advantage"] = adv
	last_roll = r
	_xp_for(action, tier)
	if tier == Rules.Tier.NONSENSE and fxv("nonsense_bonus") > 0:
		roll_bonus = int(fxv("nonsense_bonus"))
	_update_line(action, tier)
	_after_action(planned)
	return true


## Hero statuses tick down per hero action, then the enemy turn.
func _after_action(planned: Array) -> void:
	if mute_turns > 0:
		mute_turns -= 1
	if blind_turns > 0:
		blind_turns -= 1
	if muddle_turns > 0:
		muddle_turns -= 1
	if reveal_turns > 0:
		reveal_turns -= 1
	if queen_armed and not over:
		# Queen: the enemy does not answer this action; the hero acts again.
		queen_armed = false
		_ev({"type": "buff", "side": "hero", "kind": "queen", "charges": 0})
		_hero_turn_start()
	elif not over:
		_begin_enemy_turn(planned)
	changed.emit()


## Дешифровка: clears every hero status and raises half an Alibi. Algorithm: the next Доводы x1.5.
## No roll, so they always work; Жертва stays armed for the next rolled action.
func _act_plain(action: String) -> void:
	match action:
		"decrypt":
			var names := PackedStringArray()
			for k: String in hero_statuses():
				names.append(HERO_STATUS_NAMES[k])
			muddle_turns = 0
			mute_turns = 0
			blind_turns = 0
			cleanses += 1
			var sh := decrypt_shield()
			hero.shield = sh
			_hero_line("Дешифровка: снято %s, щит %d." % [", ".join(names), sh], Rules.Tier.ARGUMENT)
			_ev({"type": "cleanse", "side": "hero"})
			_ev({"type": "shield", "side": "hero", "amount": sh})
			history.append({"kind": action, "n": sh})
		"algorithm":
			algo_charges = algo_charge_count()
			_hero_line("Алгоритм мыслей: следующие %d Довода ×%s." % [algo_charges, Books.fmt(algo_mult())], Rules.Tier.ARGUMENT)
			_ev({"type": "buff", "side": "hero", "kind": "algorithm", "charges": algo_charges})
			history.append({"kind": action, "n": 0})


# --- hero ---------------------------------------------------------------------

## Raw d20 plus wind. A natural 1 cannot come twice in a row. Updates the wind.
## With advantage two dice are rolled and the better natural is kept ("other" is the dropped one).
func _roll_d20(adv: bool = false) -> Dictionary:
	var nat := _raw_d20()
	var other := 0
	if adv:
		other = _raw_d20()
		if other > nat:
			var t := nat
			nat = other
			other = t
	var pity := false
	if nat == 1 and last_nat == 1:
		nat = dice.range_i(2, 20)
		pity = true
	var wind_used := wind
	var bonus := 0
	if hero.clarity < 10:
		bonus = int(Books.sum(hero.books, "desperate"))
	bonus -= muddle_penalty()
	bonus += roll_bonus
	roll_bonus = 0
	var total := Rules.total_for(nat, wind_used, bonus)
	if nat > 1 and nat < 20:
		total = maxi(2, total)
	wind = Rules.next_wind(nat, total, wind_used)
	last_nat = nat
	_ev({"type": "wind", "from": wind_used, "to": wind})
	return {"natural": nat, "total": total, "wind": wind_used, "pity": pity, "sacrificed": double_next, "other": other}


func _raw_d20() -> int:
	if not forced_rolls.is_empty():
		return int(forced_rolls.pop_front())
	return dice.d(20)


func _hero_turn_start() -> void:
	turn += 1


func _hit_enemy(n: int) -> void:
	var r := enemy.take_damage(n)
	damage_dealt += int(r["taken"])
	_ev({"type": "damage", "side": "enemy", "amount": r["taken"], "absorbed": r["absorbed"]})
	var txt := "%s: −%d Ясности" % [enemy.name, int(r["taken"])]
	if int(r["absorbed"]) > 0:
		txt += " (щит поглотил %d)" % int(r["absorbed"])
	_sys(txt + ".")
	if not enemy.alive():
		_win()


# --- enemy --------------------------------------------------------------------

func _begin_enemy_turn(planned: Array) -> void:
	enemy.shield = 0
	if irritate_turns > 0:
		var tick := irritate_tick()
		irritate_damage += tick
		_sys("Раздражение жжёт: %s." % enemy.name)
		_ev({"type": "irritate", "side": "enemy", "amount": tick})
		_hit_enemy(tick)
		if over:
			return
	if stun_turns > 0:
		stun_turns -= 1
		var names2 := PackedStringArray()
		for it: Dictionary in planned:
			names2.append(intent_text(it))
		_enemy_line("%s в Ступоре и пропускает: %s." % [enemy.name, ", ".join(names2)], -1)
		_ev({"type": "stunned", "side": "enemy"})
		_end_round()
		return
	enemy_turns += 1
	if enemy.mirror.is_empty() and not enemy.program.is_empty():
		enemy.pc = (enemy.pc + enemy.actions) % enemy.program.size()
	if skip_next:
		skip_next = false
		var names := PackedStringArray()
		for it: Dictionary in planned:
			names.append(intent_text(it))
		_enemy_line("%s сбит с толку и пропускает: %s." % [enemy.name, ", ".join(names)], -1)
		_end_round()
		return
	_run_intents(planned.duplicate())


func _run_intents(queue: Array) -> void:
	while not queue.is_empty():
		if over:
			return
		var it: Dictionary = queue.pop_front()
		if String(it.get("t", "")) == "game":
			var gid := String(it.get("game", enemy.game_id))
			if interactive_games:
				_pending = queue
				awaiting_game = gid
				_ev({"type": "game_start", "side": "enemy", "id": gid})
				_sys("%s: Игра." % enemy.name)
				game_requested.emit(gid)
				return
			_play_game(gid, _auto_outcome())
			continue
		_exec(it)
	_end_round()


func _end_round() -> void:
	echo_boost = 1.0
	opening_rage = 1.0
	hero.shield = 0
	if irritate_turns > 0:
		irritate_turns -= 1
	if not over:
		_check_phase()
		_hero_turn_start()


func _auto_outcome() -> String:
	if game_policy is float or game_policy is int:
		return "success" if dice.chance(float(game_policy)) else "fail"
	return String(game_policy)


## Called by the screen when the mini-game scene finished: "success" | "fail" | "half" (fallback).
func resolve_minigame(result: String) -> void:
	if awaiting_game == "":
		return
	var gid := awaiting_game
	awaiting_game = ""
	var queue := _pending
	_pending = []
	_play_game(gid, result)
	_run_intents(queue)
	changed.emit()


## Effects of the boss games. "half" is the fallback: the failure at half strength.
func _play_game(gid: String, result: String) -> void:
	games_played += 1
	_ev({"type": "game", "side": "enemy", "id": gid, "outcome": result})
	_sys("Игра «%s»: %s." % [gid, {"success": "успех", "fail": "провал", "half": "фоллбэк, половина эффекта"}.get(result, result)])
	var ok := result == "success"
	var half := result == "half"
	match gid:
		"rook_lanes":
			if ok:
				arg_next_mult = 1.5
				_enemy_line("%s оглушён: ваш следующий Довод ×1.5." % enemy.name, -1)
			else:
				_hurt_hero(2 if half else 4)
		"bishop_fire":
			if ok:
				_ev({"type": "ricochet", "side": "enemy", "amount": 6})
				_hit_enemy(6)
			elif half:
				_hurt_hero(3)
			else:
				_purge_book()
		"knight_pedestals":
			if ok:
				reveal_turns = 4
				blind_turns = 0
			else:
				blind_turns = 2 if half else 4
				_hero_status("blind", blind_turns)
		"queen_cipher":
			if ok:
				arg_next_mult = 1.5
			else:
				mute_turns = 1 if half else 2
				_hero_status("mute", mute_turns)
		"librarian_echo":
			if ok:
				skip_next = true
			else:
				echo_boost = 1.25 if half else 1.5


func _hurt_hero(n: int) -> void:
	if over or n <= 0:
		return
	var r := hero.take_damage(n)
	damage_taken += int(r["taken"])
	_ev({"type": "damage", "side": "hero", "amount": r["taken"], "absorbed": r["absorbed"]})
	_sys("%s: −%d Ясности." % [hero.name, int(r["taken"])])
	if not hero.alive():
		_lose()


func _exec(it: Dictionary) -> void:
	var t := String(it.get("t", "attack"))
	var n := intent_value(it)
	match t:
		"windup":
			_enemy_line("%s замахивается." % enemy.name, -1)
			_ev({"type": "windup", "side": "enemy"})
		"shield":
			enemy.shield += n
			_enemy_line("%s: %s" % [enemy.name, intent_text(it)], -1)
			_ev({"type": "shield", "side": "enemy", "amount": n})
		"heal":
			_enemy_line("%s: %s" % [enemy.name, intent_text(it)], -1)
			_heal(enemy, n)
		"unknown":
			pass
		_:
			if n <= 0:
				_enemy_line("%s повторяет пустоту: ничего не происходит." % enemy.name, -1)
				return
			var tier := Rules.Tier.ARGUMENT if t == "attack" else Rules.Tier.STRONG
			_enemy_line("%s: %s" % [enemy.name, intent_text(it, n)], tier)
			_ev({"type": "attack", "side": "enemy", "tier": tier, "kind": t, "line": ""})
			var blocked := true
			for h in int(it.get("hits", 1)):
				if over:
					return
				if not _hit_hero(n):
					blocked = false
			if over:
				return
			if t == "purge" and not blocked:
				_purge_book()
			elif t == "reshuffle":
				_reshuffle()
			elif t == "muddle" and not blocked:
				muddle_turns = maxi(muddle_turns, maxi(1, int(GameData.balance("muddle_turns", 2)) - int(fxv("status_short"))))
				_hero_status("muddle", muddle_turns)
			elif t == "mute" and not blocked:
				mute_turns = maxi(mute_turns, maxi(1, int(GameData.balance("mute_turns", 2)) - int(fxv("status_short"))))
				_hero_status("mute", mute_turns)


## Enemy attack on the hero. Returns true if Alibi absorbed it whole.
func _hit_hero(n: int) -> bool:
	var r := hero.take_damage(n)
	var absorbed := int(r["absorbed"])
	var taken := int(r["taken"])
	damage_taken += taken
	_ev({"type": "damage", "side": "hero", "amount": taken, "absorbed": absorbed})
	var txt := "%s: −%d Ясности" % [hero.name, taken]
	if absorbed > 0:
		txt += " (Алиби поглотило %d)" % absorbed
	_sys(txt + ".")
	if not hero.alive():
		_lose()
		return false
	var full := absorbed >= n
	if absorbed > 0 and (full or branch == "skepticism"):
		var rmult := Books.ricochet_mult(hero.books) * fxv("ricochet_mult", 1.0)
		if irritate_turns > 0 and full:
			rmult *= 2.0
		var back := floori(absorbed * rmult)
		if back > 0:
			ricochets += 1
			_xp("skepticism", int(GameData.path_xp("ricochet", 2)))
			_sys("Рикошет: %s получает %d." % [enemy.name, back])
			_ev({"type": "ricochet", "side": "enemy", "amount": back})
			_hit_enemy(back)
	return full


func _hero_status(id: String, turns: int) -> void:
	if first_status_turn == 0:
		first_status_turn = turn + 1
	_sys("%s: %d хода. Дешифровка снимает." % [HERO_STATUS_NAMES[id], turns])
	_ev({"type": "status", "side": "hero", "status": id, "turns": turns})


func _purge_book() -> void:
	if hero.books.is_empty():
		return
	var junk: Array = []
	for i in hero.books.size():
		if Books.is_junk(hero.books[i]):
			junk.append(i)
	var idx: int = dice.pick(junk) if not junk.is_empty() else dice.range_i(0, hero.books.size() - 1)
	var nm := Books.title(hero.books[idx])
	hero.books.remove_at(idx)
	books_burned += 1
	_ev({"type": "burn", "side": "hero", "book": nm})
	_enemy_line("Очистка сжигает «%s» на вашей Полке." % nm, -1)
	_refresh_max()


## Kain rewrites his own program: the order changes, the cycle restarts, windups stay before heavy hits.
func _reshuffle() -> void:
	var core: Array = enemy.program.filter(func(it: Dictionary) -> bool: return String(it.get("t", "")) != "windup")
	dice.shuffle(core)
	enemy.program = Combatant.normalize_program(core)
	enemy.pc = 0
	_enemy_line("%s перестраивает свою программу." % enemy.name, -1)


func _check_phase() -> void:
	if over or not enemy.boss or enemy.phase >= 2:
		return
	if enemy.clarity * 2 > enemy.max_clarity:
		return
	enemy.phase = 2
	if not enemy.program_b.is_empty():
		enemy.program = enemy.program_b.duplicate(true)
	enemy.pc = 0
	enemy.actions = enemy.actions_b
	sacrifice_used = false
	sacrifice_left = 1 + int(fxv("sacrifice_extra"))
	stun_phase_used = false
	_sys("Фаза II: %s переходит ко второй программе." % enemy.name)
	_ev({"type": "phase", "side": "enemy"})


## What the copying enemy will do next: the hero's previous action(s), x mult (Echo: fixed number).
func _mirror_intents() -> Array:
	var count := enemy.actions
	var mult := float(enemy.mirror.get("mult2" if enemy.phase >= 2 else "mult", 1.0)) * echo_boost
	var default_n := int(enemy.mirror.get("default", 8))
	var fixed := int(enemy.mirror.get("fixed", 0))
	var out: Array = []
	for i in count:
		var idx := history.size() - count + i
		if idx < 0:
			out.append({"t": "attack", "n": default_n, "echo": true})
			continue
		var h: Dictionary = history[idx]
		var n := ceili(float(h["n"]) * mult - 0.0001)
		if fixed > 0 and int(h["n"]) > 0:
			n = ceili(float(fixed) * echo_boost - 0.0001)
		var kind := String(h["kind"])
		var t := "heal" if kind == "rethink" else ("shield" if kind in ["alibi", "decrypt"] else "attack")
		out.append({"t": t, "n": n, "echo": true})
	return out


# --- helpers ------------------------------------------------------------------

static func intent_text(it: Dictionary, value: int = -1) -> String:
	var t := String(it.get("t", "attack"))
	var n := int(it.get("n", 0)) if value < 0 else value
	var s: String = INTENT_NAMES.get(t, t)
	if t not in ["windup", "game", "unknown"]:
		s += " %d" % n
		if int(it.get("hits", 1)) > 1:
			s += "×%d" % int(it["hits"])
	if bool(it.get("echo", false)):
		s = "Эхо: " + s
	return s


static func intent_hint(it: Dictionary) -> String:
	match String(it.get("t", "attack")):
		"attack":
			return "Бьёт по Ясности. Алиби поглощает урон; если поглотит целиком, враг получит Рикошет."
		"heavy":
			return "Тяжёлый удар после Замаха. Алиби поглощает урон; если поглотит целиком, враг получит Рикошет."
		"shield":
			return "Враг закрывается щитом: он поглотит ваш следующий Довод."
		"purge":
			return "Удар сожжёт книгу с вашей Полки, если Алиби не поглотит его целиком (шум горит первым)."
		"reshuffle":
			return "Удар, после которого враг перемешивает свою программу."
		"windup":
			return "Замах: враг ничего не делает. Следующий ход он ударит тяжело."
		"heal":
			return "Враг повторяет ваше Переосмысление и восстанавливает Ясность."
		"muddle":
			return "Удар; если Алиби не поглотит его целиком, на вас Смятение: −3 к броскам 2 хода. Снимает Дешифровка."
		"mute":
			return "Удар; если Алиби не поглотит его целиком, на вас Немота: сильнейшая книга молчит 2 хода. Снимает Дешифровка."
		"game":
			return "Игра Хранителя: мини-игра решает, что получит каждая сторона."
	return ""


func _mult_text(tier: int) -> String:
	return Books.fmt(Rules.TIER_MULT[tier])


func _refresh_max() -> void:
	if not hero.is_hero:
		return
	hero.max_clarity = hero.base_max + int(Books.sum(hero.books, "maxhp"))
	hero.clarity = mini(hero.clarity, hero.max_clarity)


func _win() -> void:
	if over:
		return
	over = true
	outcome = "won"
	_sys("%s убеждён." % enemy.name)
	_ev({"type": "over", "outcome": outcome})


func _lose() -> void:
	if over:
		return
	over = true
	outcome = "lost"
	_sys("Вы теряете нить.")
	_ev({"type": "over", "outcome": outcome})


func _heal(c: Combatant, amount: int) -> void:
	var h := c.heal(amount)
	if h > 0:
		_ev({"type": "heal", "side": "hero" if c == hero else "enemy", "amount": h})


func _sys(text: String) -> void:
	log.append({"side": "sys", "text": text, "tier": -1})


func _hero_line(text: String, tier: int) -> void:
	log.append({"side": "hero", "text": text, "tier": tier})


func _enemy_line(text: String, tier: int) -> void:
	log.append({"side": "enemy", "text": text, "tier": tier})


func _ev(e: Dictionary) -> void:
	events.append(e)
