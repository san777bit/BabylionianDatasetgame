extends Node
## Background music with crossfade. The general theme plays everywhere; each boss but the
## Librarian and the King has its own debate track. A missing file falls back to the theme.

const DIR := "res://assets/audio/music/"
const THEME := "old_city"
## Boss enemy id -> track base name in DIR (.ogg or .mp3).
const BOSS_TRACKS := {
	"queen_censor": "boss_queen",
	"rook_archivist": "boss_rook",
	"knight_heretic": "boss_knight",
	"bishop_commentator": "boss_bishop",
}
## Level of the music bed under the effects, after each track is brought to -18 LUFS.
const VOLUME_DB := -9.0
## Per-track gain to -18 LUFS integrated (ffmpeg ebur128, 2026-12-04): the theme was mastered
## ~11 dB quieter than the boss tracks.
const TRACK_GAIN := {
	"old_city": 11.2,
	"boss_rook": 1.0,
	"boss_knight": -1.1,
	"boss_bishop": 2.5,
	"boss_queen": 2.2,
}
const BUS := &"Music"
const SILENT_DB := -60.0
const FADE := 1.2

var current := ""
var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _tweens: Array[Tween] = [null, null]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = SILENT_DB
		p.bus = BUS
		add_child(p)
		_players.append(p)


func play_theme() -> void:
	play(THEME)


## Track for a debate: a boss plays its own; any other debate (ordinary enemies, the finale)
## plays the theme of the wing's Guardian. Without a file, the general theme.
func play_debate(enemy_id: String, wing: int = 0) -> void:
	var track := String(BOSS_TRACKS.get(enemy_id, ""))
	if track == "" and wing > 0:
		track = String(BOSS_TRACKS.get(String(GameData.wing(wing).get("boss", "")), ""))
	play(track if track != "" and _stream(track) != null else THEME)


func play(track: String) -> void:
	if track == current:
		return
	var stream := _stream(track)
	if stream == null:
		return
	current = track
	_fade_to(_active, SILENT_DB, true)
	_active = 1 - _active
	var p := _players[_active]
	p.stream = stream
	p.volume_db = SILENT_DB
	p.play()
	_fade_to(_active, VOLUME_DB + float(TRACK_GAIN.get(track, 0.0)), false)


func _fade_to(i: int, db: float, stop_after: bool) -> void:
	if _tweens[i] != null:
		_tweens[i].kill()
	var p := _players[i]
	if not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", db, FADE)
	if stop_after:
		tw.tween_callback(p.stop)
	_tweens[i] = tw


func _stream(track: String) -> AudioStream:
	for ext in [".ogg", ".mp3"]:
		var path: String = DIR + track + ext
		if ResourceLoader.exists(path):
			var s: AudioStream = load(path)
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			elif s is AudioStreamMP3:
				(s as AudioStreamMP3).loop = true
			return s
	return null
