extends Control
## Wing map (v4): the 3D board fills the screen. Top-left: wing and goal. Top-right: the hero.
## Bottom-left: the Flyuger with the way to the lair. Click a lit hall to walk there (no dice).

const HINT := "ЛКМ — идти в подсвеченный зал · ПКМ — двигать доску · колесо — масштаб · P — Пути · Esc — меню"

var view: Board3D
var dialog: DialogOverlay
var paths_overlay: PathsOverlay
var paths_btn: Button
var shelf: ShelfHud
var guide_label: Label
var guide_portrait: Portrait
var guide_panel: Control
var hover_card: PanelContainer
var hover_label: Label
var _prev := {}
## Looping glow on the Paths button while points wait to be spent.
var _paths_glow: Tween


func _ready() -> void:
	UI.fill_rect(self)
	Music.play_theme()
	if not Game.active:
		Game.goto(Game.SCENE_MENU)
		return
	view = Board3D.new()
	UI.fill_rect(view)
	view.cell_clicked.connect(_on_cell)
	add_child(view)
	_build_guide()
	_build_hover_card()
	var hint := UI.label(HINT, 14, Color(UI.DIM, 0.9))
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint.add_theme_constant_override("outline_size", 4)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Top centre: the bottom-right corner belongs to the Shelf.
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.offset_left = -300
	hint.offset_top = 8
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.offset_right = 300
	add_child(hint)
	shelf = ShelfHud.new()
	add_child(shelf)
	var row := UI.hbox(8)
	row.anchor_left = 1
	row.anchor_right = 1
	row.anchor_top = 1
	row.anchor_bottom = 1
	row.offset_left = -400
	row.offset_right = -16
	row.offset_top = -ShelfHud.height() - 50
	row.offset_bottom = -ShelfHud.height() - 6
	row.alignment = BoxContainer.ALIGNMENT_END
	add_child(row)
	paths_btn = UI.button("Пути (P)", _open_paths, 15)
	row.add_child(paths_btn)

	dialog = DialogOverlay.new()
	add_child(dialog)
	dialog.closed.connect(_refresh)
	dialog.die_roll.connect(func(n: int) -> void: view.roll_die(n))
	# The hint line and bottom buttons would peek out under the dialog's text box.
	dialog.visibility_changed.connect(func() -> void:
		hint.visible = not dialog.visible
		row.visible = not dialog.visible
		shelf.visible = not dialog.visible)
	paths_overlay = PathsOverlay.new()
	add_child(paths_overlay)
	paths_overlay.closed.connect(_on_paths_closed)

	Game.state_changed.connect(_refresh)
	Game.log_added.connect(_on_log)
	_refresh()
	UI.fade_in(self)
	_next_dialog.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	# Esc: closes an open overlay, otherwise saves and goes to the main menu.
	if event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE and not dialog.visible:
		if paths_overlay.visible:
			return  # it closes itself on Esc
		_on_exit()
		return
	if event.pressed and (event as InputEventKey).keycode == KEY_P and not dialog.visible and not paths_overlay.visible:
		_open_paths()
		return


func _build_guide() -> void:
	var p := UI.panel(Color(UI.PANEL, 0.88), 10, LibraryTheme.BRASS_DIM)
	UISkin.panel(p, "hud_panel", 10)
	p.anchor_top = 1
	p.anchor_bottom = 1
	p.offset_left = 16
	p.offset_top = -110
	p.offset_bottom = -16
	p.offset_right = 380
	add_child(p)
	guide_panel = p
	var h := UI.hbox(10)
	p.add_child(h)
	guide_portrait = Portrait.new()
	guide_portrait.custom_minimum_size = Vector2(76, 76)
	guide_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide_portrait.set_face("flyuger", "neutral")
	h.add_child(guide_portrait)
	guide_label = UI.label("", 16)
	guide_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(guide_label)


func _build_hover_card() -> void:
	hover_card = UI.panel(Color(0.1, 0.085, 0.07, 0.95), 8, LibraryTheme.BRASS_DIM)
	hover_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_card.visible = false
	add_child(hover_card)
	hover_label = UI.label("", 14)
	hover_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	hover_card.add_child(hover_label)


func _next_dialog() -> void:
	if not Game.queued_dialogs.is_empty() and not dialog.visible:
		dialog.show_dialog(Game.queued_dialogs.pop_front())


func _process(_delta: float) -> void:
	if view == null:
		return
	var t := view.hover_text()
	var mouse := get_local_mouse_position()
	var over_board := not dialog.visible and not paths_overlay.visible
	guide_panel.visible = not dialog.visible  # the dialog's portrait sits in that corner
	hover_card.visible = t != "" and over_board and not view.busy
	if hover_card.visible:
		hover_label.text = t
		hover_card.reset_size()
		hover_card.position = (mouse + Vector2(18, 14)).clamp(Vector2.ZERO, size - hover_card.size - Vector2(4, 4))


func _refresh() -> void:
	if not is_inside_tree() or Game.hero == null:
		return
	var h := Game.hero
	paths_btn.visible = h.paths_open
	paths_btn.text = "Пути (P)" + ("  +%d" % h.unspent() if h.unspent() > 0 else "")
	_set_paths_glow(h.paths_open and h.unspent() > 0)
	if Game.paths_request and not dialog.visible and Game.queued_dialogs.is_empty():
		Game.paths_request = false
		_open_paths.call_deferred()
	_refresh_guide()
	_show_deltas(h)
	shelf.sync(h.clarity, h.max_clarity(), h.shelf)
	view.sync()


## The Flyuger tells the way: steps to the lair and what to do now.
func _refresh_guide() -> void:
	var n := Game.steps_to_lair()
	var txt := ""
	var pts := Game.hero.unspent() if Game.hero.paths_open else 0
	if pts > 0:
		txt = "Очков пути: %d. Нажми P и вложи их, так как в кармане они в споре не помогут." % pts
	elif n <= 0:
		txt = "Логово рядом. Отдохни в святилище, если можешь."
	elif Game.reachable.has(Game.map.lair):
		txt = "Логово Хранителя в одном переходе. Золотой огонь — там."
	else:
		txt = "До Логова %d залов. Иди за золотым огнём или сверни к книгам." % n
	guide_label.text = txt


## Floating "+3 Ясности" style numbers over the pawn (the camera keeps it centred) when Clarity changes.
func _show_deltas(h: Hero) -> void:
	var now := {"clarity": h.clarity, "max": h.max_clarity()}
	if not _prev.is_empty():
		var d := int(now["clarity"]) - int(_prev.get("clarity", now["clarity"]))
		if d != 0:
			UI.float_label(self, "%+d Ясности" % d, UI.GOOD if d > 0 else UI.DANGER, Vector2(size.x / 2.0 - 60.0, size.y / 2.0 - 150.0))
	_prev = now


func _toast(text: String, c: Color) -> void:
	UI.toast(self, text, c)


func _on_log(text: String) -> void:
	if text.begins_with("На Полку") or text.begins_with("Выбрана ветка") or text.begins_with("Наследник"):
		_toast(text, UI.GOOD)


func _on_cell(c: Vector2i) -> void:
	if dialog.visible or paths_overlay.visible or view.busy:
		return
	if not Game.reachable.has(c):
		return
	var path: Array = (Game.reachable[c]["path"] as Array).duplicate()
	view.busy = true  # keep the piece where it is until the hop animation runs
	var d := Game.move_to(c)
	if not is_inside_tree():
		return
	await view.animate_hero(path).finished
	if not is_inside_tree():
		return
	_refresh()
	if not d.is_empty():
		dialog.show_dialog(d)
	else:
		_next_dialog()


func _set_paths_glow(on: bool) -> void:
	if on == (_paths_glow != null):
		return
	if on:
		UI.primary(paths_btn)
		_paths_glow = paths_btn.create_tween().set_loops()
		_paths_glow.tween_property(paths_btn, "modulate", Color(1.35, 1.2, 0.85), 0.6).set_trans(Tween.TRANS_SINE)
		_paths_glow.tween_property(paths_btn, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)
	else:
		_paths_glow.kill()
		_paths_glow = null
		paths_btn.modulate = Color.WHITE
		paths_btn.theme_type_variation = ""


## Back from the Paths: the lair or sanctuary that sent the hero there opens again.
func _on_paths_closed() -> void:
	_refresh()
	if not Game.after_paths.is_empty() and not dialog.visible:
		var d := Game.after_paths
		Game.after_paths = {}
		dialog.show_dialog(d)
	else:
		_next_dialog()


func _open_paths() -> void:
	if not Game.hero.paths_open:
		return
	paths_overlay.open()


func _on_exit() -> void:
	Game.save_run()
	Game.active = false
	Game.goto(Game.SCENE_MENU)
