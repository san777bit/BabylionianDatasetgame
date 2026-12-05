class_name Portrait
extends Control
## Dialog portrait: res://assets/portraits/{id}_{expr}.png, falling back to {id}_neutral.png,
## then to _missing.png, then to a drawn placeholder (a weathervane for the Flyuger, a pawn
## silhouette for everyone else) until the artists' files arrive.

const DIR := "res://assets/portraits/"
const NAMES := {"flyuger": "Флюгер", "hero_pawn": "Пешка"}
## Close faces stand in for each other when one is not drawn (the hero's and the Rook's "worried"
## are drawn as thinking).
const EXPR_ALT := {"thinking": "worried", "worried": "thinking"}

var id: String = ""
var expr: String = "neutral"
var flip: bool = false
var _tex: Texture2D
var _t := 0.0


static func texture_for(pid: String, e: String) -> Texture2D:
	var names: Array[String] = ["%s_%s.png" % [pid, e]]
	if EXPR_ALT.has(e):
		names.append("%s_%s.png" % [pid, EXPR_ALT[e]])
	names.append("%s_neutral.png" % pid)
	# The hero is the same person in every piece form: hero_rook etc. fall back to hero_pawn.
	if pid.begins_with("hero_") and pid != "hero_pawn":
		names.append_array(["hero_pawn_%s.png" % e, "hero_pawn_neutral.png"])
	names.append("_missing.png")
	for f: String in names:
		if ResourceLoader.exists(DIR + f):
			return load(DIR + f) as Texture2D
	return null


func _ready() -> void:
	clip_contents = true


func set_face(pid: String, e: String = "neutral") -> void:
	id = pid
	expr = e
	_tex = texture_for(pid, e)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _tex == null:
		queue_redraw()


func _draw() -> void:
	if _tex != null:
		var ts := _tex.get_size()
		var k := minf(size.x / ts.x, size.y / ts.y)
		var dsz := ts * k
		var r := Rect2(Vector2((size.x - dsz.x) / 2.0, size.y - dsz.y), dsz)
		if flip:
			draw_set_transform(Vector2(size.x, 0), 0, Vector2(-1, 1))
		draw_texture_rect(_tex, r, false)
		return
	if id == "flyuger":
		_draw_flyuger()
	else:
		_draw_pawn()


## Placeholder weathervane: pole, a rooster-arrow that swings with the "wind" and the mood.
func _draw_flyuger() -> void:
	# Drawn in a 300x420 design frame; the dial (y 30..330) is fitted to the control, the pole may be clipped.
	var k := minf(size.x / 300.0, size.y / 330.0)
	draw_set_transform(Vector2((size.x - 300.0 * k) / 2.0, -30.0 * k), 0, Vector2(k, k))
	var sz := Vector2(300, 420)
	var c := Vector2(sz.x * 0.5, sz.y * 0.42)
	var brass := Color(0.84, 0.66, 0.32)
	var dark := Color(0.35, 0.25, 0.14)
	draw_circle(c, sz.x * 0.42, Color(0.18, 0.14, 0.1, 0.85))
	draw_arc(c, sz.x * 0.42, 0, TAU, 48, LibraryTheme.BRASS_DIM, 2.0)
	draw_line(Vector2(c.x, c.y - 10), Vector2(c.x, sz.y), dark, 6.0)
	for i in 4:
		var a := i * PI / 2.0
		var d := Vector2(cos(a), sin(a)) * sz.x * 0.3
		draw_line(c + Vector2(0, 30), c + Vector2(0, 30) + d * Vector2(1, 0.35), dark, 2.0)
	var swing := sin(_t * 1.3) * 0.25
	match expr:
		"worried":
			swing = sin(_t * 7.0) * 0.35
		"amused":
			swing = sin(_t * 2.5) * 0.5
	var rot := Transform2D(swing, c)
	var arrow := PackedVector2Array([Vector2(-70, 6), Vector2(40, 6), Vector2(40, 18), Vector2(78, 0),
		Vector2(40, -18), Vector2(40, -6), Vector2(-70, -6), Vector2(-88, -24), Vector2(-80, 0), Vector2(-88, 24)])
	draw_colored_polygon(rot * arrow, brass)
	# Rooster on top of the arrow.
	var body := PackedVector2Array([Vector2(-34, -6), Vector2(20, -6), Vector2(30, -34), Vector2(18, -52),
		Vector2(6, -40), Vector2(-10, -46), Vector2(-40, -30)])
	draw_colored_polygon(rot * body, brass.lightened(0.15))
	draw_circle(rot * Vector2(18, -40), 3.5, dark)
	draw_circle(c, 7, dark)
	draw_set_transform(Vector2.ZERO)


func _draw_pawn() -> void:
	var w := size.x
	# Placeholder until the art arrives: light for the hero, dark for enemies and events.
	var col := Color(0.55, 0.5, 0.42, 0.9) if id.begins_with("hero_") else Color(0.2, 0.15, 0.12, 0.85)
	draw_circle(Vector2(w * 0.5, size.y * 0.3), w * 0.16, col)
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.38, size.y * 0.42), Vector2(w * 0.62, size.y * 0.42),
		Vector2(w * 0.78, size.y), Vector2(w * 0.22, size.y)]), col)

