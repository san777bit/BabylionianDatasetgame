class_name FX
extends RefCounted
## Small 3D effects built in code: particles, flickering lamps, floating text, scattering letters.

static func _quad(size: float, c: Color, energy: float = 2.0) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy, c.a)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q


static func _fade_ramp(c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(c, 0.0))
	g.set_color(1, Color(c, 0.0))
	g.add_point(0.2, c)
	g.add_point(0.7, Color(c, c.a * 0.6))
	return g


## Slowly drifting dust in the lamp light.
static func dust(extents: Vector3, amount: int = 80) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.mesh = _quad(0.04, Color(1.0, 0.9, 0.7), 1.2)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3(0.3, 1, 0)
	p.spread = 180
	p.gravity = Vector3(0, 0.02, 0)
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.12
	p.color_ramp = _fade_ramp(Color(1, 0.9, 0.7, 0.7))
	return p


static func embers(radius: float = 1.6) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 28
	p.lifetime = 2.4
	p.preprocess = 2.0
	p.mesh = _quad(0.07, Color(1.0, 0.45, 0.12), 3.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 25
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.color_ramp = _fade_ramp(Color(1, 0.5, 0.15))
	return p


static func sparkles(c: Color, radius: float = 1.0, amount: int = 18) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.8
	p.preprocess = 1.8
	p.mesh = _quad(0.06, c, 3.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 60
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.3
	p.color_ramp = _fade_ramp(c)
	return p


## One-shot burst that frees itself.
static func burst(parent: Node, pos: Vector3, c: Color, amount: int = 40, speed: float = 3.0, size: float = 0.08) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.9
	p.mesh = _quad(size, c, 3.0)
	p.direction = Vector3.UP
	p.spread = 180
	p.gravity = Vector3(0, -3.0, 0)
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.color_ramp = _fade_ramp(c)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Dust ring when a piece lands.
static func puff(parent: Node, pos: Vector3) -> void:
	var p := burst(parent, pos + Vector3(0, 0.1, 0), Color(0.75, 0.65, 0.5, 0.8), 16, 1.2, 0.12)
	p.direction = Vector3(1, 0.15, 0)
	p.spread = 180
	p.gravity = Vector3(0, 0.3, 0)


## Text that rises and fades (damage numbers, "+3").
static func float_text(parent: Node, pos: Vector3, text: String, c: Color, size: int = 64) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 12
	l.modulate = c
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006
	parent.add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.4
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y + 1.2, 1.3).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)


## Nonsense: the line breaks into letters that scatter and fall.
static func scatter_letters(parent: Node, pos: Vector3, text: String, c: Color) -> void:
	var chars := text.substr(0, 18)
	for i in chars.length():
		var ch := chars[i]
		if ch == " ":
			continue
		var l := Label3D.new()
		l.text = ch
		l.font_size = 48
		l.outline_size = 8
		l.modulate = c
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.pixel_size = 0.006
		parent.add_child(l)
		l.global_position = pos + Vector3((i - chars.length() / 2.0) * 0.16, 0, 0)
		var target := l.position + Vector3(randf_range(-1.5, 1.5), randf_range(-1.6, -0.6), randf_range(-0.8, 0.8))
		var tw := l.create_tween().set_parallel()
		tw.tween_property(l, "position", target, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.25 + i * 0.02)
		tw.tween_property(l, "rotation:z", randf_range(-3.0, 3.0), 1.1).set_delay(0.25)
		tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.9)
		tw.chain().tween_callback(l.queue_free)


static func flicker_light(c: Color, energy: float, light_range: float) -> FlickerLight:
	var l := FlickerLight.new()
	l.light_color = c
	l.base_energy = energy
	l.omni_range = light_range
	l.light_energy = energy
	return l


static var _ink_post: ShaderMaterial


## Shared ink post-process (hatching in shade + contour) for a 3D view container.
## The player can turn it off in Settings; the view joins a group so the switch applies live.
static func ink_post(view: SubViewportContainer) -> void:
	view.add_to_group(&"ink_post")
	apply_ink(view)


static func apply_ink(view: CanvasItem) -> void:
	if _ink_post == null:
		_ink_post = ShaderMaterial.new()
		_ink_post.shader = load("res://src/view3d/shaders/ink_post.gdshader")
	var tree := Engine.get_main_loop() as SceneTree
	var st: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	view.material = _ink_post if st == null or bool(st.get("ink")) else null


## Renders the container's SubViewport at the window's real pixel size. The project stretches
## canvas items from a 1280x720 layout, so a stretched SubViewport would be 1280x720 and get
## upscaled (blurry, soft ink lines) on bigger windows. The container still draws it into its
## own rect; code that maps container points to viewport pixels must scale by vp.size / size.
## 3D views render at most at 1.5x the 1280x720 layout (1920x1080 full screen): above that
## (1440p, 4K) the pixel cost grows a lot and the ink lines gain little.
const MAX_RENDER_SCALE := 1.5


static func capped_scale(k: Vector2) -> Vector2:
	return k.min(Vector2(MAX_RENDER_SCALE, MAX_RENDER_SCALE))


static func native_res(view: SubViewportContainer, vp: SubViewport) -> void:
	var fit := func() -> void:
		if not is_instance_valid(view) or not view.is_inside_tree() or view.size.x < 1.0:
			return
		var k := capped_scale(view.get_global_transform_with_canvas().get_scale())
		vp.size = Vector2i((view.size * k).round()).max(Vector2i.ONE)
	# Deferred: the container resizes its viewport to the layout size first.
	view.resized.connect(func() -> void: fit.call_deferred())
	view.tree_entered.connect(func() -> void:
		view.get_tree().root.size_changed.connect(func() -> void: fit.call_deferred())
		fit.call_deferred(), CONNECT_ONE_SHOT)
	if view.is_inside_tree():
		view.get_tree().root.size_changed.connect(func() -> void: fit.call_deferred())
		fit.call_deferred()
