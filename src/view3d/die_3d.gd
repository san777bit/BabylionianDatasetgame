class_name Die3D
extends Node3D
## The Roman d20 from Blender (assets/models/dice/d20_roman.glb). roll() throws it along a
## bouncing arc and lands it with the given number on the top face, numeral reading upright
## for a camera in front (+Z). No physics: a position curve plus a spin that unwinds onto the
## target orientation. Face table: assets/models/dice/d20_roman_faces.json.

signal landed(value: int)

const MODEL := "res://assets/models/dice/d20_roman.glb"
const FACES := "res://assets/models/dice/d20_roman_faces.json"
const DURATION := 0.8

static var _faces: Dictionary = {}
static var _inradius := 0.2543

var value := 0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _t := -1.0
var _dur := DURATION
var _height := 1.0
var _axis := Vector3.RIGHT
var _spin := 0.0
var _target := Quaternion.IDENTITY
var _bounced := 0


func _init(die_scale: float = 0.75) -> void:
	var m := Models.instance(MODEL)
	if m == null:
		m = MeshInstance3D.new()
		(m as MeshInstance3D).mesh = SphereMesh.new()
	# Exported at its Blender spot: bring the mesh back to the die's own centre.
	for mi in Models.meshes(m):
		mi.transform = Transform3D.IDENTITY
	add_child(m)
	scale = Vector3.ONE * die_scale
	Models.set_shadows(self, true)
	visible = false


static func faces() -> Dictionary:
	if _faces.is_empty() and FileAccess.file_exists(FACES):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FACES))
		if d is Dictionary:
			_inradius = float(d.get("inradius", _inradius))
			for k: String in d["faces"]:
				var f: Dictionary = d["faces"][k]
				_faces[int(k)] = [_vec(f["normal"]), _vec(f["up"])]
	return _faces


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])).normalized()


## Orientation (mesh -> world) that puts face `n` on top, its numeral upright for a viewer at +Z.
static func face_up_basis(n: int, yaw: float = 0.0) -> Basis:
	var f: Array = faces().get(n, [Vector3.UP, Vector3.FORWARD])
	var a: Vector3 = f[0]
	var b: Vector3 = (f[1] - a * f[1].dot(a)).normalized()
	var local := Basis(a, b, a.cross(b))  # columns
	var world := Basis(Vector3.UP, Vector3.FORWARD, Vector3.UP.cross(Vector3.FORWARD))
	return (Basis(Vector3.UP, yaw) * world * local.transposed()).orthonormalized()


## The number whose face points most upward in the current orientation (for tests).
func top_value() -> int:
	var best := 0
	var best_d := -2.0
	for n: int in faces():
		var d := (global_transform.basis.orthonormalized() * (faces()[n][0] as Vector3)).dot(Vector3.UP)
		if d > best_d:
			best_d = d
			best = n
	return best


func rest_height() -> float:
	return _inradius * scale.y


## Throws from `from` (any height) to rest on the floor point `to`.
func roll(n: int, from: Vector3, to: Vector3, dur: float = DURATION) -> void:
	value = clampi(n, 1, 20)
	# Looked up by path: test scripts run with -s compile this file before autoloads exist.
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play("die", randf_range(0.95, 1.05) * DURATION / maxf(0.3, dur))
	_from = from
	_to = to + Vector3(0, rest_height(), 0)
	_height = maxf(0.2, from.y - _to.y)
	_dur = dur
	_t = 0.0
	_bounced = 0
	var travel := (_to - _from) * Vector3(1, 0, 1)
	_axis = Vector3.UP.cross(travel.normalized()) if travel.length() > 0.01 else Vector3.RIGHT
	_spin = TAU * randf_range(2.2, 3.2)
	_target = Quaternion(face_up_basis(value, randf_range(-0.35, 0.35)))
	visible = true
	_apply(0.0)


func rolling() -> bool:
	return _t >= 0.0


func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta / _dur
	if _t >= 1.0:
		_t = -1.0
		_apply(1.0)
		landed.emit(value)
		return
	_apply(_t)


func _apply(t: float) -> void:
	var ground := _from.lerp(_to, 1.0 - pow(1.0 - t, 2.0))
	# Fall from the hand until t = 0.2, then two lower hops (zeros of |cos| at 0.6 and 1.0).
	var hop := 1.0 - pow(t / 0.2, 2.0) if t < 0.2 else absf(cos(t * PI * 2.5)) * pow(1.0 - t, 1.6) * 0.6
	if t >= 0.2 and _bounced == 0:
		_bounced = 1
		if get_parent() is Node3D:
			FX.burst(get_parent(), Vector3(ground.x, _to.y - rest_height(), ground.z), Color(0.3, 0.24, 0.18), 10, 0.6, 0.04)
	position = Vector3(ground.x, _to.y + _height * hop, ground.z)
	var q := Quaternion(_axis, _spin * pow(1.0 - t, 2.0)) * _target
	quaternion = q.normalized()


## Small self-contained view (own world: page, light, camera) with the die rolling onto `n`.
## Used where there is no 3D arena, e.g. the decryption dialog.
static func make_view(n: int, view_size: Vector2) -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = view_size
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	box.add_child(vp)
	var page := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 5)
	page.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Models.PAPER
	mat.albedo_texture = Models.paper_texture()
	mat.uv1_scale = Vector3(3, 3, 1)
	mat.roughness = 0.95
	page.material_override = mat
	vp.add_child(page)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, -30, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	vp.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.08, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.47, 0.38)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30
	vp.add_child(cam)
	cam.position = Vector3(0, 1.15, 1.35)
	cam.look_at_from_position(cam.position, Vector3(0, 0.1, 0))
	var die := Die3D.new(1.0)
	vp.add_child(die)
	# Start rolling once the view is in the tree.
	die.ready.connect(func() -> void: die.roll(n, Vector3(-1.3, 0.9, -0.2), Vector3(0.0, 0, 0.0)), CONNECT_ONE_SHOT)
	return box
