class_name Board3D
extends SubViewportContainer
## 3D wing map built from the Blender hall tiles. Halls rise out of the fog when revealed,
## the hero hops from hall to hall, lamps flicker, bosses idle in their lairs.
## Input: LMB move, RMB/MMB drag to pan, wheel to zoom.

signal cell_clicked(cell: Vector2i)

const TYPE_NAMES := {
	"empty": "Пустой зал", "shelf": "Полка", "encounter": "Встреча", "sanctuary": "Святилище",
	"stairs": "Лестница", "burnt": "Сожжённый зал", "lair": "Логово Хранителя",
}
## Hall floors sit a little above y=0; markers float just over them.
const MARKER_Y := 0.3
## Reach rings take the colour of what waits in the hall; plain halls barely glow.
const REACH_COLORS := {
	"empty": Color(0.93, 0.86, 0.72), "shelf": Color(1.0, 0.72, 0.22), "encounter": Color(0.92, 0.2, 0.14),
	"sanctuary": Color(0.5, 0.86, 0.45), "stairs": Color(0.4, 0.6, 1.0), "burnt": Color(0.95, 0.48, 0.18),
	"lair": Color(0.78, 0.06, 0.06),
}
## Glow strength per hall type (empty halls stay faint and have no orb).
const REACH_ENERGY := {"empty": 0.9, "lair": 3.2}
## Path preview: small white rings on the halls the pawn will hop through.
const PATH_COLOR := Color(1.0, 0.97, 0.9)
const WING_LIGHT := {1: Color(1.0, 0.78, 0.48), 2: Color(0.95, 0.85, 0.7), 3: Color(1.0, 0.55, 0.3), 4: Color(1.0, 0.35, 0.3)}

var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var pivot: Node3D
var sun: DirectionalLight3D
var env: Environment
var tiles_root: Node3D
var markers_root: Node3D
var hover_marker: MeshInstance3D
var hero: PieceAnim
var hero_piece_id := ""
var dust: CPUParticles3D
var hover: Vector2i = Vector2i(9999, 9999)
var busy := false

var _tiles: Dictionary = {}    # cell -> {"node": Node3D, "key": String}
var _enemies: Dictionary = {}  # cell -> {"anim": PieceAnim, "id": String}
var _fog_mesh: ArrayMesh
var _fog_mat: StandardMaterial3D
var _ring_mesh: ArrayMesh
var _ring_mats: Dictionary = {}  # hall type -> StandardMaterial3D
var _lair_ring_mesh: ArrayMesh
var _path_mesh: ArrayMesh
var _path_mat: StandardMaterial3D
var path_root: Node3D
var _path_for: Vector2i = Vector2i(9999, 9999)
var _fog_edge_mat: StandardMaterial3D
var _orb_mesh: SphereMesh
var _yaw := 0.0
var _pitch := -52.0
var _dist := 17.0
var _pan := Vector3.ZERO
var _dragging := false
var _t := 0.0
var _first_sync := true
var _filler: Node3D
var _filler_key := ""
var die: Die3D
var _die_tw: Tween


func _ready() -> void:
	stretch = true
	FX.ink_post(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	viewport = SubViewport.new()
	FX.native_res(self, viewport)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.handle_input_locally = false
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	_build_environment()
	tiles_root = Node3D.new()
	world.add_child(tiles_root)
	markers_root = Node3D.new()
	world.add_child(markers_root)
	_fog_mesh = Models.hex_mesh(Models.HEX_R * 0.97, 0.12)
	_fog_mat = StandardMaterial3D.new()
	_fog_mat.albedo_color = Color(0.11, 0.09, 0.075)
	_fog_mat.roughness = 1.0
	_fog_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mesh = Models.hex_ring_mesh(Models.HEX_R * 0.9, 0.28)
	_lair_ring_mesh = Models.hex_ring_mesh(Models.HEX_R * 0.9, 0.44)
	for t: String in REACH_COLORS:
		_ring_mats[t] = Models.emissive(REACH_COLORS[t], float(REACH_ENERGY.get(t, 2.5)), 0.6 if t == "empty" else 0.9)
	_path_mesh = Models.hex_ring_mesh(Models.HEX_R * 0.42, 0.14)
	_path_mat = Models.emissive(PATH_COLOR, 2.2, 0.85)
	path_root = Node3D.new()
	world.add_child(path_root)
	var orb := SphereMesh.new()
	orb.radius = 0.14
	orb.height = 0.28
	_orb_mesh = orb
	_fog_edge_mat = Models.emissive(Color(0.35, 0.28, 0.2), 0.4, 0.5)
	hover_marker = MeshInstance3D.new()
	hover_marker.mesh = Models.hex_ring_mesh(Models.HEX_R * 0.96, 0.24)
	hover_marker.material_override = Models.emissive(Color(1, 1, 1), 2.5, 0.9)
	hover_marker.visible = false
	world.add_child(hover_marker)
	dust = FX.dust(Vector3(9, 2.5, 7), 90)
	world.add_child(dust)
	sync()


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.03, 0.028)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.45, 0.35)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.065, 0.05)
	env.fog_density = 0.012
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -160, 0)
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.light_energy = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	world.add_child(sun)
	pivot = Node3D.new()
	world.add_child(pivot)
	camera = Camera3D.new()
	camera.fov = 45
	pivot.add_child(camera)
	_apply_camera()


func _apply_camera() -> void:
	pivot.rotation_degrees = Vector3(_pitch, _yaw, 0)
	camera.position = Vector3(0, 0, _dist)


# --- sync with Game ---------------------------------------------------------

func sync() -> void:
	if Game.map == null or world == null:
		return
	var m := Game.map
	var seen := {}
	for c: Vector2i in m.cells:
		seen[c] = true
		_sync_tile(c, m.cell(c))
	_sync_filler(m)
	for c: Vector2i in _tiles.keys():
		if not seen.has(c):
			_vanish(_tiles[c]["node"])
			_tiles.erase(c)
	_sync_enemies()
	_sync_hero()
	_sync_markers()
	_sync_lamp()
	_first_sync = false


func _tile_key(c: Vector2i, cl: Dictionary) -> String:
	if not bool(cl.get("revealed", false)):
		return "fog"
	return "%d_%s_%d" % [Game.wing, Game.cell_display_type(c), int(cl.get("pair", -1)) % 2]


func _sync_tile(c: Vector2i, cl: Dictionary) -> void:
	var key := _tile_key(c, cl)
	if _tiles.has(c) and String(_tiles[c]["key"]) == key:
		return
	var old: Node3D = _tiles[c]["node"] if _tiles.has(c) else null
	var node: Node3D
	var pos := Models.cell_pos(c)
	if key == "fog":
		var mi := MeshInstance3D.new()
		mi.mesh = _fog_mesh
		mi.material_override = _fog_mat
		mi.position = pos + Vector3(0, -0.1, 0)
		var edge := MeshInstance3D.new()
		edge.mesh = _ring_mesh
		edge.material_override = _fog_edge_mat
		edge.position = Vector3(0, 0.13, 0)
		mi.add_child(edge)
		node = mi
	else:
		var t := Game.cell_display_type(c)
		node = Models.hall(Game.wing, t, int(cl.get("pair", -1)) % 2 == 1)
		if node == null:
			node = Node3D.new()
		node.position = pos
		_decorate(node, t)
	tiles_root.add_child(node)
	_tiles[c] = {"node": node, "key": key}
	if old != null:
		_vanish(old)
	if key != "fog" and not _first_sync:
		# Rise out of the fog in a wave from the hero.
		var delay := 0.05 * Hex.distance(c, Game.pos)
		node.position.y = -3.0
		node.scale = Vector3(0.85, 0.85, 0.85)
		var tw := node.create_tween().set_parallel()
		tw.tween_property(node, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
		tw.tween_property(node, "scale", Vector3.ONE, 0.5).set_delay(delay)
		tw.chain().tween_callback(func() -> void: FX.puff(world, pos))


## Unreachable ground around the wing: the same hall tiles as the map, sunk a tier lower per
## ring and darkened, so the wing reads as a terrace above lower, unlit floors of the Library.
## One MultiMesh per (hall type, ring band), rebuilt when the wing changes.
const FILLER_DEPTH := 6
const FILLER_TYPES := ["empty", "shelf", "burnt", "empty"]
## Ring band -> [drop below the map floor, haze amount (0 clear .. 1 gone)].
const FILLER_BANDS := [[-3.0, 0.55], [-6.2, 0.78], [-9.5, 0.92]]
const FILLER_SHADER := preload("res://src/view3d/filler_fog.gdshader")


func _sync_filler(m: HexMap) -> void:
	var key := "%d_%d" % [Game.wing, m.cells.size()]
	if key == _filler_key:
		return
	_filler_key = key
	if _filler != null:
		_filler.queue_free()
	_filler = Node3D.new()
	world.add_child(_filler)
	var dist := {}
	var frontier: Array[Vector2i] = []
	for c: Vector2i in m.cells:
		dist[c] = 0
		frontier.append(c)
	# buckets[band][type] -> Array[Transform3D]
	var buckets := []
	for band in FILLER_BANDS.size():
		var row := []
		for t in FILLER_TYPES.size():
			row.append([])
		buckets.append(row)
	var rng := RandomNumberGenerator.new()
	rng.seed = Game.wing * 7919 + m.cells.size()
	for d in range(1, FILLER_DEPTH + 1):
		var next: Array[Vector2i] = []
		for c in frontier:
			for n in Hex.neighbors(c):
				if dist.has(n):
					continue
				dist[n] = d
				next.append(n)
				var band := mini(int((d - 1) / 2.0), FILLER_BANDS.size() - 1)
				var y: float = FILLER_BANDS[band][0] + rng.randf_range(-0.3, 0.3)
				var xf := Transform3D(Basis(Vector3.UP, PI / 3.0 * rng.randi_range(0, 5)), Models.cell_pos(n) + Vector3(0, y, 0))
				buckets[band][rng.randi_range(0, FILLER_TYPES.size() - 1)].append(xf)
		frontier = next
	for band in FILLER_BANDS.size():
		for t in FILLER_TYPES.size():
			var xfs: Array = buckets[band][t]
			if xfs.is_empty():
				continue
			var mesh := _dim_hall_mesh(String(FILLER_TYPES[t]), float(FILLER_BANDS[band][1]))
			if mesh == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, xfs[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_filler.add_child(mmi)


## A copy of the wing's hall mesh with every material darkened (lamps unlit).
func _dim_hall_mesh(t: String, k: float) -> Mesh:
	var hall := Models.hall(Game.wing, t)
	if hall == null:
		return null
	var src: MeshInstance3D = Models.meshes(hall)[0] if not Models.meshes(hall).is_empty() else null
	if src == null:
		hall.free()
		return null
	var mesh := src.mesh.duplicate() as Mesh
	# Haze shader: greyed, flat-lit, mixed into the background colour by band.
	for i in mesh.get_surface_count():
		var m0 := src.get_active_material(i) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = FILLER_SHADER
		if m0 != null:
			m.set_shader_parameter("tint", m0.albedo_color)
			if m0.albedo_texture != null:
				m.set_shader_parameter("tex", m0.albedo_texture)
		m.set_shader_parameter("fog", k)
		mesh.surface_set_material(i, m)
	hall.free()
	return mesh


## Rolls the Roman d20 onto the floor of the hero's hall, beside the piece (decryption).
func roll_die(n: int) -> void:
	if hero == null:
		return
	if die == null:
		die = Die3D.new(1.6)
		world.add_child(die)
	if _die_tw != null and _die_tw.is_valid():
		_die_tw.kill()
	die.scale = Vector3.ONE * 1.6
	var base := hero.global_position
	# Behind the pawn (up on screen), so the dialog box at the bottom does not cover it.
	var to := base + Vector3(1.0, 0.0, -1.3)
	die.roll(n, to + Vector3(-1.6, 2.6, 0.8), to)
	var tw := die.create_tween()
	_die_tw = tw
	tw.tween_interval(Die3D.DURATION + 2.5)
	tw.tween_property(die, "scale", Vector3.ONE * 0.01, 0.25)
	tw.tween_callback(func() -> void:
		die.visible = false
		die.scale = Vector3.ONE * 1.6)


## Per-hall effects: embers, shrine sparkles, lair light.
func _decorate(node: Node3D, t: String) -> void:
	var lamp_c: Color = WING_LIGHT.get(Game.wing, Color(1, 0.8, 0.5))
	match t:
		"burnt":
			var e := FX.embers(1.4)
			e.position = Vector3(0, 0.3, 0)
			node.add_child(e)
			var l := FX.flicker_light(Color(1.0, 0.4, 0.15), 1.4, 5.0)
			l.position = Vector3(0, 0.8, 0)
			node.add_child(l)
		"sanctuary":
			var s := FX.sparkles(Color(1.0, 0.85, 0.45), 1.3, 20)
			s.position = Vector3(0, 1.2, 0)
			node.add_child(s)
			var l := FX.flicker_light(lamp_c, 1.6, 6.0)
			l.position = Vector3(0, 1.8, 0)
			node.add_child(l)
		"stairs":
			var s := FX.sparkles(Color(0.55, 0.75, 1.0), 0.8, 12)
			s.position = Vector3(0, 0.6, 0)
			s.gravity = Vector3(0, 0.8, 0)
			node.add_child(s)
		"lair":
			var l := FX.flicker_light(Color(1.0, 0.3, 0.25), 2.2, 7.0)
			l.position = Vector3(0, 2.0, 0)
			node.add_child(l)
			var e := FX.sparkles(Color(1.0, 0.35, 0.3), 1.6, 24)
			e.position = Vector3(0, 0.5, 0)
			node.add_child(e)


func _vanish(n: Node3D) -> void:
	if n == null or not is_instance_valid(n):
		return
	var tw := n.create_tween().set_parallel()
	tw.tween_property(n, "position:y", n.position.y - 2.5, 0.4).set_ease(Tween.EASE_IN)
	tw.tween_property(n, "scale", Vector3.ONE * 0.6, 0.4)
	tw.chain().tween_callback(n.queue_free)


func _sync_enemies() -> void:
	var m := Game.map
	var want := {}
	for c: Vector2i in m.cells:
		var cl := m.cell(c)
		if not bool(cl.get("revealed", false)) or cl.has("fake"):
			continue
		var t := String(cl.get("type", ""))
		if t in ["encounter", "lair"] and String(cl.get("enemy", "")) != "":
			want[c] = String(cl["enemy"])
	for c: Vector2i in _enemies.keys():
		if not want.has(c) or String(_enemies[c]["id"]) != String(want[c]):
			var a: PieceAnim = _enemies[c]["anim"]
			_enemies.erase(c)
			if is_instance_valid(a):
				FX.burst(world, a.global_position + Vector3(0, 0.8, 0), Color(0.9, 0.85, 0.7), 24, 2.0)
				a.topple(Models.cell_pos(Game.pos)).finished.connect(func() -> void: _vanish(a))
	for c: Vector2i in want:
		if _enemies.has(c):
			continue
		var model := Models.enemy(want[c])
		if model == null:
			continue
		var a := PieceAnim.new().setup(model, Color(1, 0.3, 0.25, 1) if Game.map.type_at(c) == "lair" else Color(0, 0, 0, 0), 0.6)
		world.add_child(a)
		var boss := Game.map.type_at(c) == "lair"
		a.position = Models.cell_pos(c) + (Vector3.ZERO if boss else Vector3(0.7, 0, -0.5))
		if boss:
			a.scale = Vector3.ONE * 1.3
		a.face(Models.cell_pos(Game.pos))
		Models.set_shadows(a, true)
		if not _first_sync:
			a.spawn_in(0.05 * Hex.distance(c, Game.pos) + 0.4)
		_enemies[c] = {"anim": a, "id": want[c]}


func _sync_hero() -> void:
	var h := Game.hero
	if hero == null or hero_piece_id != h.piece:
		var old_pos := hero.position if hero != null else Models.cell_pos(Game.pos)
		if hero != null:
			FX.burst(world, hero.global_position + Vector3(0, 1, 0), h.color(), 60, 3.5)
			hero.queue_free()
		var model := Models.piece(h.piece)
		if model == null:
			model = Node3D.new()
		hero = PieceAnim.new().setup(model, h.color(), 0.4 if h.branch == "" else 1.1)
		world.add_child(hero)
		hero.position = old_pos
		Models.set_shadows(hero, true)
		var lantern := FX.flicker_light(Color(1.0, 0.82, 0.55), 1.8, 7.5)
		lantern.position = Vector3(0, 2.2, 0)
		lantern.shadow_enabled = false
		hero.add_child(lantern)
		if not _first_sync:
			hero.spawn_in()
		hero_piece_id = h.piece
	elif hero.glow_mat != null:
		hero.glow_mat.set_shader_parameter("glow_color", h.color())
	if not busy:
		var target := Models.cell_pos(Game.pos)
		if not _first_sync and hero.position.distance_to(target) > Models.HEX_R * 2.5:
			# Stairs or rollback: vanish in a swirl, reappear in the far hall.
			FX.burst(world, hero.global_position + Vector3(0, 0.8, 0), Color(0.55, 0.75, 1.0), 40, 2.0)
			hero.position = target
			FX.burst(world, target + Vector3(0, 0.8, 0), Color(0.55, 0.75, 1.0), 40, 2.0)
			hero.spawn_in()
		else:
			hero.position = target
	if _first_sync and not Game.last_victory.is_empty():
		_defeated_ghost(Game.last_victory)
		Game.last_victory = {}


## The opponent we just beat stands in the hall for a moment, then topples.
func _defeated_ghost(v: Dictionary) -> void:
	var c: Vector2i = v["cell"]
	var model := Models.enemy(String(v["enemy"]))
	if model == null:
		return
	var a := PieceAnim.new().setup(model)
	world.add_child(a)
	a.position = Models.cell_pos(c) + Vector3(0.7, 0, -0.5)
	a.face(Models.cell_pos(c))
	var tw := a.create_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void:
		FX.burst(world, a.global_position + Vector3(0, 0.9, 0), Color(1, 0.9, 0.6), 50, 3.0)
		a.topple(Models.cell_pos(c)).finished.connect(func() -> void: _vanish(a)))


func _sync_markers() -> void:
	_show_path(Vector2i(9999, 9999))
	for n in markers_root.get_children():
		n.queue_free()
	var i := 0
	for c: Vector2i in Game.reachable:
		var t := Game.cell_display_type(c)
		var mat: StandardMaterial3D = _ring_mats.get(t, _ring_mats["empty"])
		var mi := MeshInstance3D.new()
		mi.mesh = _lair_ring_mesh if t == "lair" else _ring_mesh
		mi.material_override = mat
		mi.position = Models.cell_pos(c) + Vector3(0, MARKER_Y, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		markers_root.add_child(mi)
		if _ring_mats.has(t) and t != "empty":
			var orb := MeshInstance3D.new()
			orb.mesh = _orb_mesh
			orb.material_override = mat
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.position = Vector3(0, 2.6, 0)
			orb.set_meta("phase", i * 0.7)
			mi.add_child(orb)
		mi.scale = Vector3.ONE * 0.3
		mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(i * 0.02)
		i += 1
	# The Flyuger: a gold beacon on the next hall towards the lair, and one over the lair itself.
	if Game.map != null:
		for c: Vector2i in [Game.lair_direction(), Game.map.lair]:
			if c == Game.pos:
				continue
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(1.0, 0.82, 0.35)
			gm.emission_enabled = true
			gm.emission = Color(1.0, 0.75, 0.3)
			gm.emission_energy_multiplier = 2.5
			var beacon := MeshInstance3D.new()
			beacon.mesh = _orb_mesh
			beacon.material_override = gm
			beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beacon.position = Models.cell_pos(c) + Vector3(0, 3.4 if c == Game.map.lair else 3.0, 0)
			beacon.scale = Vector3.ONE * (2.2 if c == Game.map.lair else 1.4)
			markers_root.add_child(beacon)


func _sync_lamp() -> void:
	# The Lamp burns down: the light gets dimmer and the halls foggier.
	var k := 0.0  # v4: no Lamp, the light stays steady
	var lc: Color = WING_LIGHT.get(Game.wing, Color(1, 0.8, 0.5))
	var tw := create_tween().set_parallel()
	tw.tween_property(sun, "light_energy", lerpf(0.6, 0.22, k), 1.0)
	tw.tween_property(sun, "light_color", lc.lerp(Color(1, 1, 1), 0.4), 1.0)
	tw.tween_property(env, "ambient_light_energy", lerpf(0.4, 0.15, k), 1.0)
	tw.tween_property(env, "fog_density", lerpf(0.012, 0.03, k), 1.0)


# --- animation API --------------------------------------------------------------

## Hops the hero along `path` (cells). Await `.finished` on the returned tween.
func animate_hero(path: Array) -> Tween:
	busy = true
	hover_marker.visible = false
	for n in markers_root.get_children():
		n.queue_free()
	_show_path(Vector2i(9999, 9999))
	var pts: Array = []
	for c: Vector2i in path:
		pts.append(Models.cell_pos(c))
	if not pts.is_empty():
		hero.face(pts[0])
	var tw := hero.hop_path(pts)
	# A knock on every cell landed, not only the last one.
	var sfx := get_node_or_null("/root/Sfx")
	var knock := func() -> void:
		if sfx != null:
			sfx.play("piece", randf_range(0.94, 1.06))
	hero.landed.connect(knock)
	tw.finished.connect(func() -> void:
		busy = false
		hero.landed.disconnect(knock)
		FX.puff(world, hero.global_position)
		_pan = Vector3.ZERO)
	return tw


func flash_hero(c: Color) -> void:
	if hero != null:
		hero.flash(c, 2.5)
		FX.burst(world, hero.global_position + Vector3(0, 1.0, 0), c, 40, 2.5)


# --- camera & input -------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if hero == null:
		return
	var target := hero.position + _pan
	pivot.position = pivot.position.lerp(target, clampf(delta * 5.0, 0.0, 1.0))
	dust.position = pivot.position + Vector3(0, 1.5, 0)
	var pulse := sin(_t * 4.0)
	for t: String in _ring_mats:
		var base := float(REACH_ENERGY.get(t, 2.5))
		# The lair pulses slower and deeper; the rest breathe together.
		var p := sin(_t * 2.0) if t == "lair" else pulse
		(_ring_mats[t] as StandardMaterial3D).emission_energy_multiplier = base * (0.8 + 0.3 * p)
	for mk in markers_root.get_children():
		if mk.get_child_count() > 0:
			var orb := mk.get_child(0) as Node3D
			orb.position.y = 2.6 + sin(_t * 2.5 + float(orb.get_meta("phase", 0.0))) * 0.2
	if hover_marker.visible:
		hover_marker.position.y = MARKER_Y + 0.05 + sin(_t * 5.0) * 0.04


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			var right := camera.global_transform.basis.x
			var fwd := Vector3(-camera.global_transform.basis.z.x, 0, -camera.global_transform.basis.z.z).normalized()
			_pan -= (right * mm.relative.x - fwd * mm.relative.y) * _dist * 0.0016
		_update_hover(mm.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist = clampf(_dist * 0.9, 7.0, 40.0)
			_apply_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist = clampf(_dist * 1.1, 7.0, 40.0)
			_apply_camera()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not busy:
			var c := _pick(mb.position)
			if c.x != 9999:
				cell_clicked.emit(c)


func _pick(screen: Vector2) -> Vector2i:
	if camera == null:
		return Vector2i(9999, 9999)
	# Container point -> viewport pixel (the viewport renders at native window size).
	if size.x > 0.0:
		screen *= Vector2(viewport.size) / size
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i(9999, 9999)
	var t := -from.y / dir.y
	if t < 0:
		return Vector2i(9999, 9999)
	return Models.world_to_cell(from + dir * t)


func _update_hover(screen: Vector2) -> void:
	hover = _pick(screen)
	var show := Game.map != null and Game.map.has(hover) and bool(Game.map.cell(hover).get("revealed", false)) and not busy
	hover_marker.visible = show
	if show:
		hover_marker.position = Models.cell_pos(hover) + Vector3(0, MARKER_Y + 0.05, 0)
		var reach := Game.reachable.has(hover)
		(hover_marker.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.9) if reach else Color(0.6, 0.55, 0.5, 0.5)
	_show_path(hover if show else Vector2i(9999, 9999))


## Small rings on the halls the pawn will pass through on the way to `target` (not the target).
func _show_path(target: Vector2i) -> void:
	if target == _path_for:
		return
	_path_for = target
	for n in path_root.get_children():
		n.queue_free()
	if busy or not Game.reachable.has(target):
		return
	var path: Array = Game.reachable[target]["path"]
	for k in path.size() - 1:
		var mi := MeshInstance3D.new()
		mi.mesh = _path_mesh
		mi.material_override = _path_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Models.cell_pos(path[k]) + Vector3(0, MARKER_Y + 0.08, 0)
		path_root.add_child(mi)


func hover_text() -> String:
	if Game.map == null or not Game.map.has(hover):
		return ""
	var cl := Game.map.cell(hover)
	if not bool(cl.get("revealed", false)):
		return "Туман"
	var t := Game.cell_display_type(hover)
	var s := String(TYPE_NAMES.get(t, t))
	if t in ["encounter", "lair"] and String(cl.get("enemy", "")) != "" and not cl.has("fake"):
		s += ": " + String(GameData.enemy(String(cl["enemy"])).get("name", ""))
	if bool(cl.get("island", false)):
		s += " (остров: только прыжком)"
	if Game.reachable.has(hover):
		s += "  · шагов: %d" % int(Game.reachable[hover]["cost"])
	elif hover != Game.pos and bool(cl.get("revealed", false)):
		s += "  · далеко"
	return s
