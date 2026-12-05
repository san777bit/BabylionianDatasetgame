class_name Desk
## The scribe's desk under the debate book: wood top and props around the book, one look per
## wing (I warm oak, II cold archive, III burnt, IV royal velvet). Primitives only, seeded per
## wing so the same wing always looks the same. Props sit outside the book's footprint.

const LOOKS := {
	1: {"wood": [Color(0.18, 0.1, 0.05), Color(0.42, 0.26, 0.13)], "light": Color(1.0, 0.75, 0.45), "energy": 1.4,
		"covers": [Color(0.45, 0.12, 0.08), Color(0.15, 0.25, 0.18), Color(0.35, 0.25, 0.12)],
		"props": ["candle", "candle", "inkwell", "stack", "stack", "pages"]},
	2: {"wood": [Color(0.1, 0.11, 0.12), Color(0.27, 0.28, 0.3)], "light": Color(0.7, 0.82, 1.0), "energy": 1.1,
		"covers": [Color(0.2, 0.25, 0.32), Color(0.32, 0.3, 0.26), Color(0.16, 0.18, 0.2)],
		"props": ["catalog", "catalog", "scroll", "scroll", "candle", "stack", "pages"]},
	3: {"wood": [Color(0.04, 0.03, 0.025), Color(0.16, 0.09, 0.05)], "light": Color(1.0, 0.45, 0.18), "energy": 1.6,
		"covers": [Color(0.12, 0.08, 0.06), Color(0.2, 0.1, 0.05), Color(0.08, 0.07, 0.06)],
		"props": ["ash", "ash", "burnt_pages", "stack", "candle", "ember"]},
	4: {"wood": [Color(0.12, 0.03, 0.12), Color(0.32, 0.1, 0.3)], "light": Color(1.0, 0.82, 0.55), "energy": 1.5,
		"covers": [Color(0.35, 0.08, 0.3), Color(0.55, 0.42, 0.15), Color(0.15, 0.05, 0.2)],
		"props": ["candle", "candle", "inkwell", "stack", "goblet", "pages"]},
}
const BRASS := Color(0.78, 0.58, 0.25)


## Builds the desk under `book` (local AABB in `parent` space): `top_y` is the desk surface.
static func build(parent: Node3D, wing: int, book: AABB, finale: bool) -> Node3D:
	var look: Dictionary = LOOKS.get(clampi(wing, 1, 4), LOOKS[1])
	var root := Node3D.new()
	root.name = "Desk"
	parent.add_child(root)
	var top_y := book.position.y
	var rng := RandomNumberGenerator.new()
	rng.seed = 4241 + wing * 131 + (7 if finale else 0)
	# Desk top: a wide slab with stretched noise as wood grain.
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(26, 0.4, 16)
	slab.mesh = bm
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = _grain(look["wood"][0], look["wood"][1], wing)
	wm.uv1_scale = Vector3(2.0, 1.0, 1.0)
	wm.roughness = 0.55 if wing != 4 else 0.95
	wm.metallic_specular = 0.35
	if finale:
		wm.albedo_color = Color(0.35, 0.35, 0.35)
	slab.material_override = wm
	slab.position = Vector3(book.get_center().x, top_y - 0.2, book.get_center().z - 2.0)
	root.add_child(slab)
	# Props in a ring of spots outside the book, mostly behind it (top of the screen) and at the sides.
	var half := book.size / 2.0
	var c := book.get_center()
	var spots: Array[Vector3] = []
	for k in 9:
		var a := lerpf(-PI * 0.95, -PI * 0.05, k / 8.0)  # behind the book: -z half circle
		spots.append(Vector3(c.x + cos(a) * (half.x + 0.9), top_y, c.z + sin(a) * (half.z + 0.8)))
	for side: float in [-1.0, 1.0]:
		spots.append(Vector3(c.x + side * (half.x + 0.9), top_y, c.z + 0.6))
	var props: Array = look["props"]
	for i in props.size():
		var at: Vector3 = spots[(i * 5 + wing) % spots.size()]
		at += Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		var n := _prop(String(props[i]), look, rng)
		if n == null:
			continue
		n.position = at
		n.rotation.y = rng.randf() * TAU
		root.add_child(n)
	Models.set_shadows(root, true)
	return root


## Wood grain: noise squeezed along one axis through the wing's two wood colours.
static func _grain(dark: Color, light: Color, seed_v: int) -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_v * 17
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 12.0
	# A wide, very short texture: stretched over the slab it reads as long grain lines.
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 24
	t.seamless = true
	t.normalize = true
	t.noise = noise
	t.color_ramp = Gradient.new()
	t.color_ramp.set_color(0, dark)
	t.color_ramp.set_color(1, light)
	return t


static func _mat(c: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _mesh(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi


static func _cyl(r: float, h: float, top: float = -1.0) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if top < 0.0 else top
	m.height = h
	m.radial_segments = 16
	return m


static func _prop(kind: String, look: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var covers: Array = look["covers"]
	match kind:
		"candle", "ember":
			var h := rng.randf_range(0.35, 0.7) if kind == "candle" else 0.12
			n.add_child(_mesh(_cyl(0.18, 0.06), _mat(BRASS, 0.35, 0.8), Vector3(0, 0.03, 0)))
			n.add_child(_mesh(_cyl(0.07, h), _mat(Color(0.92, 0.86, 0.72), 0.8), Vector3(0, 0.06 + h / 2.0, 0)))
			var flame := _mesh(SphereMesh.new(), Models.emissive(look["light"], 3.0), Vector3(0, 0.1 + h, 0))
			flame.scale = Vector3(0.05, 0.11, 0.05)
			n.add_child(flame)
			var l := FX.flicker_light(look["light"], float(look["energy"]) * 0.5, 3.5)
			l.position = Vector3(0, 0.3 + h, 0)
			l.shadow_enabled = false
			n.add_child(l)
		"inkwell":
			n.add_child(_mesh(_cyl(0.16, 0.2, 0.11), _mat(Color(0.05, 0.06, 0.1), 0.1, 0.2), Vector3(0, 0.1, 0)))
			n.add_child(_mesh(_cyl(0.07, 0.05), _mat(BRASS, 0.3, 0.8), Vector3(0, 0.22, 0)))
			var quill := _mesh(SphereMesh.new(), _mat(Color(0.9, 0.88, 0.82), 0.9), Vector3(0.12, 0.45, 0))
			quill.scale = Vector3(0.05, 0.38, 0.012)
			quill.rotation = Vector3(0, 0, -0.45)
			n.add_child(quill)
		"stack":
			var y := 0.0
			for i in rng.randi_range(2, 4):
				var th := rng.randf_range(0.1, 0.18)
				var sz := Vector3(rng.randf_range(0.7, 1.0), th, rng.randf_range(0.5, 0.7))
				var bk := BoxMesh.new()
				bk.size = sz
				var b := _mesh(bk, _mat(covers[rng.randi() % covers.size()], 0.75), Vector3(0, y + th / 2.0, 0))
				b.rotation.y = rng.randf_range(-0.3, 0.3)
				var pg := BoxMesh.new()
				pg.size = sz * Vector3(0.96, 0.8, 0.96) + Vector3(0, 0, 0.02)
				b.add_child(_mesh(pg, _mat(Models.PAPER, 0.95), Vector3(0.03, 0, 0)))
				n.add_child(b)
				y += th
		"catalog":
			var bx := BoxMesh.new()
			bx.size = Vector3(0.6, 0.35, 0.8)
			n.add_child(_mesh(bx, _mat(covers[1], 0.7), Vector3(0, 0.175, 0)))
			for i in 3:
				var card := BoxMesh.new()
				card.size = Vector3(0.5, 0.18, 0.01)
				n.add_child(_mesh(card, _mat(Models.PAPER, 0.95), Vector3(0, 0.4, -0.25 + i * 0.25)))
		"scroll":
			var s := _mesh(_cyl(0.08, 0.8), _mat(Models.PAPER.darkened(0.1), 0.9), Vector3(0, 0.08, 0))
			s.rotation.z = PI / 2.0
			n.add_child(s)
		"pages", "burnt_pages":
			var pm := PlaneMesh.new()
			pm.size = Vector2(0.55, 0.75)
			var m := _mat(Models.PAPER if kind == "pages" else Color(0.16, 0.12, 0.09), 0.95)
			m.albedo_texture = Models.paper_texture()
			for i in 3:
				var p := _mesh(pm, m, Vector3(rng.randf_range(-0.3, 0.3), 0.005 + i * 0.004, rng.randf_range(-0.3, 0.3)))
				p.rotation.y = rng.randf() * TAU
				n.add_child(p)
		"ash":
			var a := _mesh(SphereMesh.new(), _mat(Color(0.2, 0.19, 0.18), 1.0), Vector3(0, 0.02, 0))
			a.scale = Vector3(0.45, 0.06, 0.35)
			n.add_child(a)
		"goblet":
			n.add_child(_mesh(_cyl(0.13, 0.03), _mat(BRASS, 0.25, 0.9), Vector3(0, 0.015, 0)))
			n.add_child(_mesh(_cyl(0.025, 0.25), _mat(BRASS, 0.25, 0.9), Vector3(0, 0.15, 0)))
			n.add_child(_mesh(_cyl(0.06, 0.2, 0.14), _mat(BRASS, 0.25, 0.9), Vector3(0, 0.36, 0)))
		_:
			return null
	return n
