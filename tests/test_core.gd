extends SceneTree
## Core rules tests (v3). Run:
##   godot --headless --path . -s res://tests/test_core.gd

var failures := 0
var checks := 0


func _init() -> void:
	# Mechanics are checked on fixed numbers; tuning in data/balance.json must not break them.
	GameData.dict("balance").merge({"base_argument": 6, "base_alibi": 10, "win_heal": 3}, true)
	test_rules()
	test_books()
	test_hex()
	test_map()
	test_movement()
	test_hero()
	test_damage_and_tiers()
	test_wind()
	test_alibi_and_ricochet()
	test_sacrifice()
	test_v5_moves()
	test_buffs_and_hero_statuses()
	test_algorithm()
	test_boss_phase()
	test_openings()
	test_boss_games()
	test_book_properties()
	test_meta_heir()
	test_random_debates()
	test_data_integrity()
	test_die_faces()
	test_ui_skin()
	test_audio_settings()
	print("\n%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL: ", what)


# --- helpers --------------------------------------------------------------------

func intents(spec: Array) -> Array:
	var kinds := {"a": "attack", "s": "shield", "h": "heavy", "p": "purge", "r": "reshuffle", "m": "muddle", "c": "mute"}
	var out: Array = []
	for it: Array in spec:
		out.append({"t": kinds[it[0]], "n": it[1]})
	return out


func enemy_with(program: Array, hp: int = 50, actions: int = 1) -> Combatant:
	var e := Combatant.new()
	e.name = "Тестовый враг"
	e.max_clarity = hp
	e.clarity = hp
	e.program = intents(program)
	e.actions = actions
	e.actions_b = actions
	return e


## Debate with a hero holding `books` ([[id, quality], ...]) against `e`.
func duel(books: Array, e: Combatant, branch: String = "", rolls: Array = []) -> Debate:
	var h := Hero.create([])
	for b: Array in books:
		h.add_book(Books.make(String(b[0]), int(b[1])))
	h.clarity = h.max_clarity()
	var d := Debate.new(h.to_combatant(), e, Dice.new(7), branch)
	d.forced_rolls = rolls
	d.start()
	return d


# --- rules ----------------------------------------------------------------------

func test_rules() -> void:
	ok(Rules.tier_for(1) == Rules.Tier.NONSENSE, "1 is nonsense")
	ok(Rules.tier_for(2) == Rules.Tier.CONFUSION and Rules.tier_for(7) == Rules.Tier.CONFUSION, "2-7 confusion")
	ok(Rules.tier_for(8) == Rules.Tier.ARGUMENT and Rules.tier_for(14) == Rules.Tier.ARGUMENT, "8-14 argument")
	ok(Rules.tier_for(15) == Rules.Tier.STRONG and Rules.tier_for(19) == Rules.Tier.STRONG, "15-19 strong")
	ok(Rules.tier_for(20) == Rules.Tier.REVELATION, "20 revelation")
	ok(Rules.scale(6, Rules.Tier.NONSENSE) == 0, "nonsense scales to 0")
	ok(Rules.scale(6, Rules.Tier.CONFUSION) == 3, "x0.5")
	ok(Rules.scale(6, Rules.Tier.ARGUMENT) == 6, "x1")
	ok(Rules.scale(8, Rules.Tier.STRONG) == 10, "x1.25")
	ok(Rules.scale(6, Rules.Tier.REVELATION) == 9, "x1.5")
	ok(Rules.scale(1, Rules.Tier.CONFUSION) == 1, "at least 1 unless failed")


func test_books() -> void:
	ok(Books.quality_for(1) == 0 and Books.quality_for(7) == 0, "decryption 1-7 junk")
	ok(Books.quality_for(8) == 1 and Books.quality_for(14) == 1, "decryption 8-14 normal")
	ok(Books.quality_for(15) == 2 and Books.quality_for(19) == 2, "decryption 15-19 strong")
	ok(Books.quality_for(20) == 3, "decryption 20 rare")
	var junk := Books.make("pocket_logic", 0)
	ok(Books.kind(junk) == "" and Books.value(junk) == 0.0, "junk has no property")
	ok(Books.sum([junk], "arg") == 0.0, "junk adds nothing")
	var n := Books.make("pocket_logic", 1)
	var s := Books.make("pocket_logic", 2)
	var r := Books.make("pocket_logic", 3)
	ok(Books.value(n) == 2.0 and Books.value(s) == 3.0 and Books.value(r) == 5.0, "arg book values by quality")
	ok(Books.describe(n) == "+2 к Доводу", "describe: %s" % Books.describe(n))
	ok(Books.ricochet_mult([Books.make("great_index", 3)]) == 1.5, "ricochet x1.5")
	ok(Books.ricochet_mult([]) == 0.5, "no ricochet book: 50%")


func test_hex() -> void:
	ok(Hex.distance(Vector2i(0, 0), Vector2i(2, -1)) == 2, "distance")
	ok(Hex.ring(Vector2i.ZERO, 2).size() == 12, "ring 2 size")
	for d in Hex.DIAGONALS:
		ok(Hex.distance(Vector2i.ZERO, d) == 2, "diagonal distance 2")
	var p := Hex.to_pixel(Vector2i(3, -2), 30.0)
	ok(Hex.from_pixel(p, 30.0) == Vector2i(3, -2), "pixel roundtrip")


func test_map() -> void:
	var sizes := {1: 30, 2: 45, 3: 55, 4: 65}
	for w in [1, 2, 3, 4]:
		var m := HexMap.generate(w, 1234 + w)
		var wd := GameData.wing(w)
		ok(int(wd["size"]) == int(sizes[w]), "wing %d size %d" % [w, sizes[w]])
		ok(m.cells.size() >= int(sizes[w]), "wing %d generated size" % w)
		ok(m.type_at(m.lair) == "lair", "wing %d lair" % w)
		ok(m.bfs(m.start).has(m.lair), "wing %d lair reachable" % w)
		ok(not m.cells_of("sanctuary").is_empty(), "wing %d has sanctuary" % w)
		ok(bool(m.cell(m.start)["revealed"]), "start revealed")
		var layout: Dictionary = wd.get("layout", {})
		for t: String in layout:
			ok(m.cells_of(t).size() == int(layout[t]), "wing %d fixed count of %s: %d" % [w, t, m.cells_of(t).size()])
		for c: Vector2i in m.cells:
			ok(m.type_at(c) in ["empty", "shelf", "encounter", "sanctuary", "stairs", "lair"], "wing %d no riddle/burnt halls (%s)" % [w, m.type_at(c)])
		var route := m.route(m.start, m.lair)
		ok(route.size() >= 2 and route[0] == m.start and route[route.size() - 1] == m.lair, "wing %d route start->lair" % w)
	var a := HexMap.generate(2, 99)
	var b := HexMap.generate(2, 99)
	ok(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "same seed, same map")
	var c := HexMap.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	ok(c.cells.size() == a.cells.size() and c.lair == a.lair, "map save roundtrip")
	# Tutorial: shelf, Bully, shelf, Babbler along the route.
	var t := HexMap.generate(1, 5, {"tutorial": true})
	var tut := {}
	for cell: Vector2i in t.cells:
		if t.cell(cell).has("tutorial"):
			tut[int(t.cell(cell)["tutorial"])] = cell
	ok(tut.size() == 4, "tutorial places 4 halls")
	if tut.size() == 4:
		ok(t.type_at(tut[0]) == "shelf" and t.type_at(tut[2]) == "shelf", "tutorial shelves")
		ok(String(t.cell(tut[1])["enemy"]) == "bully" and String(t.cell(tut[3])["enemy"]) == "babbler", "tutorial debates: Bully, Babbler")
		var d0 := int(t.bfs(t.start)[tut[0]])
		var d3 := int(t.bfs(t.start)[tut[3]])
		ok(d0 < d3, "tutorial order along the route")
	ok(t.cells_of("shelf").size() == 4 and t.cells_of("encounter").size() == 3, "tutorial keeps the wing composition")


func _line_map() -> HexMap:
	var m := HexMap.new()
	for q in range(-4, 5):
		for r in range(-4, 5):
			if Hex.distance(Vector2i(q, r), Vector2i.ZERO) <= 4:
				m.cells[Vector2i(q, r)] = HexMap._blank()
				m.cells[Vector2i(q, r)]["type"] = "empty"
	return m


func test_movement() -> void:
	var m := _line_map()
	var r := Movement.reachable(m, Vector2i.ZERO, 3)
	ok(r.size() == 36, "3 steps in any direction: 36 halls (%d)" % r.size())
	ok(int(r[Vector2i(2, 0)]["cost"]) == 2 and (r[Vector2i(2, 0)]["path"] as Array).size() == 2, "path and cost")
	ok(not r.has(Vector2i(4, 0)), "no further than 3")
	m.cells[Vector2i(1, 0)]["type"] = "encounter"
	m.cells[Vector2i(1, -1)]["type"] = "encounter"
	m.cells[Vector2i(0, 1)]["type"] = "encounter"
	var b := Movement.reachable(m, Vector2i.ZERO, 3)
	ok(b.has(Vector2i(1, 0)), "can walk into a debate")
	ok(not b.has(Vector2i(2, 0)) or int(b[Vector2i(2, 0)]["cost"]) == 3, "debates block the way through")
	for c: Vector2i in b:
		for step: Vector2i in (b[c]["path"] as Array).slice(0, -1):
			ok(not m.is_blocking(step), "path never passes through a debate")


# --- hero -----------------------------------------------------------------------

func test_hero() -> void:
	var h := Hero.create(GameData.balance("start_books"))
	ok(h.max_clarity() == 30 and h.clarity == 30, "hero starts with 30 Clarity")
	ok(h.shelf.size() == 1, "one starting book")
	h.defeat_guardian()
	ok(h.max_clarity() == 35 and h.clarity == 35, "+5 max Clarity per Guardian, healed")
	for i in 6:
		h.add_book(Books.make("pocket_logic", 1))
	ok(h.shelf.size() == Hero.SHELF_MAX, "shelf holds at most 5")
	ok(not h.add_book(Books.make("pocket_logic", 1)), "sixth book refused")
	ok(h.replace_book(0, Books.make("great_index", 2)) and h.shelf[0]["id"] == "great_index", "replace a book")
	ok(h.piece == "pawn" and h.branch == "", "pawn without branch")
	ok(h.choose_branch("skepticism") and h.piece == "bishop" and h.branch == "skepticism", "skepticism -> bishop")
	ok(not h.choose_branch("absurdism") and h.branch == "skepticism", "branch is chosen once")
	var h2 := Hero.create([])
	h2.choose_branch("rationalism")
	ok(h2.piece == "rook", "rationalism -> rook")
	var h3 := Hero.create([])
	h3.choose_branch("absurdism")
	ok(h3.piece == "knight", "absurdism -> knight")
	ok(Hero.create([], {"id": "great_index", "q": 2}).shelf.size() == 1, "heir book starts on the shelf")
	var back := Hero.from_dict(JSON.parse_string(JSON.stringify(h.to_dict())))
	ok(back.shelf.size() == h.shelf.size() and back.branch == h.branch and back.guardians == h.guardians, "hero save roundtrip")
	var hm := Hero.create([])
	hm.add_book(Books.make("happy_stone", 1))
	ok(hm.max_clarity() == 33, "maxhp book adds to max Clarity")
	var cmb := h.to_combatant()
	ok(cmb.books == h.shelf, "combatant shares the shelf")


# --- debate -------------------------------------------------------------------

func test_damage_and_tiers() -> void:
	var d := duel([], enemy_with([["a", 5]]), "", [10])
	d.act("argument")
	ok(d.enemy.clarity == 44, "Довод 6 on 8-14 (x1): %d" % d.enemy.clarity)
	ok(d.hero.clarity == 25, "enemy hits for its number: %d" % d.hero.clarity)
	d = duel([], enemy_with([["a", 5]]), "", [1])
	d.act("argument")
	ok(d.enemy.clarity == 50 and d.history[0]["n"] == 0, "1 = Бессмыслица, the action fails")
	d = duel([], enemy_with([["a", 5]]), "", [20])
	d.act("argument")
	ok(d.enemy.clarity == 41, "20 = Откровение x1.5 = 9")
	ok(d.hero.clarity == 30, "Откровение: the enemy skips its intent")
	d = duel([], enemy_with([["a", 1]]), "", [4])
	d.act("argument")
	ok(d.enemy.clarity == 47, "2-7 = Путаница x0.5 = 3")


func test_wind() -> void:
	var d := duel([], enemy_with([["a", 1]], 200), "", [4, 4, 4, 4, 10, 16, 3])
	d.act("argument")
	ok(d.wind == 4, "a roll below 8 adds wind +4 (%d)" % d.wind)
	d.act("argument")
	ok(int(d.last_roll["total"]) == 8 and d.wind == 4, "4 + wind 4 = 8, wind stays (%d, %d)" % [int(d.last_roll["total"]), d.wind])
	d.wind = 8
	d.act("argument")
	ok(int(d.last_roll["total"]) == 12, "wind 8 lifts 4 to 12")
	d.wind = 12
	d.act("argument")
	ok(int(d.last_roll["total"]) == 16 and d.wind == 0, "15+ resets the wind")
	d.act("argument")
	d.act("argument")
	ok(d.wind == 0, "16 keeps the calm")
	d.act("argument")
	ok(d.wind == 4, "3 raises the wind again")
	d.wind = 12
	d.forced_rolls = [1]
	d.act("argument")
	ok(d.wind == 12, "wind is capped at +12")
	var e := duel([], enemy_with([["a", 1]], 200), "", [1, 1])
	e.act("argument")
	e.act("argument")
	ok(int(e.last_roll["natural"]) != 1 and bool(e.last_roll["pity"]), "a natural 1 never comes twice in a row")
	var f := duel([], enemy_with([["a", 1]], 200))
	ok(f.preview("argument") == Vector2i(3, 9), "Довод range 3-9 without wind: %s" % str(f.preview("argument")))
	f.wind = 8
	ok(f.preview("argument") == Vector2i(6, 9), "wind 8: worst roll is a plain Довод: %s" % str(f.preview("argument")))
	ok(f.preview("alibi") == Vector2i(10, 15), "Алиби 10 range with wind 8: %s" % str(f.preview("alibi")))


func test_alibi_and_ricochet() -> void:
	var d := duel([], enemy_with([["a", 6]]), "", [10])
	d.act("alibi")
	ok(d.hero.clarity == 30, "Алиби 10 absorbs Удар 6")
	ok(d.enemy.clarity == 47, "Рикошет: 50%% of the absorbed 6 = 3 (%d)" % d.enemy.clarity)
	d = duel([["great_index", 3]], enemy_with([["a", 6]]), "", [10])
	d.act("alibi")
	ok(d.enemy.clarity == 41, "Рикошет x1.5 book: 9 back (%d)" % d.enemy.clarity)
	d = duel([], enemy_with([["a", 12]]), "", [10])
	d.act("alibi")
	ok(d.hero.clarity == 28 and d.enemy.clarity == 50, "partial absorption: 2 pass, no Рикошет")
	d = duel([], enemy_with([["a", 12]]), "skepticism", [10])
	d.act("alibi")
	ok(d.hero.clarity == 28 and d.enemy.clarity == 45, "Скептицизм: absorbed 10 ricochets as 5 (%d)" % d.enemy.clarity)
	d = duel([], enemy_with([["a", 6]]), "", [20])
	d.act("alibi")
	ok(d.hero.shield == 0 and d.enemy.clarity == 50, "Откровение on Алиби: the enemy skips, the shield fades")
	var e := enemy_with([["a", 6]], 3)
	d = duel([], e, "", [10])
	d.act("alibi")
	ok(d.over and d.outcome == "won", "Рикошет can win the debate")
	d = duel([], enemy_with([["a", 4]]), "", [10])
	d.act("alibi")
	ok(d.enemy.clarity == 48, "excess shield does not boost Рикошет (4 -> 2)")


func test_sacrifice() -> void:
	var d := duel([["pocket_logic", 1]], enemy_with([["a", 1]], 60), "", [10, 10])
	ok(d.argument_base() == 8, "book +2 Довод: 8")
	ok(d.sacrifice(0), "Жертва: burn a book")
	ok(d.hero.books.is_empty() and d.double_next, "the book is gone, next action x2")
	ok(d.preview("argument") == Vector2i(6, 18), "buttons show the doubled range: %s" % str(d.preview("argument")))
	d.act("argument")
	ok(d.enemy.clarity == 48, "Довод 6 x2 = 12 (%d)" % d.enemy.clarity)
	ok(not d.double_next, "x2 is spent")
	d.hero.books.append(Books.make("pocket_logic", 0))
	ok(not d.sacrifice(0), "only one Жертва per debate")
	d = duel([["pocket_logic", 0]], enemy_with([["a", 7]], 60), "", [10])
	ok(d.sacrifice(0), "junk (Шум) burns as fuel")
	d.act("alibi")
	ok(d.hero.clarity == 30 and d.enemy.clarity == 57, "Жертва into Алиби: shield 16, Рикошет 3")
	d = duel([["pocket_logic", 1]], enemy_with([["a", 1]], 60), "absurdism", [10])
	d.sacrifice(0)
	ok(d.hero.books.size() == 1 and d.double_next, "Абсурдизм: the first Жертва keeps the book")
	d = duel([["ash_pamphlet", 1]], enemy_with([["a", 1]], 60))
	d.hero.clarity = 20
	d.sacrifice(0)
	ok(d.hero.clarity == 23, "Пепел: burning heals 3")


func test_v5_moves() -> void:
	# Вопрос: 3 + half the Довод books, Stupor on 15+, Advantage for the next Довод.
	var d := duel([], enemy_with([["a", 6], ["s", 8]]), "", [10])
	ok(d.preview("question") == Vector2i(1, 4), "Вопрос range 1-4: %s" % str(d.preview("question")))
	d.act("question")
	ok(d.enemy.clarity == 47 and d.stun_turns == 0 and d.hero.clarity == 24, "Вопрос on 10: 3 damage, no Stupor")
	ok(d.advantage() and d.question_primed, "after a Вопрос the next Довод has Advantage")
	d.forced_rolls = [4, 12]
	d.act("argument")
	ok(int(d.last_roll["natural"]) == 12 and int(d.last_roll["other"]) == 4 and bool(d.last_roll["advantage"]), "Advantage: 2d20, the better die")
	ok(not d.advantage(), "Advantage is spent")
	ok(duel([["pocket_logic", 1]], enemy_with([["a", 1]])).question_base() == 4, "Вопрос base: 3 + Довод books / 2")
	d = duel([], enemy_with([["a", 6], ["s", 8]]), "", [15])
	d.act("question")
	ok(d.enemy.clarity == 47 and d.hero.clarity == 30, "Вопрос on 15: Stupor, the enemy skips its hit")
	ok(String(d.next_intents()[0]["t"]) == "attack" and d.enemy_turns == 0, "Stupor does not move the cycle")
	ok(d.stun_turns == 0 and d.stuns == 1, "1 turn of Stupor is spent")
	d = duel([], enemy_with([["a", 6]]), "", [20, 5, 12, 10])
	d.act("question")
	ok(d.stun_turns == 1 and not d.skip_next and d.enemy.clarity == 46, "Вопрос on 20: 2 turns of Stupor (1 left), 4 damage, no extra skip")
	ok(d.advantage(), "Stupor gives Advantage")
	d.act("argument")
	ok(int(d.last_roll["natural"]) == 12 and d.hero.clarity == 30 and d.stun_turns == 0, "second Stupor turn skipped, Довод on 2d20")
	d.act("argument")
	ok(d.hero.clarity == 24, "after Stupor the enemy hits again")
	# Bosses: Stupor 1 turn, once per phase.
	var be := enemy_with([["a", 6]], 80)
	be.boss = true
	d = duel([], be, "", [20, 20])
	d.act("question")
	ok(d.stun_turns == 0 and d.stuns == 1 and d.hero.clarity == 30, "boss: Stupor at most 1 turn")
	ok(not d.can_stun(), "boss: Stupor once per phase")
	d.act("question")
	ok(d.stuns == 1 and d.hero.clarity == 30, "boss: second Вопрос on 20 gives no Stupor, the Revelation skip still works")
	# Sacrifice on Вопрос: tier +1 instead of x2.
	d = duel([["pocket_logic", 0]], enemy_with([["a", 6]], 60), "", [15])
	d.sacrifice(0)
	ok(d.preview("question") == Vector2i(3, 4), "Жертва lifts the Вопрос range a tier: %s" % str(d.preview("question")))
	d.act("question")
	ok(d.stun_turns == 1 and d.enemy.clarity == 56, "Жертва + Вопрос on 15 = Revelation: 2 turns of Stupor, 4 damage (%d)" % d.enemy.clarity)
	# Провокация: Irritation 3 damage at the start of each enemy turn, duration by tier.
	d = duel([], enemy_with([["a", 6]]), "", [10, 10, 10, 10])
	ok(d.preview("provoke") == Vector2i(2, 5), "Провокация range 2-5 turns")
	var tk := d.irritate_tick()
	d.act("provoke")
	ok(d.enemy.clarity == 50 - tk and d.irritate_turns == 2 and d.hero.clarity == 24, "Провокация on 10: 3 turns, first tick")
	d.act("argument")
	ok(d.enemy.clarity == 44 - 2 * tk and d.irritate_turns == 1, "Довод 6 + tick (%d)" % d.enemy.clarity)
	d.act("argument")
	ok(d.enemy.clarity == 38 - 3 * tk and d.irritate_turns == 0, "last tick")
	d.act("argument")
	ok(d.enemy.clarity == 32 - 3 * tk, "Irritation is over")
	d = duel([["pocket_logic", 0]], enemy_with([["a", 6]]), "", [10])
	d.sacrifice(0)
	d.act("provoke")
	ok(d.irritate_turns == 3, "Жертва + Провокация on 10 = Strong: 4 turns (3 left)")
	d = duel([], enemy_with([["a", 6]]), "", [10, 20])
	d.act("provoke")
	d.act("provoke")
	ok(d.irritate_turns == 4, "a new Провокация refreshes, does not stack (%d)" % d.irritate_turns)
	# Алиби against an Irritated enemy: Ricochet x2.
	d = duel([], enemy_with([["a", 6]]), "", [10, 10])
	d.act("provoke")
	d.act("alibi")
	ok(d.hero.clarity == 24 and d.enemy.clarity == 44 - 2 * d.irritate_tick(), "Irritated enemy, full block: ticks + Ricochet 6 (%d)" % d.enemy.clarity)
	# Переосмысление: heal 7 + Алиби books x tier, 2 per debate.
	d = duel([], enemy_with([["s", 5]]), "", [10, 15, 10])
	d.hero.clarity = 10
	ok(d.preview("rethink") == Vector2i(3, 10), "Переосмысление range 3-10")
	d.act("rethink")
	ok(d.hero.clarity == 17 and d.rethink_left == 1, "Переосмысление on 10: +7")
	d.act("rethink")
	ok(d.hero.clarity == 25 and d.rethink_left == 0, "Переосмысление on 15: +8")
	ok(not d.can_rethink() and not d.act("rethink"), "only 2 Переосмысления per debate")
	# The copying enemies.
	var ed := duel([], Combatant.from_enemy("librarian"), "", [10])
	ed.act("provoke")
	var nx: Dictionary = ed.next_intents()[0]
	ok(String(nx["t"]) == "attack" and int(nx["n"]) >= 3 * ed.irritate_tick(), "Библиотекарь answers a Провокация with a hit of its Irritation (%s)" % str(nx))
	var hd := duel([], Combatant.from_enemy("librarian"), "", [10, 10])
	hd.hero.clarity = 10
	hd.act("rethink")
	ok(String(hd.next_intents()[0]["t"]) == "heal", "Библиотекарь copies Переосмысление as its own heal")
	hd.enemy.clarity -= 10
	var before := hd.enemy.clarity
	hd.act("argument")
	ok(hd.enemy.clarity > before - 6, "the copied heal restores the copier's Clarity (%d -> %d)" % [before, hd.enemy.clarity])


func test_buffs_and_hero_statuses() -> void:
	# Алгоритм мыслей: no roll, the next 2 Доводы x1.5, Жертва stays armed.
	var d := duel([], enemy_with([["a", 1]], 80), "", [10, 10, 10])
	ok(d.act("algorithm"), "Алгоритм мыслей is an action")
	ok(d.rolls == 0 and d.algo_charges == int(GameData.balance("algo_charges")), "Алгоритм: no roll, full charges")
	ok(not d.can_algorithm(), "no second Алгоритм while charges remain")
	ok(d.preview("argument") == Vector2i(4, 13), "Довод range x1.5: %s" % str(d.preview("argument")))
	d.act("argument")
	ok(d.enemy.clarity == 71, "Довод 6 x1.5 = 9 (%d)" % d.enemy.clarity)
	ok(d.algo_charges == int(GameData.balance("algo_charges")) - 1, "one charge spent")
	d.act("argument")
	d.act("argument")
	ok(d.algo_charges == 0 and d.can_algorithm(), "charges run out, Алгоритм is available again")
	# Смятение from a hit that passes Алиби: -3 to the next rolls, 2 hero turns.
	d = duel([], enemy_with([["m", 6], ["s", 5], ["s", 5]], 60), "", [10, 10, 10, 10])
	d.act("argument")
	ok(d.muddle_turns == 2 and d.hero_statuses().has("muddle"), "Сбивка: Смятение 2 turns")
	ok(d.first_status_turn == d.turn, "first status remembered for the Flyuger line")
	d.act("argument")
	ok(int(d.last_roll["total"]) == 7, "Смятение: 10 - 3 = 7 (%d)" % int(d.last_roll["total"]))
	ok(d.muddle_turns == 1, "Смятение ticks per hero turn")
	ok(d.can_decrypt(), "Дешифровка is available with a status")
	var hp := d.hero.clarity
	ok(d.act("decrypt"), "Дешифровка is an action")
	ok(d.hero_statuses().is_empty() and d.cleanses == 1, "Дешифровка clears every hero status")
	ok(not d.can_decrypt() and not d.act("decrypt"), "nothing to clear: Дешифровка is off")
	d = duel([], enemy_with([["m", 4]], 60), "", [10])
	d.act("alibi")
	ok(d.muddle_turns == 0, "fully blocked Сбивка gives no Смятение")
	d = duel([], enemy_with([["m", 6]], 60), "", [5])
	d.muddle_turns = 1
	d.act("argument")
	ok(int(d.last_roll["total"]) == 2, "Смятение never turns a roll into Бессмыслица (natural 5 -> 2)")
	# Немота (Цензура): the strongest Довод/Алиби book is silent 2 turns.
	d = duel([["pocket_logic", 1]], enemy_with([["c", 9], ["s", 5]], 60), "", [10])
	ok(d.argument_base() == 8, "book +2 before Немота")
	d.act("argument")
	ok(d.mute_turns == 2 and d.argument_base() == 6, "Цензура: Немота 2 turns, the book is silent")
	d.act("decrypt")
	ok(d.argument_base() == 8 and d.hero.shield == 0 and d.decrypt_shield() == 5, "Дешифровка gives the book back; shield 5 = half Alibi (spent by now)")


func test_algorithm() -> void:
	var prog := Combatant.normalize_program(intents([["a", 5], ["s", 8], ["h", 12]]))
	ok(prog.size() == 4 and String(prog[2]["t"]) == "windup" and String(prog[3]["t"]) == "heavy", "a windup always comes before a heavy hit")
	var e := enemy_with([["a", 5], ["s", 8], ["h", 12]])
	e.program = prog
	var d := duel([], e, "", [10, 10, 10, 10, 10])
	var q := d.intent_queue(1)
	ok(q.size() == 1 and String(q[0][0]["t"]) == "attack", "this turn's action is visible")
	d.act("argument")
	ok(String(d.next_intents()[0]["t"]) == "shield", "the cycle advances")
	d.act("argument")
	ok(String(d.next_intents()[0]["t"]) == "windup", "windup next")
	var hp := d.hero.clarity
	d.act("argument")
	ok(d.hero.clarity == hp, "Замах: the enemy does nothing")
	ok(String(d.next_intents()[0]["t"]) == "heavy", "heavy right after the windup")
	var big := enemy_with([["h", 20]])
	big.program = Combatant.normalize_program(big.program)
	var b := duel([], big)
	ok(b.heavy_cap() == 12 and b.intent_value(big.program[1]) == 12, "heavy hit capped at 40%% of max Clarity")
	# Rook "Straight line": Доводы in a row x1 / x1.25 / x1.5 / x1.75 (cap), anything else breaks it.
	var rd := duel([], enemy_with([["a", 1]], 200), "rationalism", [10, 10, 10, 10, 10, 10, 10])
	var dealt: Array[int] = []
	for k in 5:
		var before := rd.enemy.clarity
		rd.act("argument")
		dealt.append(before - rd.enemy.clarity)
	ok(dealt == [6, 7, 9, 10, 10], "Прямая линия: 6, 7, 9, 10, 10 (cap 3 steps): %s" % str(dealt))
	rd.act("alibi")
	ok(rd.line_streak == 0 and is_equal_approx(rd.line_mult(), 1.0), "Алиби breaks the line")
	var kd := duel([], enemy_with([["a", 1]], 200), "rationalism", [10, 10, 10, 10])
	kd.line_keep_self = true
	kd.act("argument")
	kd.act("alibi")
	kd.act("algorithm")
	ok(kd.line_streak == 1, "path perk: actions on oneself keep the line")
	kd.act("question")
	ok(kd.line_streak == 0, "Вопрос breaks the line even with the perk")
	# Paths: bars, points, the tree, one evolution, node effects.
	var ph := Hero.create([])
	var c0 := ph.xp_cost()
	ok(ph.add_xp(c0 + 5) == 1 and ph.xp == 5 and ph.points == 1, "a full portion is a point, the rest stays")
	ok(ph.xp_cost() == c0 + 5, "the next point costs 5 more")
	ok(ph.node_state("rationalism", "top") == "open" and ph.node_state("rationalism", "a1") == "locked", "the tree opens from the top")
	ok(ph.take("rationalism", "top") and not ph.take("rationalism", "a1"), "no point, no node")
	ph.points = 6
	ok(ph.take("rationalism", "b1") and ph.node_state("rationalism", "evo") == "open", "one side of the fork opens the evolution")
	ok(ph.take("rationalism", "evo") and ph.branch == "rationalism" and ph.piece == "rook", "evolution: Rationalism makes a rook")
	ok(ph.take("skepticism", "top") and ph.take("skepticism", "a1") and not ph.take("skepticism", "evo"), "one evolution per run")
	ok(ph.node_state("skepticism", "evo") == "closed" and ph.node_state("skepticism", "b2") == "closed", "the other lower trees close")
	ok(ph.take("rationalism", "b2") and ph.take("rationalism", "queen") and ph.piece == "queen", "the queen below the evolution")
	ok(int(ph.fx().get("arg_flat", 0)) == 2 and int(ph.fx().get("first_adv", 0)) == 1 and int(ph.fx().get("alibi_flat", 0)) == 1, "node effects add up")
	var saved := Hero.from_dict(JSON.parse_string(JSON.stringify(ph.to_dict())))
	ok(saved.perks.size() == ph.perks.size() and saved.has_perk("rationalism", "queen") and saved.points == 0 and saved.earned == 1, "paths survive the save")
	ok(Hero.from_dict({"xp": {"rationalism": 7, "absurdism": 3}, "points": {"skepticism": 2}}).xp == 10, "old per-branch saves sum into the pool")
	var fd := duel([], enemy_with([["a", 5]], 200), "", [10, 10, 10])
	fd.apply_paths({"arg_flat": 2.0, "queen": 1.0, "sacrifice_extra": 1.0})
	ok(fd.argument_base() == 8, "Конспект: Довод +2")
	var hp0 := fd.hero.clarity
	ok(fd.queen() and fd.act("argument") and fd.hero.clarity == hp0, "Ферзь: no enemy answer after the action")
	ok(not fd.can_queen(), "Ферзь once per debate")
	fd.act("argument")
	ok(fd.hero.clarity < hp0, "the enemy answers again after the Queen's action")
	ok(int(fd.xp_gain.get("rationalism", 0)) == 6, "two normal Доводы: 3 + 3 Rationalism experience")
	ok(fd.xp_total() == 6, "the debate's experience is one total for the pool")
	var sd := duel([["pocket_logic", 1], ["pocket_logic", 1], ["pocket_logic", 1]], enemy_with([["a", 1]], 200), "", [10, 10, 10])
	sd.apply_paths({"sacrifice_extra": 1.0, "sacrifice_heal": 3.0})
	ok(sd.sacrifice(0), "first Жертва")
	sd.act("argument")
	ok(sd.can_sacrifice() and sd.sacrifice(0), "Второй костёр: a second Жертва")
	ok(int(sd.xp_gain.get("absurdism", 0)) == 8, "Жертвы feed Absurdism")
	var nd := duel([], enemy_with([["a", 1]], 200), "", [10, 10])
	nd.act("argument")
	ok(nd.line_streak == 0 and is_equal_approx(nd.line_mult(), 1.0), "no line without Rationalism")
	var echo := Combatant.from_enemy("echo")
	var ed := duel([], echo, "", [10, 10])
	ok(int(ed.next_intents()[0]["n"]) == 7, "Эхо starts with Удар 7")
	ed.act("alibi")
	ok(String(ed.next_intents()[0]["t"]) == "shield", "Эхо copies Алиби as a shield")


func test_boss_phase() -> void:
	var e := Combatant.from_enemy("rook_archivist")
	var d := duel([["pocket_logic", 0]], e, "", [10, 10])
	ok(d.boss and e.program.size() >= 5, "Архивариус has a long cycle")
	d.sacrifice(0)
	e.clarity = 25
	d.act("argument")
	ok(e.phase == 2 and not d.sacrifice_used, "phase II at half Clarity, Жертва available again")
	ok(JSON.stringify(e.program) == JSON.stringify(e.program_b), "second program")
	var w2 := Combatant.from_enemy("bully", 2)
	var w1 := Combatant.from_enemy("bully", 1)
	var m2 := Combatant.wing_mult(2)
	ok(w2.max_clarity == ceili(20 * m2 - 0.001) and w1.max_clarity == 20, "wing II x%.2f HP (%d)" % [m2, w2.max_clarity])
	ok(int(w2.program[2]["n"]) == ceili(int(w1.program[2]["n"]) * m2 - 0.001), "wing II x%.2f damage" % m2)


## Guardian pre-fight argument: Вопрос = Stupor turn 1, Провокация = Irritation + harder first hit.
func test_openings() -> void:
	var e := Combatant.from_enemy("rook_archivist")
	var d := Debate.new(Hero.create([]).to_combatant(), e, Dice.new(7))
	d.apply_opening("question")
	d.forced_rolls = [10]
	d.start()
	ok(d.stun_turns == 1 and not d.can_stun(), "opening Вопрос: Stupor 1, the phase's Stupor is spent")
	d.act("argument")
	ok(d.enemy_turns == 0 and d.damage_taken == 0, "opening Вопрос: the Guardian skips its first turn")
	var e2 := Combatant.from_enemy("rook_archivist")
	var d2 := Debate.new(Hero.create([]).to_combatant(), e2, Dice.new(7))
	d2.apply_opening("provoke")
	d2.forced_rolls = [10]
	d2.start()
	var first: Dictionary = d2.next_intents()[0]
	ok(d2.intent_value(first) == ceili(int(first["n"]) * 1.25), "opening Провокация: first hit +25%% (%d)" % d2.intent_value(first))
	d2.act("argument")
	ok(d2.irritate_damage == 3 and d2.opening_rage == 1.0, "opening Провокация: Irritation ticks, the rage ends after turn 1")


func test_boss_games() -> void:
	var e := enemy_with([["a", 5]], 60)
	e.boss = true
	e.game_id = "rook_lanes"
	e.program = [{"t": "game", "n": 0, "game": "rook_lanes"}, {"t": "attack", "n": 5}]
	var d := duel([], e, "", [10, 10])
	d.interactive_games = true
	var asked := []
	d.game_requested.connect(func(g: String) -> void: asked.append(g))
	d.act("argument")
	ok(asked == ["rook_lanes"] and d.awaiting_game == "rook_lanes" and not d.can_act(), "the game intent pauses the debate")
	d.resolve_minigame("success")
	ok(d.can_act() and d.arg_next_mult == 1.5, "Архивариус game won: next Довод x1.5")
	d.act("argument")
	ok(d.enemy.clarity == 60 - 6 - 9, "x1.5 applied once (%d)" % d.enemy.clarity)
	var f := enemy_with([["a", 5]], 60)
	f.boss = true
	f.program = [{"t": "game", "n": 0, "game": "rook_lanes"}, {"t": "attack", "n": 5}]
	var fd := duel([], f, "", [10])
	fd.act("argument")
	ok(fd.hero.clarity == 28 and fd.games_played == 1, "fallback: the game resolves at half (-2)")
	for gid: String in ["bishop_fire", "knight_pedestals", "queen_cipher", "librarian_echo"]:
		var g := enemy_with([["a", 5]], 60)
		g.boss = true
		g.program = [{"t": "game", "n": 0, "game": gid}, {"t": "attack", "n": 5}]
		var gd := duel([["pocket_logic", 1]], g, "", [10])
		gd.act("argument")
		ok(gd.games_played == 1 and not gd.over, "game %s has a fallback" % gid)
	for id: String in ["rook_archivist", "bishop_commentator", "knight_heretic", "queen_censor"]:
		var be := GameData.enemy(id)
		var has_game := false
		for it: Dictionary in be.get("program", []):
			if String(it.get("t", "")) == "game":
				has_game = true
		ok(has_game and String(be.get("game", "")) != "", "boss %s has the Игра intent" % id)


func test_book_properties() -> void:
	var d := duel([["geometry_halls", 1]], enemy_with([["a", 1]], 60), "", [10, 10])
	ok(d.argument_base() == 10, "Открывашка: +4 to the first Довод")
	d.act("argument")
	ok(d.argument_base() == 6, "only the first")
	d = duel([["travellers_notes", 1]], enemy_with([["a", 1]]))
	ok(d.hero.max_clarity == 33, "book +3 max Clarity")
	d = duel([["empty_shelves", 2]], enemy_with([["a", 1]]))
	ok(d.alibi_base() == 14, "Алиби+ book: 10 + 4")
	d = duel([["suspended_judgment", 3]], enemy_with([["a", 1]], 60), "", [10])
	d.hero.clarity = 5
	d.act("argument")
	ok(int(d.last_roll["total"]) == 13, "Нужда: +3 to d20 below 10 Clarity")


func test_meta_heir() -> void:
	var m: Node = load("res://src/autoload/meta.gd").new()
	m.persist = false
	ok(not m.has_heir(), "no heir at first")
	var shelf := [Books.make("pocket_logic", 2), Books.make("great_index", 0), Books.make("happy_stone", 3)]
	m.record_run("skepticism", false, shelf)
	ok(m.has_heir() and m.heir_pool.size() == 3, "a defeat leaves the Shelf to the Heir")
	var got: Dictionary = m.take_heir(2)
	ok(got["id"] == "happy_stone" and int(got["q"]) == 3, "the Heir takes one chosen book")
	ok(not m.has_heir(), "the pool is spent")
	var hero := Hero.create(GameData.balance("start_books"), got)
	ok(hero.shelf.size() == 2 and hero.shelf[1]["id"] == "happy_stone" and int(hero.shelf[1]["q"]) == 3, "the new pawn starts with the inherited book")
	m.record_run("absurdism", false, shelf)
	ok(m.take_heir(-1).is_empty() and not m.has_heir(), "declining the inheritance clears the pool")
	m.record_run("rationalism", false, shelf)
	m.record_run("rationalism", true, shelf)
	ok(not m.has_heir() and "rationalism" in m.endings and m.wins == 1 and m.runs == 4, "a victory records the ending and no heir")
	m.free()


func test_random_debates() -> void:
	var outcomes := {}
	for i in 300:
		var dice := Dice.new(i)
		var h := Hero.create(GameData.balance("start_books"))
		var branch: String = ["", "rationalism", "skepticism", "absurdism"][i % 4]
		var ids: Array = ["bully", "shieldbearer", "arsonist", "babbler", "heavyweight", "echo", "rook_archivist", "bishop_commentator", "knight_heretic", "queen_censor", "librarian"]
		var d := Debate.new(h.to_combatant(), Combatant.from_enemy(String(ids[i % ids.size()])), dice, branch)
		d.start()
		var g := 0
		while not d.over and g < 300:
			g += 1
			if dice.chance(0.1) and not d.hero.books.is_empty():
				d.sacrifice(0)
			d.act(["argument", "argument", "argument", "alibi", "alibi", "question", "provoke", "rethink", "algorithm", "decrypt"][dice.range_i(0, 9)])
		ok(d.over, "random debate %d terminates" % i)
		outcomes[d.outcome] = int(outcomes.get(d.outcome, 0)) + 1
	ok(outcomes.has("won") and outcomes.has("lost"), "both outcomes occur: %s" % str(outcomes))


func test_data_integrity() -> void:
	var books := GameData.dict("books")
	ok(books.size() >= 20, "enough books")
	var kinds := ["arg", "alibi", "ricochet", "desperate", "opener", "maxhp", "ash"]
	var used := {}
	for id: String in books:
		var b: Dictionary = books[id]
		ok((b.get("lines", []) as Array).size() == 5, "book %s has 5 lines" % id)
		var prop: Dictionary = b.get("prop", {})
		ok(prop.get("kind", "") in kinds, "book %s has exactly one known property" % id)
		ok((prop.get("v", []) as Array).size() == 3, "book %s has 3 quality values" % id)
		used[prop.get("kind", "")] = true
	ok(used.size() == kinds.size(), "every property kind is on some book")
	var intent_kinds := ["attack", "heavy", "shield", "purge", "reshuffle", "windup", "game", "muddle", "mute"]
	for id: String in GameData.dict("enemies"):
		var e := GameData.enemy(id)
		for bid: Variant in e.get("books", []):
			ok(books.has(String(bid)), "enemy %s book %s exists" % [id, bid])
		for bid: Variant in e.get("loot", []):
			ok(books.has(String(bid)), "enemy %s loot %s exists" % [id, bid])
		ok(e.has("name") and e.has("glyph") and e.has("color") and int(e.get("clarity", 0)) > 0, "enemy %s basics" % id)
		for key in ["program", "program2"]:
			for it: Dictionary in e.get(key, []):
				var tt := String(it.get("t", ""))
				ok(tt in intent_kinds and (int(it.get("n", 0)) > 0 or tt in ["windup", "game"]), "enemy %s intent shape" % id)
		var boss := bool(e.get("boss", false))
		if not boss:
			var n := (e["program"] as Array).size()
			ok((n >= 3 and n <= 4) or e.has("mirror"), "normal enemy %s has a 3-4 intent cycle" % id)
			ok(not e.has("program2"), "normal enemy %s has one program" % id)
		elif id != "librarian":
			ok(not (e["program2"] as Array).is_empty(), "boss %s has a second program" % id)
	for w in [1, 2, 3, 4]:
		var wd := GameData.wing(w)
		ok(GameData.dict("enemies").has(String(wd["boss"])), "wing boss exists")
		for eid: String in (wd["enemies"] as Dictionary):
			ok(GameData.dict("enemies").has(eid), "wing %d enemy %s" % [w, eid])
		ok(not wd.has("ambush") and not wd.has("weights"), "wing %d: no ambushes, fixed layout" % w)
	ok(GameData.branch_ids().size() == 3, "three branches")
	for b: String in GameData.branch_ids():
		var br := GameData.branch(b)
		ok(Hero.BRANCH_PIECES[b] == br["piece"] and GameData.piece(String(br["piece"])).has("move"), "branch %s piece" % b)
		var ed: Dictionary = GameData.dict("endings").get(b, {})
		ok(not (ed.get("win", []) as Array).is_empty() and not (ed.get("lose", []) as Array).is_empty(), "ending for %s" % b)
	ok(GameData.dict("endings").size() == 3, "exactly three endings")
	for id: String in GameData.dict("events"):
		ok(GameData.event(id).has("text"), "event %s text" % id)
	ok(not FileAccess.file_exists("res://data/statuses.json"), "statuses are gone")


## Roman d20 face table: 20 faces, opposite faces sum to 21, and the landing basis puts
## the asked number on top with its numeral reading away from the camera (-Z).
## Artist sprites: missing file -> fallback; a dropped PNG -> 9-slice skin and button states.
func test_ui_skin() -> void:
	UISkin.reload()
	var fb := StyleBoxFlat.new()
	ok(UISkin.box("__nope__", fb) == fb, "missing sprite keeps the procedural style")
	ok(UISkin.icon("__nope__", 20) == null, "missing icon gives null")
	var b := Button.new()
	ok(not UISkin.button(b, "__nope__"), "missing button sprite leaves the button as is")
	var total := 0
	for g: String in UISkin.SPRITES:
		total += (UISkin.SPRITES[g] as Array).size()
	var r := UISkin.report()
	ok((r["present"] as Array).size() + (r["missing"] as Array).size() == total, "sprite report covers the list")
	var path := ProjectSettings.globalize_path(UISkin.path_of("__test_btn"))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create(40, 30, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.3, 0.2, 1))
	img.save_png(path)
	UISkin.reload()
	ok(UISkin.has("__test_btn"), "dropped PNG is found without import")
	var s := UISkin.box("__test_btn", fb)
	ok(s is StyleBoxTexture and (s as StyleBoxTexture).texture_margin_left == UISkin.DEFAULT_MARGIN, "dropped PNG becomes a 9-slice box")
	ok(UISkin.button(b, "__test_btn") and b.get_theme_stylebox("hover") is StyleBoxTexture, "button states fall back to the normal sprite")
	DirAccess.remove_absolute(path)
	UISkin.reload()
	b.free()


func test_die_faces() -> void:
	var f := Die3D.faces()
	ok(f.size() == 20, "d20 face table has 20 faces")
	for n in range(1, 21):
		var a: Vector3 = f[n][0]
		var o: Vector3 = f[21 - n][0]
		ok(a.dot(o) < -0.99, "d20 face %d is opposite %d" % [n, 21 - n])
		var b := Die3D.face_up_basis(n, 0.3)
		ok((b * a).dot(Vector3.UP) > 0.999, "d20 lands %d on top" % n)
		var up: Vector3 = b * (f[n][1] as Vector3)
		ok(up.dot(Basis(Vector3.UP, 0.3) * Vector3.FORWARD) > 0.95, "d20 numeral %d reads upright" % n)


func test_audio_settings() -> void:
	var st: Node = load("res://src/autoload/settings.gd").new()
	st.persist = false
	st.ensure_buses()
	for b: String in ["Music", "SFX"]:
		ok(AudioServer.get_bus_index(b) > 0, "audio bus %s exists" % b)
	st.set_volume("Music", 0.5)
	var i := AudioServer.get_bus_index("Music")
	ok(absf(AudioServer.get_bus_volume_db(i) - linear_to_db(0.5)) < 0.01, "Music slider 50% -> -6 dB")
	st.set_volume("Music", 0.0)
	ok(AudioServer.is_bus_mute(i), "Music slider 0 mutes the bus")
	st.set_volume("Music", 2.0)
	ok(st.volume("Music") == 1.0 and not AudioServer.is_bus_mute(i), "volume clamps to 1 and unmutes")
	st.set_ink(false)
	ok(not st.ink, "ink toggle stored")
	var v := SubViewportContainer.new()
	FX.apply_ink(v)
	ok(v.material != null, "ink applies when Settings autoload is absent")
	v.free()
	st.set_text_speed(9)
	ok(st.text_speed == 3 and st.text_speed_mult() == 0.0, "text speed clamps to «Сразу» (instant)")
	st.set_text_speed(1)
	ok(st.text_speed_mult() == 1.0, "text speed «Обычно» = x1")
	st.free()
