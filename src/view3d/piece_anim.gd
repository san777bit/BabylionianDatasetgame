class_name PieceAnim
extends Node3D
## A chess piece model with procedural animation: idle breathing and sway, boss part motion
## (orbiting books, swinging chains, fluttering scroll, turning wreath), hops, lunges,
## flinches, toppling and celebrations.

var model: Node3D
var glow_mat: ShaderMaterial
var idle_amp := 0.03
var _t := 0.0
var _parts: Array = []  # [node, base_transform, kind]
var _hop_y := 0.0
var _phase := randf() * TAU
var alive := true


func setup(m: Node3D, glow_color: Color = Color(0, 0, 0, 0), glow_strength: float = 0.8) -> PieceAnim:
	model = m
	add_child(m)
	if glow_color.a > 0.0:
		glow_mat = Models.glow(m, glow_color, glow_strength)
	_collect_parts(m)
	return self


func _collect_parts(n: Node) -> void:
	for c in n.get_children():
		if c is Node3D:
			var nm := String(c.name)
			var kind := ""
			if nm == "Rook_Books_Orbit":
				kind = "orbit"
			elif nm.begins_with("Knight_Chains"):
				kind = "chain"
			elif nm == "Queen_Scroll_Sheet" or nm == "Queen_Scroll_Rolls":
				kind = "scroll"
			elif nm == "Bishop_Wreath":
				kind = "wreath"
			elif nm == "Bishop_Toga_Drape" or nm == "Queen_Blindfold":
				kind = "cloth"
			if kind != "":
				_parts.append([c, (c as Node3D).transform, kind])
		_collect_parts(c)


func _process(delta: float) -> void:
	_t += delta
	if model == null:
		return
	if alive:
		model.position.y = _hop_y + sin(_t * 2.1 + _phase) * idle_amp
		model.rotation.y = sin(_t * 0.7 + _phase) * 0.06
	for p: Array in _parts:
		var node: Node3D = p[0]
		var base: Transform3D = p[1]
		match String(p[2]):
			"orbit":
				node.transform = base.rotated_local(Vector3.UP, _t * 0.9)
				node.position = base.origin + Vector3(0, sin(_t * 1.3) * 0.05, 0)
			"chain":
				node.transform = base.rotated_local(Vector3.FORWARD, sin(_t * 1.8 + _phase) * 0.09)
			"scroll":
				node.transform = base.rotated_local(Vector3.RIGHT, sin(_t * 3.1) * 0.05)
			"wreath":
				node.transform = base.rotated_local(Vector3.UP, sin(_t * 0.8) * 0.25)
				node.position = base.origin + Vector3(0, 0.03 + sin(_t * 1.6) * 0.03, 0)
			"cloth":
				node.transform = base.rotated_local(Vector3.RIGHT, sin(_t * 1.4 + 1.0) * 0.03)


func _tween() -> Tween:
	return create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Hop along world points, one arc per hall.
## Emitted on every landing of hop_path, so each cell of a multi-cell move can make a sound.
signal landed

func hop_path(points: Array, step_time: float = 0.28) -> Tween:
	var tw := create_tween()
	var from := position
	for p: Vector3 in points:
		var a := from
		var b := p
		tw.tween_method(func(t: float) -> void:
			position = a.lerp(b, t)
			_hop_y = sin(t * PI) * 0.9
			if model != null:
				var squash := 1.0 + sin(t * PI) * 0.08
				model.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)), 0.0, 1.0, step_time)
		tw.tween_callback(_land)
		from = p
	return tw


func _land() -> void:
	_hop_y = 0.0
	landed.emit()
	if model != null:
		model.scale = Vector3(1.15, 0.85, 1.15)
		create_tween().tween_property(model, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func face(target: Vector3) -> void:
	var d := target - global_position
	d.y = 0
	if d.length() > 0.01:
		rotation.y = atan2(d.x, d.z)


func lunge(toward: Vector3, dist: float = 0.9) -> Tween:
	var start := position
	var dir := (toward - global_position)
	dir.y = 0
	dir = dir.normalized()
	var tw := _tween()
	tw.tween_property(self, "position", start - dir * 0.2, 0.12)
	tw.tween_property(self, "position", start + dir * dist, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position", start, 0.3)
	return tw


func flinch(from: Vector3, strength: float = 1.0) -> Tween:
	var start := position
	var dir := (global_position - from)
	dir.y = 0
	dir = dir.normalized()
	flash(Color(1, 0.35, 0.3), 1.5 * strength)
	var tw := _tween()
	tw.tween_property(self, "position", start + dir * 0.35 * strength, 0.08)
	for i in 3:
		tw.tween_property(self, "position", start + dir * 0.1 * strength + Vector3(randf_range(-0.06, 0.06), 0, randf_range(-0.06, 0.06)), 0.04)
	tw.tween_property(self, "position", start, 0.18)
	return tw


func wobble(times: int = 3) -> Tween:
	var tw := _tween()
	for i in times:
		tw.tween_property(self, "rotation:z", 0.18, 0.09)
		tw.tween_property(self, "rotation:z", -0.18, 0.09)
	tw.tween_property(self, "rotation:z", 0.0, 0.09)
	return tw


func topple(away_from: Vector3) -> Tween:
	alive = false
	var d := global_position - away_from
	var tw := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var axis_rot := Vector3(0.0, 0.0, -PI / 2.1 if d.x >= 0 else PI / 2.1)
	tw.tween_property(model, "rotation", axis_rot, 0.7)
	tw.parallel().tween_property(model, "position:y", 0.3, 0.7)
	return tw


func celebrate() -> Tween:
	var tw := _tween()
	for i in 2:
		tw.tween_property(self, "position:y", position.y + 0.6, 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "position:y", position.y, 0.18).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "rotation:y", rotation.y + TAU, 0.72)
	return tw


func spawn_in(delay: float = 0.0) -> Tween:
	scale = Vector3.ONE * 0.01
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tw


## Tilts the model towards (+) or away from (-) the opponent around its base, then settles.
## Pieces never leave their spot: everything in the debate reads as a speaker at a lectern.
func lean(angle: float, out_time: float = 0.12, hold: float = 0.0, back_time: float = 0.35) -> Tween:
	if model == null:
		return null
	var tw := create_tween()
	tw.tween_property(model, "rotation:x", angle, out_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if hold > 0.0:
		tw.tween_interval(hold)
	tw.tween_property(model, "rotation:x", 0.0, back_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tw


## Hit: a short lean back, stronger for bigger hits, and a dark pulse instead of a red glow.
func recoil(strength: float = 1.0) -> Tween:
	flash(Color(0.1, 0.06, 0.05), 0.9 * strength)
	return lean(-0.16 * clampf(strength, 0.5, 1.6), 0.08, 0.0, 0.45)


## A speaker's nod: forward and back (casting a line of ink, agreeing, winning).
func nod(amount: float = 0.12) -> Tween:
	return lean(amount, 0.14, 0.05, 0.3)


## Dazed: a slow small sway left and right (Stupor).
func daze() -> Tween:
	if model == null:
		return null
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in 2:
		tw.tween_property(model, "rotation:z", 0.07, 0.3)
		tw.tween_property(model, "rotation:z", -0.07, 0.3)
	tw.tween_property(model, "rotation:z", 0.0, 0.25)
	return tw


func flash(c: Color, amount: float = 2.0) -> void:
	if glow_mat == null:
		glow_mat = Models.glow(model, c, 0.0)
	var base: Color = glow_mat.get_shader_parameter("glow_color")
	glow_mat.set_shader_parameter("glow_color", c)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: glow_mat.set_shader_parameter("flash", v), amount, 0.0, 0.45)
	tw.tween_callback(func() -> void: glow_mat.set_shader_parameter("glow_color", base))
