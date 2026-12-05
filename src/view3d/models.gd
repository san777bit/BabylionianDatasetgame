class_name Models
extends RefCounted
## Model lookup for the assets exported from chess_pieces_recovered.blend (tools/export_blender.py).

const HEX_R := 2.52  # circumradius of the Blender hall tiles (flat-top hexes)
const GLOW_SHADER := preload("res://src/view3d/branch_glow.gdshader")

const BOSSES := {
	"rook_archivist": "res://assets/models/bosses/rook_archivist.glb",
	"bishop_commentator": "res://assets/models/bosses/bishop_commentator.glb",
	"knight_heretic": "res://assets/models/bosses/knight_heretic.glb",
	"queen_censor": "res://assets/models/bosses/queen_censor.glb",
}
## Enemy glyph -> piece model for ordinary opponents.
const GLYPH_PIECES := {"♟": "pawn", "♝": "bishop", "♜": "rook", "♞": "knight", "♛": "queen", "♚": "king"}

static var _cache: Dictionary = {}


static func scene(path: String) -> PackedScene:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


static func instance(path: String) -> Node3D:
	var s := scene(path)
	return s.instantiate() as Node3D if s != null else null


## Flat-top axial -> world (x, z) on the floor.
static func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(HEX_R * 1.5 * c.x, 0.0, HEX_R * sqrt(3.0) * (c.y + c.x / 2.0))


static func world_to_cell(p: Vector3) -> Vector2i:
	var q := (2.0 / 3.0 * p.x) / HEX_R
	var r := (-1.0 / 3.0 * p.x + sqrt(3.0) / 3.0 * p.z) / HEX_R
	return Hex.round_axial(q, r)


static func hall(wing: int, type: String, alt: bool = false) -> Node3D:
	var key := type
	if type == "stairs" and alt:
		key = "stairs_up"
	var n := instance("res://assets/models/halls/w%d_%s.glb" % [clampi(wing, 1, 4), key])
	if n != null:
		tame_emission(n)
	return n


## Debate arena from Blender (assets/models/arenas/arena_w{n}[_boss].glb, arena_finale.glb).
## Returns null when the file is not there yet; Arena3D then falls back to a hall.
static func arena(wing: int, boss: bool, finale: bool) -> Node3D:
	var path := "res://assets/models/arenas/arena_finale.glb" if finale \
		else "res://assets/models/arenas/arena_w%d%s.glb" % [clampi(wing, 1, 4), "_boss" if boss else ""]
	if boss and not ResourceLoader.exists(path):
		path = "res://assets/models/arenas/arena_w%d.glb" % clampi(wing, 1, 4)  # no boss book yet: the wing's own
	if not ResourceLoader.exists(path):
		return null
	var n := instance(path)
	if n != null:
		tame_emission(n)
		book_materials(n)
	return n


## The book glb carries flat Principled colours: pages 0.8 grey (blows out under the key
## light) and a dark cover. Pages become warm, matte, slightly uneven paper; covers matte
## leather. Shared imported materials, so each is adjusted once.
static func book_materials(n: Node) -> void:
	for mi in meshes(n):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m == null or m.has_meta("book"):
				continue
			m.set_meta("book", true)
			if m.resource_name == "Material":
				m.albedo_color = PAPER
				m.albedo_texture = paper_texture()
				m.roughness = 0.95
				m.metallic_specular = 0.2
			else:
				m.albedo_color = m.albedo_color.lightened(0.12)
				m.roughness = 0.7
				m.metallic_specular = 0.3


const PAPER := Color(0.74, 0.64, 0.48)
static var _paper: Texture2D


## Soft blotchy noise around white, multiplied with PAPER: old paper, not a flat card.
static func paper_texture() -> Texture2D:
	if _paper == null:
		var t := NoiseTexture2D.new()
		t.width = 256
		t.height = 256
		t.seamless = true
		var fn := FastNoiseLite.new()
		fn.frequency = 0.02
		fn.fractal_octaves = 4
		t.noise = fn
		var g := Gradient.new()
		g.set_color(0, Color(0.82, 0.76, 0.66))
		g.set_color(1, Color(1.0, 0.98, 0.94))
		t.color_ramp = g
		_paper = t
	return _paper


## Blender lamp/flame materials export very hot; clamp them so lamps glow instead of blowing out.
## Imported materials are shared resources, so each is adjusted once.
static func tame_emission(n: Node) -> void:
	for mi in meshes(n):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m == null or m.has_meta("tamed"):
				continue
			m.set_meta("tamed", true)
			if m.emission_enabled:
				m.emission_energy_multiplier = minf(m.emission_energy_multiplier, 0.6)


static func piece(id: String) -> Node3D:
	return instance("res://assets/models/pieces/%s.glb" % id)


## Model for an enemy id: bosses have their own, the rest use a dark piece by glyph.
static func enemy(enemy_id: String) -> Node3D:
	if BOSSES.has(enemy_id):
		return instance(BOSSES[enemy_id])
	var e := GameData.enemy(enemy_id)
	var n := piece(String(GLYPH_PIECES.get(String(e.get("glyph", "♟")), "pawn")))
	if n != null:
		var tint := Color(String(e.get("color", "#777777")))
		recolor(n, Color(0.12, 0.1, 0.09).lerp(tint, 0.35))
		if enemy_id == "librarian":
			n.scale = Vector3.ONE * 1.25
	return n


static func meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(meshes(c))
	return out


## Darkens/tints an imported piece: white marble becomes an opponent's figure.
static func recolor(n: Node, c: Color) -> void:
	for mi in meshes(n):
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			var m := StandardMaterial3D.new()
			if src is StandardMaterial3D:
				m = (src as StandardMaterial3D).duplicate()
			m.albedo_color = c
			m.roughness = 0.45
			mi.set_surface_override_material(s, m)


## Adds the branch glow overlay; returns the material so callers can flash it.
static func glow(n: Node, c: Color, strength: float = 0.8) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLOW_SHADER
	m.set_shader_parameter("glow_color", c)
	m.set_shader_parameter("strength", strength)
	for mi in meshes(n):
		mi.material_overlay = m
	return m


static func set_shadows(n: Node, on: bool) -> void:
	for mi in meshes(n):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Flat hexagon slab for fog / markers.
static func hex_mesh(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for i in 6:
		var a := deg_to_rad(60.0 * i)
		top.append(Vector3(cos(a) * radius, height, sin(a) * radius))
		bottom.append(Vector3(cos(a) * radius, 0.0, sin(a) * radius))
	for i in 6:
		var j := (i + 1) % 6
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(0, height, 0))
		st.add_vertex(top[j])
		st.add_vertex(top[i])
		var n := ((top[i] + top[j]) / 2.0 * Vector3(1, 0, 1)).normalized()
		st.set_normal(n)
		st.add_vertex(top[i])
		st.add_vertex(top[j])
		st.add_vertex(bottom[j])
		st.add_vertex(top[i])
		st.add_vertex(bottom[j])
		st.add_vertex(bottom[i])
	return st.commit()


## Hexagon outline ring (for reachable / hover markers).
static func hex_ring_mesh(radius: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in 6:
		var a := deg_to_rad(60.0 * i)
		var b := deg_to_rad(60.0 * (i + 1))
		var o1 := Vector3(cos(a), 0, sin(a)) * radius
		var o2 := Vector3(cos(b), 0, sin(b)) * radius
		var i1 := Vector3(cos(a), 0, sin(a)) * (radius - width)
		var i2 := Vector3(cos(b), 0, sin(b)) * (radius - width)
		st.add_vertex(o1)
		st.add_vertex(i2)
		st.add_vertex(o2)
		st.add_vertex(o1)
		st.add_vertex(i1)
		st.add_vertex(i2)
	return st.commit()


static func emissive(c: Color, energy: float = 1.5, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
