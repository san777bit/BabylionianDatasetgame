class_name BookCard
extends Control
## Book find card from the artist's layers (assets/ui/book_card/, built by
## tools/build_book_card.py): parchment card, a black window glowing in the quality colour,
## the book inside it in its property colour; under the window the find line, name, author
## and property. DialogOverlay shows it for decryptions and puts the choices under the text.

const DIR := "res://assets/ui/book_card/"
## Pixel layout of card.png (layout.json written by the build script).
const CARD := Vector2(448, 538)
const WIN := Rect2(66, 63, 311, 197)
const BOOK := Rect2(165, 131, 110, 73)
const SCALE := 1.15
## Text margin from the card's sides and the gap under the window, in card pixels.
const PAD := 46.0
const GAP := 16.0
const BOTTOM := 40.0
const INK := Color(0.2, 0.13, 0.07)
## Cover colours by property kind, same as the build script (darker for text on parchment).
const KIND_COLORS := {
	"arg": Color8(184, 71, 58), "alibi": Color8(79, 116, 184), "opener": Color8(208, 138, 58),
	"ricochet": Color8(63, 156, 143), "maxhp": Color8(94, 154, 74), "ash": Color8(120, 112, 104),
	"desperate": Color8(138, 63, 110),
}

var info: VBoxContainer
var _bg: TextureRect
var _win: TextureRect
var _book: TextureRect


static func available() -> bool:
	return ResourceLoader.exists(DIR + "card.png")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = _tex_rect(Rect2(Vector2.ZERO, CARD * SCALE))
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_win = _tex_rect(Rect2(WIN.position * SCALE, WIN.size * SCALE))
	_book = _tex_rect(Rect2(BOOK.position * SCALE, BOOK.size * SCALE))
	info = UI.vbox(2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.position = Vector2(PAD * SCALE, text_top())
	info.custom_minimum_size = Vector2(text_width(), 0)
	add_child(info)
	size = CARD * SCALE


func _tex_rect(r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = r.position
	t.size = r.size
	add_child(t)
	return t


func text_top() -> float:
	return (WIN.end.y + GAP) * SCALE


func text_width() -> float:
	return (CARD.x - 2.0 * PAD) * SCALE


## Fills the card from Game.decrypt_dialog's "book" entry.
func show_book(b: Dictionary) -> void:
	var q := clampi(int(b.get("q", 1)), 0, 3)
	var kind := String(b.get("kind", "arg"))
	_bg.texture = load(DIR + "card.png") as Texture2D
	_win.texture = load(DIR + "window_%d.png" % q) as Texture2D
	var bp := DIR + "book_%s_%d.png" % [kind, int(b.get("art", 1))]
	_book.texture = load(bp if ResourceLoader.exists(bp) else DIR + "book_arg_1.png") as Texture2D
	UI.clear(info)
	var intro := String(b.get("intro", ""))
	if intro != "":
		info.add_child(_text(intro, 14, Color(INK, 0.7)))
	info.add_child(_text("«%s»" % b.get("name", ""), 24, INK, true))
	info.add_child(_text(String(b.get("author", "")), 15, Color(INK, 0.75)))
	var kc: Color = KIND_COLORS.get(kind, INK)
	info.add_child(_text(String(b.get("desc", "")), 18, kc.darkened(0.35)))
	if b.get("full", false):
		info.add_child(_text("Полка полна. Заменить книгу?", 15, INK))
	# Pop in: the book rises a little out of the glow.
	_book.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	var to := _book.position
	_book.position = to + Vector2(0, 10)
	tw.tween_property(_book, "position", to, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_book, "modulate:a", 1.0, 0.25)


func _text(s: String, px: int, c: Color, head: bool = false) -> Label:
	var l := UI.heading(s, px, c) if head else UI.label(s, px, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(text_width(), 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Height left on the parchment under the text (choices go there if they fit).
func room_below() -> float:
	return size.y - text_top() - info.get_combined_minimum_size().y - (GAP + BOTTOM) * SCALE
