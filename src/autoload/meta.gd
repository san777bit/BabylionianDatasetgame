extends Node
## Meta progression kept between runs (v3): only the Heir. When a pawn loses the thread, its Shelf
## is remembered; the next pawn picks one book from it and starts with it.

const PATH := "user://meta.json"

## Books on the Shelf of the last fallen pawn: Array of {id, q}.
var heir_pool: Array = []
var runs: int = 0
var wins: int = 0
## Branch ids whose ending was seen as a victory.
var endings: Array = []
## Tests turn this off so their runs never touch the player's meta file.
var persist: bool = true


func _ready() -> void:
	load_meta()


func load_meta() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return
	heir_pool = d.get("heir_pool", [])
	for inst: Dictionary in heir_pool:
		inst["q"] = int(inst.get("q", 1))
	runs = int(d.get("runs", 0))
	wins = int(d.get("wins", 0))
	endings = d.get("endings", [])


func save_meta() -> void:
	if not persist:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"heir_pool": heir_pool, "runs": runs, "wins": wins, "endings": endings}, "\t"))


## Records the end of a run. A defeat leaves the shelf to the Heir, a victory clears it.
func record_run(branch_id: String, won: bool, shelf: Array) -> void:
	runs += 1
	if won:
		wins += 1
		if branch_id != "" and not (branch_id in endings):
			endings.append(branch_id)
		heir_pool = []
	else:
		heir_pool = []
		for inst: Dictionary in shelf:
			heir_pool.append({"id": String(inst.get("id", "")), "q": int(inst.get("q", 1))})
	save_meta()


func has_heir() -> bool:
	return not heir_pool.is_empty()


## The new pawn takes one book from the fallen pawn's shelf. Returns {} for a bad index.
func take_heir(idx: int) -> Dictionary:
	var out := {}
	if idx >= 0 and idx < heir_pool.size():
		out = (heir_pool[idx] as Dictionary).duplicate()
	heir_pool = []
	save_meta()
	return out


func reset() -> void:
	heir_pool = []
	runs = 0
	wins = 0
	endings = []
	save_meta()
