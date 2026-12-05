extends Node
## Player settings, kept in user://settings.cfg and applied at start:
## music and effects volume (buses 0..1), fullscreen, vsync, ink hatching, dialog text speed.
## Buses come from default_bus_layout.tres; a missing one is added here so routing never breaks.

const PATH := "user://settings.cfg"
## Bus name -> default volume 0..1.
const BUSES := {"Music": 0.8, "SFX": 0.9}
const DEFAULTS := {"fullscreen": false, "vsync": true, "ink": true, "text_speed": 1}
## Dialog text speed: names in the menu and typewriter speed multipliers (0 = whole page at once).
const TEXT_SPEEDS := ["Медленно", "Обычно", "Быстро", "Сразу"]
const TEXT_SPEED_MULT := [0.6, 1.0, 1.9, 0.0]
## Containers that carry the ink post-effect (FX.ink_post); toggled all at once.
const INK_GROUP := &"ink_post"

var volumes := {}
var fullscreen := false
var vsync := true
var ink := true
var text_speed := 1
## Off in tests so a run never overwrites the player's file.
var persist := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	load_settings()


static func ensure_buses() -> void:
	for b: String in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")


func load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)  # missing file -> defaults below
	for b: String in BUSES:
		set_volume(b, float(cfg.get_value("audio", b, BUSES[b])))
	set_fullscreen(bool(cfg.get_value("display", "fullscreen", DEFAULTS["fullscreen"])))
	set_vsync(bool(cfg.get_value("display", "vsync", DEFAULTS["vsync"])))
	set_ink(bool(cfg.get_value("graphics", "ink", DEFAULTS["ink"])))
	set_text_speed(int(cfg.get_value("game", "text_speed", DEFAULTS["text_speed"])))


func save_settings() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	for b: String in volumes:
		cfg.set_value("audio", b, volumes[b])
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("graphics", "ink", ink)
	cfg.set_value("game", "text_speed", text_speed)
	cfg.save(PATH)


func volume(bus: String) -> float:
	return float(volumes.get(bus, BUSES.get(bus, 1.0)))


## Linear 0..1 on the slider -> dB on the bus; zero mutes it.
func set_volume(bus: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	volumes[bus] = v
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


func set_vsync(on: bool) -> void:
	vsync = on
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)


func set_ink(on: bool) -> void:
	ink = on
	if not is_inside_tree():
		return
	for v in get_tree().get_nodes_in_group(INK_GROUP):
		FX.apply_ink(v as CanvasItem)


func set_text_speed(i: int) -> void:
	text_speed = clampi(i, 0, TEXT_SPEEDS.size() - 1)


## Multiplier for DialogOverlay's characters per second; 0 shows each page at once.
func text_speed_mult() -> float:
	return float(TEXT_SPEED_MULT[text_speed])
