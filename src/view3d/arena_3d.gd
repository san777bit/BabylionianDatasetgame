class_name Arena3D
extends SubViewportContainer
## Debate arena: an open book; each piece stands behind its lectern at the outer edge of its
## page, facing the other across the spine. Camera high, 3/4 from the front. Pieces never
## touch: arguments fly as ink drops from lectern to opponent. Plays Debate.events one by one.

var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var hero: PieceAnim
var enemy: PieceAnim
var key_light: OmniLight3D
var _queue: Array = []
var _wait := 0.0
var _t := 0.0
var _shake := 0.0
var _cam_base := Vector3.ZERO

const HERO_POS := Vector3(-1.5, 0, 0.2)
const ENEMY_POS := Vector3(1.5, 0, -0.2)
const CAM_POS := Vector3(0, 4.6, 4.3)
const CAM_TARGET := Vector3(0, 0.35, 0.15)
## Fallback (a closed map hall, no open front): camera stands inside the scaled-up hall.
const HALL_SCALE := 2.2
const HALL_CAM_POS := Vector3(0, 2.3, 4.4)
const HALL_CAM_TARGET := Vector3(0, 1.0, 0)
## Lectern stands between its piece and the spine, reading side towards the piece (the
## Blender model's slope faces -X, so the hero's is as is and the enemy's turned 180°).
## Pieces step back from the anchors so the lectern fits in front of them.
const LECTERN := "res://assets/models/arenas/arena_lectern.glb"
const LECTERN_GAP := 0.5
const PIECE_BACK := 0.25
const DIE_SPOT := Vector3(0, 0, 0.55)
var die: Die3D
var lecterns: Array[Node3D] = []
var floor_y := 0.0
var cam_pos := CAM_POS
var cam_target := CAM_TARGET
var cam_fov := 40.0
var hero_pos := HERO_POS
var enemy_pos := ENEMY_POS


func setup(hero_piece: String, hero_color: Color, enemy_id: String, wing: int, boss: bool, finale: bool) -> void:
	stretch = true
	FX.ink_post(self)
	viewport = SubViewport.new()
	FX.native_res(self, viewport)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.025, 0.02) if not finale else Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.33)
	env.ambient_light_energy = 0.45 if not finale else 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.2
	we.environment = env
	world.add_child(we)

	# A Blender arena (with Anchor_Hero / Anchor_Enemy empties) if exported, else a hall.
	var hall := Models.arena(wing, boss, finale)
	if hall != null:
		world.add_child(hall)
		var ah := _find_prefix(hall, "Anchor_Hero")
		var ae := _find_prefix(hall, "Anchor_Enemy")
		if ah != null and ae != null:
			# Blender books sit far from the origin and are big: fit the anchors to ±1.5 around the origin.
			var mid := (ah.global_position + ae.global_position) / 2.0
			var k := (HERO_POS.distance_to(ENEMY_POS)) / maxf(0.01, ah.global_position.distance_to(ae.global_position))
			hall.scale = Vector3.ONE * k
			hall.position = -mid * k
			floor_y = (ah.global_position.y + ae.global_position.y) / 2.0
			var axis := (ae.global_position - ah.global_position).normalized()
			hero_pos = ah.global_position - axis * PIECE_BACK
			enemy_pos = ae.global_position + axis * PIECE_BACK
			for side: float in [-1.0, 1.0]:
				var lectern := Models.instance(LECTERN)
				if lectern == null:
					break
				lectern.scale = Vector3.ONE * k
				var base := hero_pos if side < 0.0 else enemy_pos
				lectern.position = base - axis * side * LECTERN_GAP
				lectern.position.y = floor_y
				if side > 0.0:
					lectern.rotation.y = PI
				Models.set_shadows(lectern, true)
				world.add_child(lectern)
				lecterns.append(lectern)
			# The open book lies on the wing's scribe desk instead of floating in the dark.
			Desk.build(world, wing, _bounds(hall), finale)
	else:
		hall = Models.hall(wing, "encounter")  # the lair tile has a dais the pieces sink into
		if hall != null:
			hall.scale = Vector3.ONE * HALL_SCALE
			world.add_child(hall)
			cam_pos = HALL_CAM_POS
			cam_target = HALL_CAM_TARGET
			cam_fov = 45.0
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -150, 0)
	sun.light_energy = 0.6 if not finale else 0.15
	sun.shadow_enabled = true
	world.add_child(sun)
	key_light = FX.flicker_light(Color(1.0, 0.8, 0.55), 1.6, 6.0)
	key_light.position = Vector3(0, 2.6, 1.0)
	world.add_child(key_light)
	world.add_child(FX.dust(Vector3(3, 1.5, 2), 40))

	var hm := Models.piece(hero_piece)
	hero = PieceAnim.new().setup(hm if hm != null else Node3D.new(), hero_color, 1.0)
	world.add_child(hero)
	hero.position = hero_pos
	var em := Models.enemy(enemy_id)
	var enemy_glow := Color(1, 0.3, 0.25, 1) if boss else Color(0, 0, 0, 0)
	enemy = PieceAnim.new().setup(em if em != null else Node3D.new(), enemy_glow, 0.7)
	world.add_child(enemy)
	enemy.position = enemy_pos
	if boss:
		enemy.scale = Vector3.ONE * 1.15
	hero.face(enemy_pos)
	enemy.face(hero_pos)
	Models.set_shadows(hero, true)
	Models.set_shadows(enemy, true)
	hero.spawn_in(0.1)
	enemy.spawn_in(0.35)

	camera = Camera3D.new()
	camera.fov = cam_fov
	world.add_child(camera)
	_cam_base = cam_pos
	camera.position = _cam_base
	camera.look_at(cam_target)

	die = Die3D.new(1.0)
	world.add_child(die)


## Cutscenes: glides the camera to `pos` looking at `target` over `dur` seconds.
var _frame_tw: Tween


func frame(pos: Vector3, target: Vector3, dur: float = 1.6) -> void:
	if _frame_tw != null and _frame_tw.is_valid():
		_frame_tw.kill()
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "_cam_base", pos, dur)
	tw.tween_property(self, "cam_target", target, dur)
	_frame_tw = tw


## Cutscenes: key light to `energy` / `color` over `dur` seconds (the flicker goes on around it).
func set_light(energy: float, color: Color, dur: float = 1.5) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(key_light, "base_energy", energy, dur)
	tw.tween_property(key_light, "light_color", color, dur)


## Bounding box of `node`'s meshes in `world` space (works before the arena enters the tree).
func _bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in Models.meshes(node):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != world:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box := xf * mi.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## Drops the Roman d20 from above onto the middle of the spread, between the lecterns and in
## front of the spine; it lands with `n` on top, facing the camera. Arena events wait for it.
func roll_die(n: int) -> void:
	if die == null:
		return
	var to := Vector3(DIE_SPOT.x + randf_range(-0.12, 0.12), floor_y, DIE_SPOT.z + randf_range(-0.05, 0.08))
	var from := to + Vector3(randf_range(-0.9, -0.5), 2.2, randf_range(-0.6, -0.3))
	die.roll(n, from, to)
	_wait = maxf(_wait, Die3D.DURATION)


func _process(delta: float) -> void:
	_t += delta
	if camera != null:
		var sway := Vector3(sin(_t * 0.25) * 0.12, sin(_t * 0.4) * 0.04, 0)
		var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.12
		camera.position = _cam_base + sway + shake
		camera.look_at(cam_target + shake * 0.3)
		_shake = maxf(0.0, _shake - delta * 2.5)
	_wait -= delta
	while _wait <= 0.0 and not _queue.is_empty():
		_wait = _play(_queue.pop_front())
	if _wait <= 0.0 and _queue.is_empty():
		_sync_marks()
	_spin_marks(delta)


func push(events: Array) -> void:
	_queue.append_array(events)


## Screen position (in this container) of a point above the piece's head, for UI billboards.
func head_screen(side: String, lift: float = 0.35) -> Vector2:
	var p := _actor(side)
	if camera == null or p == null:
		return Vector2.ZERO
	var v := camera.unproject_position(_head(p) + Vector3(0, lift, 0))
	var vs := Vector2(viewport.size)
	return v * (size / vs) if vs.x > 0 else v


## Screen position (in this container) of a world point.
func screen_of(p: Vector3) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	var v := camera.unproject_position(p)
	var vs := Vector2(viewport.size)
	return v * (size / vs) if vs.x > 0 else v


func busy() -> bool:
	return not _queue.is_empty() or _wait > 0.0


func _actor(side: String) -> PieceAnim:
	return hero if side == "hero" else enemy


func _other(side: String) -> PieceAnim:
	return enemy if side == "hero" else hero


func _head(p: PieceAnim) -> Vector3:
	return p.global_position + Vector3(0, 1.6 * p.scale.y, 0)


## Plays one event; returns how long to wait before the next.
## Style (user's call): no pop-up words, no confetti. Pieces stay at their lecterns and only lean;
## attacks are ink strokes, defence is a paper sheet, statuses are rings of dots over the piece
## (one dot per turn left). The only text in a debate is the d20 result in the UI.
func _play(e: Dictionary) -> float:
	var side := String(e.get("side", "hero"))
	var a := _actor(side)
	match String(e.get("type", "")):
		"attack":
			var tier := int(e.get("tier", -1))
			if tier < 0:
				return 0.2
			var kind := String(e.get("kind", ""))
			if tier == Rules.Tier.NONSENSE:
				# The thought falls apart: the speaker slumps, a blot drips onto its own page.
				a.lean(-0.1, 0.15, 0.2, 0.4)
				_ink(side, _ink_color(side), 1, 0.03, true)
				return 0.7
			match kind:
				"alibi":
					a.nod(0.06)
					return 0.25
				"rethink":
					a.flash(Color(0.55, 0.85, 0.5), 0.8)
					a.lean(-0.06, 0.3, 0.3, 0.4)
					return 0.6
				"provoke":
					a.nod()
					return _ink(side, Color(0.5, 0.12, 0.04), 1, 0.035)
				"question":
					a.nod()
					return _ink(side, _ink_color(side), 1, 0.035, tier == Rules.Tier.CONFUSION)
			a.nod(0.14 if tier >= Rules.Tier.STRONG else 0.1)
			match tier:
				Rules.Tier.REVELATION:
					_light_flash(Color(1.0, 0.85, 0.4), 4.0)
					var t := _ink(side, GOLD_INK, 3, 0.055, false, true)
					get_tree().create_timer(t).timeout.connect(func() -> void: _shake = 0.6)
					return t
				Rules.Tier.STRONG:
					return _ink(side, _ink_color(side), 2, 0.05, false, true)
				Rules.Tier.CONFUSION:
					return _ink(side, _ink_color(side), 1, 0.04, true)
			return _ink(side, _ink_color(side), 1, 0.05)
		"damage":
			var amount := int(e.get("amount", 0))
			if int(e.get("absorbed", 0)) > 0:
				_sheet_hit(side)
			if amount > 0:
				a.recoil(clampf(amount / 6.0, 0.6, 1.6))
				if amount >= 10:
					_shake = maxf(_shake, 0.35)
			return 0.3
		"shield":
			_sfx("shield")
			_show_sheet(side, true)
			return 0.3
		"heal":
			_sfx("heal")
			a.flash(Color(0.55, 0.85, 0.5), 0.8)
			return 0.3
		"windup":
			a.lean(-0.14, 0.35, 0.25, 0.2)
			return 0.5
		"stunned":
			a.daze()
			return 0.6
		"irritate":
			a.flash(Color(1.0, 0.45, 0.15), 1.2)
			return 0.25
		"ricochet":
			# The ink bounces off the hero's sheet back at the enemy.
			_sheet_hit("hero")
			if bool(e.get("irritate", false)):
				return 0.2
			return _ink("hero", Color(0.12, 0.2, 0.42), 1, 0.04) * 0.6
		"status":
			_set_mark(side, String(e.get("status", "")), int(e.get("turns", 0)), true)
			return 0.35
		"cleanse":
			for id: String in ["muddle", "mute", "blind"]:
				_set_mark("hero", id, 0)
			a.flash(Color(0.95, 0.9, 0.75), 1.0)
			return 0.35
		"buff":
			_set_mark(side, String(e.get("kind", "")), int(e.get("charges", 0)), true)
			a.flash(Color(1.0, 0.8, 0.35), 0.8)
			return 0.35
		"phase":
			a.flash(Color(0.25, 0.05, 0.05), 1.5)
			_light_flash(Color(0.9, 0.25, 0.2), 3.0)
			a.lean(-0.12, 0.3, 0.3, 0.4)
			return 0.8
		"burn":
			_light_flash(Color(1.0, 0.5, 0.2), 2.5)
			a.flash(Color(1.0, 0.45, 0.15), 0.8)
			return 0.4
		"over":
			_clear_marks()
			match String(e.get("outcome", "")):
				"won":
					enemy.topple(hero.global_position)
					hero.nod(0.16)
				"lost":
					hero.topple(enemy.global_position)
					enemy.nod(0.16)
			return 0.8
	return 0.0


# --- persistent marks: statuses, buffs and shield sheets -------------------------

const MARK_COLORS := {
	"stun": Color(0.55, 0.3, 1.0), "irritate": Color(1.0, 0.45, 0.12),
	"muddle": Color(0.55, 0.7, 0.85), "mute": Color(0.7, 0.12, 0.12), "blind": Color(0.15, 0.12, 0.2),
	"algorithm": Color(1.0, 0.8, 0.3), "double": Color(1.0, 0.55, 0.2), "line": Color(0.45, 0.62, 1.0),
}
## Order of the rings from the head up.
const MARK_ORDER := ["stun", "irritate", "muddle", "mute", "blind", "algorithm", "line", "double"]
var _marks := {"hero": {}, "enemy": {}}  # side -> {id: Node3D ring}
var _wanted: Dictionary = {}
var _sheets := {}  # side -> MeshInstance3D


## The screen's view of the state; applied once the queued animations have played.
func set_marks(hero_marks: Dictionary, enemy_marks: Dictionary, hero_shield: bool, enemy_shield: bool) -> void:
	_wanted = {"hero": hero_marks, "enemy": enemy_marks, "hero_shield": hero_shield, "enemy_shield": enemy_shield}


func _sync_marks() -> void:
	if _wanted.is_empty():
		return
	for side: String in ["hero", "enemy"]:
		var want: Dictionary = _wanted[side]
		for id: String in MARK_ORDER:
			_set_mark(side, id, int(want.get(id, 0)))
		_show_sheet(side, bool(_wanted[side + "_shield"]))
	_wanted = {}


func _clear_marks() -> void:
	_wanted = {}
	for side: String in ["hero", "enemy"]:
		for id: String in MARK_ORDER:
			_set_mark(side, id, 0)
		_show_sheet(side, false)


## A ring of `count` glowing dots circling over the piece; it rebuilds when the count changes.
func _set_mark(side: String, id: String, count: int, pop: bool = false) -> void:
	if not MARK_COLORS.has(id):
		return
	var rings: Dictionary = _marks[side]
	var old: Node3D = rings.get(id)
	if old != null and int(old.get_meta("count", 0)) == count:
		return
	if old != null:
		rings.erase(id)
		var tw := old.create_tween()
		tw.tween_property(old, "scale", Vector3.ONE * 0.01, 0.2)
		tw.tween_callback(old.queue_free)
	if count <= 0:
		return
	var p := _actor(side)
	var ring := Node3D.new()
	ring.set_meta("count", count)
	world.add_child(ring)
	var level := MARK_ORDER.find(id)
	# On the page around the piece's base: from the 3/4 top camera a ring there reads at once;
	# several marks make concentric rings.
	var slot := _ring_slot(id)
	ring.global_position = Vector3(p.global_position.x, floor_y + 0.05, p.global_position.z)
	var c: Color = MARK_COLORS[id]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	sm.radial_segments = 8
	sm.rings = 4
	var r := (0.5 + 0.11 * slot) * p.scale.y
	# A faint circle under the dots so a single dot still reads as a ring.
	var circ := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = r - 0.02
	tor.outer_radius = r + 0.02
	tor.rings = 48
	tor.ring_segments = 4
	circ.mesh = tor
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(c, 0.8)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	circ.material_override = cm
	circ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(circ)
	for k in count:
		var dot := MeshInstance3D.new()
		dot.mesh = sm
		dot.material_override = m
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang := TAU * k / count
		dot.position = Vector3(cos(ang) * r, 0, sin(ang) * r)
		ring.add_child(dot)
	ring.set_meta("speed", 0.6 + 0.15 * level)
	rings[id] = ring
	ring.scale = Vector3.ONE * (0.01 if pop else 1.0)
	if pop:
		ring.create_tween().tween_property(ring, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Each mark has its own fixed ring so two never overlap: enemy stun 0, irritate 1;
## hero muddle 0, mute 1, blind 2, algorithm 3, double 4.
func _ring_slot(id: String) -> int:
	return {"stun": 0, "irritate": 1, "muddle": 0, "mute": 1, "blind": 2, "algorithm": 3, "double": 4}.get(id, 0)


func _spin_marks(delta: float) -> void:
	for side: String in _marks:
		for id: String in _marks[side]:
			var ring: Node3D = _marks[side][id]
			if is_instance_valid(ring):
				ring.rotation.y += delta * float(ring.get_meta("speed", 0.6))


## Alibi / an enemy shield: a sheet of paper stands up between the piece and its opponent.
func _show_sheet(side: String, on: bool) -> void:
	var sh: MeshInstance3D = _sheets.get(side)
	if on and sh == null:
		var p := _actor(side)
		var o := _other(side)
		sh = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.75, 1.0) * p.scale.y
		sh.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.93, 0.88, 0.76, 0.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.9
		sh.material_override = m
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(sh)
		var dir := (o.global_position - p.global_position)
		dir.y = 0
		dir = dir.normalized()
		sh.global_position = p.global_position + dir * 0.45 + Vector3(0, 0.55 * p.scale.y, 0)
		sh.look_at(sh.global_position + dir, Vector3.UP)
		sh.scale = Vector3(1, 0.05, 1)
		var tw := sh.create_tween().set_parallel()
		tw.tween_property(sh, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.55, 0.25)
		_sheets[side] = sh
	elif not on and sh != null:
		_sheets.erase(side)
		var m2 := sh.material_override as StandardMaterial3D
		var tw2 := sh.create_tween()
		tw2.tween_property(m2, "albedo_color:a", 0.0, 0.3)
		tw2.tween_callback(sh.queue_free)


func _sheet_hit(side: String) -> void:
	var sh: MeshInstance3D = _sheets.get(side)
	if sh == null:
		_show_sheet(side, true)
		sh = _sheets.get(side)
	if sh == null:
		return
	var tw := sh.create_tween()
	tw.tween_property(sh, "scale", Vector3(1.08, 0.94, 1), 0.06)
	tw.tween_property(sh, "scale", Vector3.ONE, 0.2)


const HERO_INK := Color(0.04, 0.05, 0.12)
const ENEMY_INK := Color(0.16, 0.03, 0.03)
const GOLD_INK := Color(1.0, 0.78, 0.3)
const INK_FLIGHT := 0.42


func _ink_color(side: String) -> Color:
	return HERO_INK if side == "hero" else ENEMY_INK


## Where a side's ink leaves from: the book on its lectern, else its head.
func _ink_mouth(side: String) -> Vector3:
	var i := 0 if side == "hero" else 1
	if i < lecterns.size():
		return lecterns[i].global_position + Vector3(0, 0.78, 0)
	return _head(_actor(side))


## Flings `count` squirts of ink from `side`'s lectern at the other piece. A squirt is a
## stream of tiny droplets on one arc (a lead drop, then a thinning tail with some spread),
## so it reads as liquid, not as one flying shape. On arrival: a spray of droplets and a
## splat on the page at the target's feet. `short`: the ink falls onto the spine instead.
## Returns the time until the last squirt lands.
func _ink(side: String, c: Color, count: int, size: float, short: bool = false, strong: bool = false) -> float:
	var target := _other(side)
	var from := _ink_mouth(side)
	var gap := 0.11
	var mat := _ink_material(c)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 10
	sm.rings = 6
	for i in count:
		var to := target.global_position + Vector3(randf_range(-0.1, 0.1), 0.75 * target.scale.y + randf_range(-0.15, 0.15), randf_range(-0.1, 0.1))
		if short:
			# Falls short: onto the page halfway between the speakers.
			var mid := from.lerp(target.global_position, 0.45)
			to = Vector3(mid.x + randf_range(-0.15, 0.15), floor_y + 0.02, mid.z + randf_range(-0.1, 0.2))
		var arc := 0.45 + randf_range(-0.08, 0.12)
		var bolt := _bolt_texture()
		if bolt != null:
			_ink_bolt(bolt, c, from, to, arc, size, i * gap)
		# With the painted bolt the spheres are only a thin trail of droplets behind it.
		var drops := 16 if bolt == null else 7
		for j in drops:
			var drop := MeshInstance3D.new()
			drop.mesh = sm
			drop.material_override = mat
			drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Lead drop biggest, tail thinner and more scattered.
			var r := size * (0.95 if j == 0 else randf_range(0.35, 0.7) * (1.0 - j / float(drops) * 0.55))
			if bolt != null:
				r *= 0.45
			drop.scale = Vector3.ONE * r
			drop.visible = false
			world.add_child(drop)
			var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.035 * j / float(drops)
			var tw := drop.create_tween()
			tw.tween_interval(i * gap + j * 0.011 + (0.03 if bolt != null else 0.0))
			tw.tween_callback(func() -> void: drop.visible = true)
			tw.tween_method(func(t: float) -> void:
				drop.position = from.lerp(to + off, t) + Vector3(0, arc * 4.0 * t * (1.0 - t), 0) + off * t, 0.0, 1.0, INK_FLIGHT)
			if j == 0:
				tw.tween_callback(func() -> void: _splash(to, c, size, target, short, strong))
			tw.tween_callback(drop.queue_free)
	return INK_FLIGHT + gap * (count - 1)


const BOLT_PATH := "res://assets/vfx/ink_bolt.png"
static var _bolt: Texture2D
static var _bolt_checked := false


## Painted ink stroke (assets/vfx/ink_bolt.png: white + alpha, head pointing right), or null.
static func _bolt_texture() -> Texture2D:
	if not _bolt_checked:
		_bolt_checked = true
		if ResourceLoader.exists(BOLT_PATH):
			_bolt = load(BOLT_PATH) as Texture2D
		elif FileAccess.file_exists(BOLT_PATH):
			var img := Image.load_from_file(ProjectSettings.globalize_path(BOLT_PATH))
			if img != null and not img.is_empty():
				_bolt = ImageTexture.create_from_image(img)
	return _bolt


## The painted stroke flies along the arc, always facing the camera and turned along its
## on-screen direction of travel (head first), stretching a little at the top of the arc.
func _ink_bolt(tex: Texture2D, c: Color, from: Vector3, to: Vector3, arc: float, size: float, delay: float) -> void:
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.modulate = Color(c.lightened(0.08), 1.0)
	sp.pixel_size = size * 14.0 / tex.get_width()
	sp.shaded = false
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.no_depth_test = false
	sp.visible = false
	world.add_child(sp)
	var path := func(t: float) -> Vector3:
		return from.lerp(to, t) + Vector3(0, arc * 4.0 * t * (1.0 - t), 0)
	var tw := sp.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void: sp.visible = true)
	tw.tween_method(func(t: float) -> void:
		var p: Vector3 = path.call(t)
		var q: Vector3 = path.call(minf(1.0, t + 0.02))
		sp.global_position = p
		var d := camera.unproject_position(q) - camera.unproject_position(p)
		var ang := atan2(-d.y, d.x)
		var cb := camera.global_transform.basis
		sp.global_transform.basis = Basis(cb.z.normalized(), ang) * cb.orthonormalized()
		var k := lerpf(0.55, 1.0, minf(1.0, t * 4.0))
		sp.scale = Vector3(k * (1.0 + 0.25 * sin(t * PI)), k, 1.0), 0.0, 1.0, INK_FLIGHT)
	tw.tween_callback(sp.queue_free)


func _ink_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.12
	m.metallic_specular = 0.9
	if c.is_equal_approx(GOLD_INK):
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.4
	return m


## Spray at the hit point, then an ink splat soaking into the page at the target's feet;
## it fades after a few seconds.
## By path: test scripts run with -s compile this file before autoloads exist.
func _sfx(n: String, pitch_jitter: float = 0.04) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(n, randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter))


func _splash(at: Vector3, c: Color, size: float, target: PieceAnim, short: bool, strong: bool = false) -> void:
	# By path: test scripts run with -s compile this file before autoloads exist.
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		# A miss lands on paper: lower and softer.
		sfx.play("attack_strong" if strong and not short else "attack_weak", randf_range(0.94, 1.06) * (0.85 if short else 1.0), -6.0 if short else 0.0)
	var spray := FX.burst(world, at, c, 22, 1.4, size * 0.3)
	if spray != null:
		spray.gravity = Vector3(0, -9.8, 0)
	# In front of the target (towards the camera), not under its base where it would hide.
	var foot := at if short else target.global_position + Vector3(randf_range(-0.35, 0.35), 0, randf_range(0.45, 0.7))
	var splat := MeshInstance3D.new()
	var qm := PlaneMesh.new()
	var w := size * randf_range(16.0, 20.0)
	qm.size = Vector2(w, w)
	splat.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _splat_texture(randi() % SPLAT_VARIANTS)
	m.albedo_color = Color(c, 0.92)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Matte: a glossy blot catches the key light and reads as a white puddle.
	m.roughness = 0.75
	m.metallic_specular = 0.2
	if c.is_equal_approx(GOLD_INK):
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.8
	splat.material_override = m
	splat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splat.position = Vector3(foot.x, floor_y + 0.03 + randf() * 0.004, foot.z)
	splat.rotation.y = randf() * TAU
	splat.scale = Vector3.ONE * 0.3
	world.add_child(splat)
	var tw := splat.create_tween()
	tw.tween_property(splat, "scale", Vector3.ONE, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_interval(4.5)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.5)
	tw.tween_callback(splat.queue_free)


const SPLAT_VARIANTS := 4
static var _splats: Array[Texture2D] = []


const SPLAT_DIR := "res://assets/vfx/"


## Ink splat (white + alpha; tinted by the material). Painted ones from assets/vfx/
## ink_splat_0.png, _1, ... (tools/ink_alpha.py makes them from generated art); without
## them, procedural: a lumpy central blob, droplets thrown around it, some with a streak.
static func _splat_texture(v: int) -> Texture2D:
	if _splats.is_empty():
		_splats = painted_splats()
		if _splats.is_empty():
			for k in SPLAT_VARIANTS:
				_splats.append(_make_splat(1000 + k * 37))
	return _splats[v % _splats.size()]


static func painted_splats() -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for k in 16:
		var p := "%sink_splat_%d.png" % [SPLAT_DIR, k]
		var t: Texture2D = null
		if ResourceLoader.exists(p):
			t = load(p) as Texture2D
		elif FileAccess.file_exists(p):
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			if img != null and not img.is_empty():
				t = ImageTexture.create_from_image(img)
		if t == null:
			break
		out.append(t)
	return out


static func _make_splat(seed_v: int) -> Texture2D:
	var n := 128
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var c := Vector2(n, n) / 2.0
	var blobs: Array = []  # [centre, radius]
	for i in 7:
		blobs.append([c + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12)), rng.randf_range(14, 26)])
	for i in rng.randi_range(9, 14):
		var a := rng.randf() * TAU
		var d := rng.randf_range(30, 58)
		var r := rng.randf_range(1.5, 5.0) * (1.0 - (d - 30) / 60.0)
		var p := c + Vector2(cos(a), sin(a)) * d
		blobs.append([p, r])
		if rng.randf() < 0.5:  # streak back towards the blob
			for s in 6:
				blobs.append([p.lerp(c, s * 0.06), r * (1.0 - s * 0.12)])
	# Each blob only touches its own bounding box (a full scan per blob is far too slow).
	var alpha := PackedFloat32Array()
	alpha.resize(n * n)
	for b: Array in blobs:
		var bc: Vector2 = b[0]
		var br: float = b[1]
		for y in range(maxi(0, int(bc.y - br - 1)), mini(n, int(bc.y + br + 2))):
			for x in range(maxi(0, int(bc.x - br - 1)), mini(n, int(bc.x + br + 2))):
				var v := clampf(0.5 - (Vector2(x + 0.5, y + 0.5).distance_to(bc) - br), 0.0, 1.0)
				if v > alpha[y * n + x]:
					alpha[y * n + x] = v
	for i in alpha.size():
		if alpha[i] > 0.0:
			img.set_pixel(i % n, i / n, Color(1, 1, 1, alpha[i]))
	return ImageTexture.create_from_image(img)


func _light_flash(c: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.omni_range = 8.0
	l.light_energy = energy
	l.position = Vector3(0, 1.5, 1.0)
	world.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


static func _find_prefix(root: Node, prefix: String) -> Node3D:
	for n in root.find_children(prefix + "*", "Node3D", true, false):
		return n as Node3D
	return null
