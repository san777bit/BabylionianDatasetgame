class_name Backdrop3D
extends SubViewportContainer
## Slowly orbiting 3D still life for menus: a hall of the Library with pieces standing in it.

var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var pieces: Array[PieceAnim] = []
var _t := 0.0
var _radius := 5.0
var _height := 5.2
## The camera orbits `focus` (looks at it from `_radius` away, `_height` up); `frame` moves it.
var focus := Vector3(0, 0.9, 0)
var orbit_speed := 0.08
var lamp: FlickerLight
var _frame_tw: Tween


## `entries`: [{piece: String, pos: Vector3, glow: Color, enemy: String}]
func setup(wing: int, hall_type: String, entries: Array, dark: bool = false) -> void:
	stretch = true
	FX.ink_post(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	env.background_color = Color(0.03, 0.025, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.33)
	env.ambient_light_energy = 0.15 if dark else 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.04, 0.03)
	env.fog_density = 0.04
	we.environment = env
	world.add_child(we)
	for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var h := Models.hall(wing, hall_type if c == Vector2i.ZERO else "shelf")
		if h != null:
			h.position = Models.cell_pos(c)
			world.add_child(h)
	lamp = FX.flicker_light(Color(1.0, 0.8, 0.55), 2.2 if not dark else 1.0, 8.0)
	lamp.position = Vector3(0, 2.4, 0.8)
	lamp.shadow_enabled = true
	world.add_child(lamp)
	world.add_child(FX.dust(Vector3(5, 2, 5), 70))
	for e: Dictionary in entries:
		var m: Node3D = Models.enemy(String(e["enemy"])) if e.has("enemy") else Models.piece(String(e.get("piece", "pawn")))
		if m == null:
			continue
		var a := PieceAnim.new().setup(m, e.get("glow", Color(0, 0, 0, 0)), 1.0)
		world.add_child(a)
		a.position = e.get("pos", Vector3.ZERO)
		a.rotation.y = randf() * TAU
		Models.set_shadows(a, true)
		pieces.append(a)
	camera = Camera3D.new()
	camera.fov = 42
	world.add_child(camera)


func _process(delta: float) -> void:
	_t += delta
	if camera == null:
		return
	var a := _t * orbit_speed
	camera.position = Vector3(focus.x, 0, focus.z) + Vector3(cos(a) * _radius, _height + sin(_t * 0.3) * 0.2, sin(a) * _radius)
	camera.look_at(focus)


## Glides the camera to orbit `target` at `radius` / `height` over `dur` seconds.
func frame(target: Vector3, radius: float, height: float, dur: float = 1.6) -> void:
	if _frame_tw != null and _frame_tw.is_valid():
		_frame_tw.kill()
	_frame_tw = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_frame_tw.tween_property(self, "focus", target, dur)
	_frame_tw.tween_property(self, "_radius", radius, dur)
	_frame_tw.tween_property(self, "_height", height, dur)


## Lamp to `energy` / `color` over `dur` seconds (the flicker keeps going around it).
func set_light(energy: float, color: Color, dur: float = 1.5) -> void:
	if lamp == null:
		return
	var tw := create_tween().set_parallel()
	tw.tween_property(lamp, "base_energy", energy, dur)
	tw.tween_property(lamp, "light_color", color, dur)
