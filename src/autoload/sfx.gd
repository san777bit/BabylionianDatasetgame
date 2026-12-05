extends Node
## One-shot sounds and dialog voices. Every Button in the tree clicks on press by itself
## (hooked on node_added), so screens never call the click by hand.

const DIR := "res://assets/audio/sfx/"
## name -> [file or files (random take, no repeat), volume_db, polyphony, min interval in seconds]
## volume_db brings each file's max momentary loudness (ffmpeg ebur128, 400 ms) to a target:
## burn and die -22, piece and page -24, click -38, blip -41 (short ticks sound louder than
## their 400 ms reading, so they sit well below the rest). page_turn_2 was boosted +4.2 dB
## in the file to match take 1 (original in src/).
const SOUNDS := {
	"page": [["page_turn_1.ogg", "page_turn_2.ogg"], -4.0, 2, 0.15],
	"piece": ["chess_piece.ogg", -3.0, 2, 0.1],
	## Ink hitting a piece: a soft drop for ordinary hits (-27), a slap for strong ones and
	## Revelation (-23). Both softened (low-pass, cut at 3 kHz, eased attack); sources in
	## attack_variants/ and src/.
	"attack_weak": ["attack_weak.ogg", 1.6, 3, 0.05],
	"attack_strong": ["attack_strong.ogg", 2.2, 3, 0.05],
	## Shield (Alibi, Decrypt, enemy shields) and heal (Rethink, enemy heals): from the shield
	## belt pickup, normalised in the file to -24; takes to swap in defense_variants/.
	"shield": ["shield.ogg", 0.0, 2, 0.15],
	"heal": ["heal.ogg", 0.0, 2, 0.15],
	"click": ["ui_click.ogg", -4.0, 4, 0.04],
	"die": ["die_roll.ogg", 1.0, 2, 0.3],
	"burn": ["sacrifice_burn.ogg", -8.0, 2, 0.2],
	"blip": ["text_blip.ogg", -8.0, 3, 0.0],
}
## Voice pitch per speaker id: high and quick for the Flyuger, low for the old and the royal.
## Unknown ids get a stable pitch from their name hash.
const VOICES := {
	"flyuger": 1.35,
	"narrator": 0.9,
	"rook_archivist": 0.78,
	"bishop_commentator": 0.95,
	"knight_heretic": 1.12,
	"queen_censor": 1.22,
	"librarian": 0.68,
}
## Expression shifts the voice a little: anger sinks it, worry and amusement lift it.
const EXPR_SHIFT := {"angry": -0.08, "worried": 0.06, "amused": 0.05}
const PITCH_JITTER := 0.05

var _players := {}
var _last := {}
var _voice_pitch := 1.0
var _voice_db := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in SOUNDS:
		var spec: Array = SOUNDS[n]
		var stream := _load(spec[0])
		if stream == null:
			continue
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.volume_db = float(spec[1])
		p.max_polyphony = int(spec[2])
		p.bus = &"SFX"
		add_child(p)
		_players[n] = p
	get_tree().node_added.connect(_on_node_added)


## One file -> its stream; several -> a randomizer that never plays the same take twice in a row.
func _load(files: Variant) -> AudioStream:
	var list: Array = files if files is Array else [files]
	var streams: Array[AudioStream] = []
	for f: String in list:
		if ResourceLoader.exists(DIR + f):
			streams.append(load(DIR + f))
	if streams.size() <= 1:
		return null if streams.is_empty() else streams[0]
	var r := AudioStreamRandomizer.new()
	for i in streams.size():
		r.add_stream(i, streams[i])
	return r


func play(n: String, pitch: float = 1.0, db_offset: float = 0.0) -> void:
	var p: AudioStreamPlayer = _players.get(n)
	if p == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(n, -10.0)) < float(SOUNDS[n][3]):
		return
	_last[n] = now
	p.pitch_scale = pitch
	p.volume_db = float(SOUNDS[n][1]) + db_offset
	p.play()


## Sets who speaks the next typed text. Event descriptions (no speaker) use a soft narrator voice.
func voice(speaker: String, expr: String = "neutral") -> void:
	var base := float(VOICES.get(speaker, 0.0))
	if speaker == "":
		base = float(VOICES["narrator"])
	elif base == 0.0:
		base = 0.85 + float(absi(speaker.hash()) % 31) / 100.0
	_voice_pitch = base + float(EXPR_SHIFT.get(expr, 0.0))
	_voice_db = -5.0 if speaker == "" else 0.0


func blip() -> void:
	play("blip", _voice_pitch * randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER), _voice_db)


## Cuts the voice at once (skip, next page, closed dialog).
func stop_voice() -> void:
	var p: AudioStreamPlayer = _players.get("blip")
	if p != null:
		p.stop()


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.pressed.is_connected(_on_button):
		n.pressed.connect(_on_button)


func _on_button() -> void:
	play("click", randf_range(0.95, 1.05))
