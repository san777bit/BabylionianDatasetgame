class_name MenuStage
extends Control
## Small 3D still life for the main menu: the MainMenuHolder stand from Blender
## (assets/models/menu/main_menu_holder.glb) with the pawn on it, slowly turning.
## Transparent background, so it sits right on the book's page.

const HOLDER := "res://assets/models/menu/main_menu_holder.glb"
const TURN_SPEED := 0.18
const PAWN_SCALE := 1.6

var viewport: SubViewport
var stage: Node3D
var camera: Camera3D
var _view: TextureRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The viewport renders at the window's real pixel size of this rect and a TextureRect draws
	# it into the rect (a SubViewportContainer would draw the bigger texture unscaled).
	viewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	_view = TextureRect.new()
	_view.texture = viewport.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_view)
	resized.connect(_fit)
	get_tree().root.size_changed.connect(_fit)
	_fit.call_deferred()
	var world := Node3D.new()
	viewport.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.75, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, 35, 0)
	world.add_child(sun)
	stage = Node3D.new()
	world.add_child(stage)
	var top := 0.0
	var radius := 2.5
	var holder := Models.instance(HOLDER)
	if holder != null:
		stage.add_child(holder)
		# Centre the stand on the origin, top face at its AABB top.
		var box := _aabb(holder)
		holder.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
		top = box.size.y
		radius = maxf(box.size.x, box.size.z) / 2.0
		Models.set_shadows(holder, true)
	var pawn := Models.piece("pawn")
	if pawn != null:
		var a := PieceAnim.new().setup(pawn, Color(0.95, 0.9, 0.8, 1), 1.0)
		stage.add_child(a)
		a.position = Vector3(0, top, 0)
		a.scale = Vector3.ONE * PAWN_SCALE  # a showpiece: at hall scale the pawn gets lost on the stand
		Models.set_shadows(a, true)
	camera = Camera3D.new()
	camera.fov = 30
	world.add_child(camera)
	var d := radius * 2.5
	camera.position = Vector3(0, d * 0.5, d)
	camera.look_at(Vector3(0, top + 0.25, 0))


func _fit() -> void:
	if not is_inside_tree() or size.x < 1.0:
		return
	var k := FX.capped_scale(get_global_transform_with_canvas().get_scale())
	viewport.size = Vector2i((size * k).round()).max(Vector2i.ONE)


func _process(delta: float) -> void:
	if stage != null:
		stage.rotation.y += delta * TURN_SPEED


## Combined AABB of every mesh under `n`, in `n`'s space.
static func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var t := n.global_transform.affine_inverse() * mi.global_transform if n.is_inside_tree() else _rel(n, mi)
		var b := t * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
