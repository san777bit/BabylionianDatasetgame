extends SceneTree
## Balance simulator (v4): plays many debates with a simple bot and prints averages.
## Each wing's enemies are fought by a hero built the way a run would have built it by then.
##   godot --headless --path . -s res://tools/simulate.gd -- [runs] [branch] [hp fraction at fight start] [v4]
## "v4" locks Вопрос / Провокация / Переосмысление (baseline of the v4 bot).
## Column "q/p/r/a/g/d": average uses per fight of Вопрос, Провокация, Переосмысление, Алиби, Алгоритм, Дешифровка.

## Build per wing: shelf size and how many Decryption finds the bot picks the best of per slot.
## Share of max Clarity the hero walks into a fight with (attrition between sanctuaries).
var start_hp_frac := 0.75
var v4_only := false
## Optional 5th argument: comma list of enemy ids to simulate (the rest is skipped).
var only := PackedStringArray()

const BUILDS := {
	1: {"books": 3, "picks": 1},
	2: {"books": 4, "picks": 2},
	3: {"books": 5, "picks": 2},
	4: {"books": 5, "picks": 3},
	5: {"books": 5, "picks": 3},
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 2000
	var branch := String(args[1]) if args.size() > 1 else "rationalism"
	start_hp_frac = float(args[2]) if args.size() > 2 else 0.75
	v4_only = args.size() > 3 and String(args[3]) == "v4"
	only = String(args[4]).split(",") if args.size() > 4 else PackedStringArray()
	# Balance experiments without editing data/balance.json: SIM_BAL='{"irritate_damage": 2}'.
	var over: Variant = JSON.parse_string(OS.get_environment("SIM_BAL")) if OS.get_environment("SIM_BAL") != "" else null
	if over is Dictionary:
		GameData.dict("balance").merge(over, true)
		print("balance override: ", over)
	print("runs=%d branch=%s start_hp=%.0f%%" % [runs, branch, start_hp_frac * 100.0])
	print("%-4s %-24s %6s %6s %7s %7s %6s %-24s %s" % ["wing", "enemy", "win%", "turns", "hpLost%", "burned", "ricoch", "q/p/r/a/g/d", "tiers N/C/A/S/R"])
	var normal_turns := 0.0
	var normal_n := 0
	for w in [1, 2, 3, 4]:
		var wd := GameData.wing(w)
		for eid: String in (wd["enemies"] as Dictionary):
			var r := _sim(w, eid, runs, branch, false)
			normal_turns += float(r["turns"])
			normal_n += 1
		_sim(w, String(wd["boss"]), runs, branch, true)
	_sim(5, "librarian", runs, branch, true)
	print("average normal fight length: %.2f turns" % (normal_turns / maxf(1, normal_n)))
	quit()


const PATH_PLAN := ["top", "a1", "evo", "a2", "queen", "b1", "b2"]
## Nodes of the main branch before a fight of wing w (5 = the Librarian): the pace of the
## smoke bots with cost_base 25 (evolution by Wing III, the Queen for the finale).
const PATH_BY_WING := {1: 0, 2: 1, 3: 3, 4: 4, 5: 5}


static func build_hero(w: int, branch: String, dice: Dice) -> Hero:
	var b: Dictionary = BUILDS[w]
	var h := Hero.create(GameData.balance("start_books", []))
	h.guardians = w - 1
	# Paths: a typical spend of ~9 points over a run, all in the chosen branch.
	for slot: String in PATH_PLAN.slice(0, PATH_BY_WING[w]):
		h.points += 1
		h.take(branch, slot)
	var pool: Array = []
	for id: String in GameData.dict("books"):
		if bool(GameData.book(id).get("pool", true)):
			pool.append(id)
	while h.shelf.size() < int(b["books"]):
		var best_q := -1
		var best_id := ""
		for k in int(b["picks"]):
			var id := String(dice.pick(pool))
			var q := Books.quality_for(dice.d(20))
			if q > best_q:
				best_q = q
				best_id = id
		h.add_book(Books.make(best_id, best_q))
	h.clarity = h.max_clarity()
	return h


func _sim(w: int, eid: String, runs: int, branch: String, boss: bool) -> Dictionary:
	if not only.is_empty() and not only.has(eid):
		return {"win": 0.0, "turns": 0.0}
	var wins := 0
	var turns := 0
	var lost_pct := 0.0
	var burned := 0
	var ricochets := 0
	var tiers: Array[int] = [0, 0, 0, 0, 0]
	var uses := {}
	for i in runs:
		var dice := Dice.new(i * 7919 + 13)
		var h := build_hero(w, branch, dice)
		var deb := Debate.new(h.to_combatant(), Combatant.from_enemy(eid, 0 if boss else w), dice, h.branch)
		deb.apply_paths(h.fx())
		deb.boss = boss
		deb.finale = eid == "librarian"
		if v4_only:
			deb.locks = ["question", "provoke", "rethink", "algorithm", "decrypt"]
		deb.hero.clarity = maxi(1, roundi(deb.hero.max_clarity * start_hp_frac))
		var start_hp := deb.hero.clarity
		deb.start()
		var g := 0
		while not deb.over and g < 150:
			g += 1
			_policy(deb)
		if deb.outcome == "won":
			wins += 1
			lost_pct += 100.0 * (start_hp - deb.hero.clarity) / maxf(1, deb.hero.max_clarity)
		turns += deb.turn
		burned += deb.books_burned
		ricochets += deb.ricochets
		for t in 5:
			tiers[t] += deb.tier_counts[t]
		for hh: Dictionary in deb.history:
			uses[String(hh["kind"])] = int(uses.get(String(hh["kind"]), 0)) + 1
	var total_rolls := 0
	for t in tiers:
		total_rolls += t
	var dist := "/".join(PackedStringArray(tiers.map(func(x: int) -> String: return "%d" % roundi(100.0 * x / maxf(1, total_rolls)))))
	var use_txt := "%.1f/%.1f/%.1f/%.1f/%.1f/%.1f" % [float(uses.get("question", 0)) / runs, float(uses.get("provoke", 0)) / runs,
		float(uses.get("rethink", 0)) / runs, float(uses.get("alibi", 0)) / runs, float(uses.get("algorithm", 0)) / runs,
		float(uses.get("decrypt", 0)) / runs]
	print("%-4d %-24s %5.1f%% %6.1f %6.1f%% %7.2f %6.2f %-24s %s" % [w, eid, 100.0 * wins / runs, float(turns) / runs,
		lost_pct / maxf(1, wins), float(burned) / runs, float(ricochets) / runs, use_txt, dist])
	return {"win": float(wins) / runs, "turns": float(turns) / runs}


## One hero turn of a reasonable bot: reads the visible intent, blocks big hits with Alibi,
## sacrifices the weakest book to survive, to finish, or (on a boss) on a heavy hit.
static func _policy(deb: Debate) -> void:
	if deb.awaiting_game != "":
		deb.resolve_minigame("half")
		return
	var hero := deb.hero
	var enemy := deb.enemy
	var intents := deb.next_intents()
	var incoming := _incoming(deb, intents)
	if deb.can_sacrifice():
		var weakest := 0
		var weakest_v := 999.0
		for i in hero.books.size():
			var v := Books.value(hero.books[i]) + 10.0 * Books.quality(hero.books[i])
			if v < weakest_v:
				weakest_v = v
				weakest = i
		var finish := deb.preview("argument").x * 2 >= enemy.clarity + enemy.shield
		if incoming >= hero.clarity and incoming > 0:
			deb.sacrifice(weakest)
		elif finish and (deb.boss or Books.is_junk(hero.books[weakest])):
			deb.sacrifice(weakest)
		elif deb.boss and incoming >= deb.heavy_cap() * 0.8:
			deb.sacrifice(weakest)
	# Queen: the extra action right before a heavy hit or to finish.
	if deb.can_queen() and (incoming >= deb.heavy_cap() * 0.8 or enemy.clarity * 3 < enemy.max_clarity):
		deb.queen()
	deb.act(choose_action(deb, incoming))


## v5 choice between the five moves by rough expected value.
static func choose_action(deb: Debate, incoming: int) -> String:
	var hero := deb.hero
	var enemy := deb.enemy
	var ok := func(a: String) -> bool: return not deb.is_locked(a)
	var arg_exp := deb.argument_base() * deb.action_mult("argument") * (1.1 if deb.advantage() else 0.95)
	var enemy_hp := enemy.clarity + enemy.shield
	# Finish him.
	if arg_exp >= enemy_hp:
		return "argument"
	var alibi_exp := deb.alibi_base() * deb.action_mult("alibi") * 0.9
	var block := false
	if incoming > 0 and ok.call("alibi"):
		if hero.clarity <= incoming or alibi_exp >= incoming * 0.75:
			block = true
		elif hero.clarity * 2 < hero.max_clarity and alibi_exp >= incoming * 0.5:
			block = true
	# Дешифровка: Смятение or Немота cost more than half a turn.
	if ok.call("decrypt") and deb.can_decrypt() and (deb.muddle_turns > 0 or deb.mute_turns > 0) 			and hero.clarity > incoming - deb.decrypt_shield() and not block:
		return "decrypt"
	# Алгоритм мыслей on a quiet enemy turn of a long fight.
	if ok.call("algorithm") and deb.can_algorithm() and incoming == 0 and enemy_hp > arg_exp * 2.5:
		return "algorithm"
	# Question: chance of Stupor cancels the coming hit and primes Advantage.
	if ok.call("question") and deb.can_stun() and deb.stun_turns == 0 and incoming >= 6:
		var p := stun_chance(deb)
		var alibi_val := minf(alibi_exp, incoming) + (0.5 * incoming if alibi_exp >= incoming else 0.0)
		if hero.clarity > incoming and p * incoming + deb.question_base() * 0.95 >= (alibi_val if block else arg_exp):
			return "question"
	if block:
		return "alibi"
	# Rethink when hurt and nothing big is coming.
	if ok.call("rethink") and deb.can_rethink():
		var missing := hero.max_clarity - hero.clarity
		if hero.clarity * 2 < hero.max_clarity and missing >= deb.rethink_base() and incoming <= hero.clarity / 3:
			return "rethink"
	# Provocation on a long fight when the enemy is not irritated yet.
	if ok.call("provoke") and deb.irritate_turns <= 0 and incoming <= hero.clarity / 4:
		var fight_left := enemy_hp / maxf(1.0, arg_exp)
		var prov_exp := deb.irritate_tick() * minf(3.2, fight_left)
		if prov_exp >= arg_exp:
			return "provoke"
	return "argument"


## Chance that the next roll reaches 15 (Strong) with the current wind.
static func stun_chance(deb: Debate) -> float:
	var hits := 1
	for nat in range(2, 20):
		if Rules.total_for(nat, deb.wind) >= 15:
			hits += 1
	if deb.double_next:
		hits = 0
		for nat in range(2, 21):
			if Rules.total_for(nat, deb.wind) >= 8:
				hits += 1
	return hits / 20.0


static func _incoming(deb: Debate, intents: Array) -> int:
	var total := 0
	for it: Dictionary in intents:
		if String(it.get("t", "")) in ["attack", "heavy", "muddle", "mute"]:
			total += deb.intent_value(it)
	return total
