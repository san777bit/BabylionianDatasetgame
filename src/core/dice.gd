class_name Dice
extends RefCounted
## Seeded dice. Every random decision in a run goes through one Dice so runs are reproducible.

var rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	rng.seed = seed_value


func d(sides: int) -> int:
	return rng.randi_range(1, sides)


func chance(p: float) -> bool:
	return rng.randf() < p


func range_i(lo: int, hi: int) -> int:
	return rng.randi_range(lo, hi)


func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[rng.randi_range(0, arr.size() - 1)]


func shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## Weighted pick from {key: weight}.
func weighted(weights: Dictionary) -> Variant:
	var total := 0.0
	for k: Variant in weights:
		total += float(weights[k])
	if total <= 0.0:
		return null
	var r := rng.randf() * total
	for k: Variant in weights:
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return weights.keys().back()


## Movement slot checks: `count` checks, each succeeds with `p`.
func slots(count: int, p: float) -> Array[bool]:
	var out: Array[bool] = []
	for i in count:
		out.append(chance(p))
	return out
