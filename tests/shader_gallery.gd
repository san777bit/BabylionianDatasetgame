extends Node3D
## Style shader gallery: each variant on a sphere and on the pawn, saved to .shots/shaders.png.
## Run: godot --path . res://tests/shader_gallery.tscn

const FACETS := preload("res://src/view3d/shaders/facets.gdshader")
const TOON := preload("res://src/view3d/shaders/toon.gdshader")
const OUTLINE := preload("res://src/view3d/shaders/outline.gdshader")

## [title, shader, params, outline]
var variants := [
	["Грани: серебро", FACETS, {"albedo": Color(0.86, 0.84, 0.8), "scale": 4.0}, false],
	["Грани: бронза", FACETS, {"albedo": Color(0.85, 0.55, 0.25), "scale": 6.0, "tilt": 0.4, "roughness": 0.35}, false],
	["Мягкий мульт", TOON, {"mode": 0, "albedo": Color(0.15, 0.45, 0.95), "shadow_tint": Color(0.1, 0.08, 0.35)}, false],
	["Мягкий узор", TOON, {"mode": 1, "albedo": Color(0.2, 0.85, 0.9), "shadow_tint": Color(0.3, 0.1, 0.55), "softness": 0.04, "rim": 0.0}, true],
	["Мазки краски", TOON, {"mode": 2, "albedo": Color(0.3, 0.75, 0.5), "shadow_tint": Color(0.3, 0.35, 0.6), "softness": 0.06, "pattern_amount": 0.7, "pattern_scale": 3.0, "rim": 0.2}, false],
	["Тушь, штрих", TOON, {"mode": 3, "albedo": Color(0.8, 0.7, 0.55), "hatch_density": 90.0}, false],
	["Мульт + контур", TOON, {"mode": 0, "albedo": Color(0.9, 0.3, 0.25), "shadow_tint": Color(0.4, 0.12, 0.25), "softness": 0.02, "rim": 0.0}, true],
]


func _ready() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24, 0.23, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.ambient_light_energy = 0.2
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -70, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var n := variants.size()
	for i in n:
		var v: Array = variants[i]
		var x := (i - (n - 1) / 2.0) * 1.35
		var mat := _material(v)
		var sphere := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 48
		sm.rings = 24
		sphere.mesh = sm
		sphere.material_override = mat
		sphere.position = Vector3(x, 1.25, 0)
		add_child(sphere)
		var pawn := Models.piece("pawn")
		if pawn != null:
			add_child(pawn)
			pawn.position = Vector3(x, -0.6, 0)
			pawn.scale = Vector3.ONE * 0.75
			for mi in Models.meshes(pawn):
				mi.material_override = mat
		var l := Label3D.new()
		l.text = String(v[0])
		l.font_size = 40
		l.pixel_size = 0.004
		l.position = Vector3(x, 1.95, 0)
		l.modulate = Color(0.95, 0.92, 0.85)
		add_child(l)
	var cam := Camera3D.new()
	cam.fov = 38
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.6, 8.3), Vector3(0, 0.45, 0))
	for k in 8:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.shots"))
	img.save_png(ProjectSettings.globalize_path("res://.shots/shaders.png"))
	print("saved .shots/shaders.png")
	get_tree().quit()


func _material(v: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = v[1]
	var params: Dictionary = v[2]
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	if bool(v[3]):
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("width", 0.025)
		m.next_pass = o
	return m
