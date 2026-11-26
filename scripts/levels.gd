class_name Levels
extends RefCounted
## The fixed level sequence. Levels 1-300 ship pre-built in res://data/levels.json
## (built by tools/build_levels.gd), so they are identical for every player.
## Levels beyond that are generated from a fixed per-level seed, so they are also
## identical for every player, and are checked against the shipped levels.

const DATA_PATH := "res://data/levels.json"
const BUILT_COUNT := 300

## Level bands: [last level in band, grid size].
const BANDS := [
	[2, 4], [4, 5], [7, 6], [10, 7],
	[30, 8], [50, 9],
	[175, 10], [300, 11],
]
const ENDLESS_SIZE := 11

const SECTIONS := [
	{"first": 1, "last": 10, "title": "Puppy School", "sub": "4x4 to 7x7"},
	{"first": 11, "last": 50, "title": "Dog Park", "sub": "8x8 and 9x9"},
	{"first": 51, "last": 300, "title": "Big Dog Country", "sub": "10x10 and 11x11"},
	{"first": 301, "last": -1, "title": "Endless Walkies", "sub": "11x11, forever"},
]

static var _built: Array = []
static var _loaded := false
static var _keys_by_size := {}
static var _keys_mutex := Mutex.new()


static func size_for(level: int) -> int:
	for band in BANDS:
		if level <= band[0]:
			return band[1]
	return ENDLESS_SIZE


static func seed_for(level: int, attempt: int) -> int:
	# Plain integer maths so the seed never depends on engine hashing details.
	return 7_919 + level * 1_000_003 + attempt * 104_729


static func load_built() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("No built level file found at %s" % DATA_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and parsed.has("levels"):
		_built = parsed["levels"]


static func built_count() -> int:
	load_built()
	return _built.size()


## Returns the shipped level data, or {} if the level must be generated.
static func get_built(level: int) -> Dictionary:
	load_built()
	if level < 1 or level > _built.size():
		return {}
	var e: Dictionary = _built[level - 1]
	var n: int = e["n"]
	var sol: Array[int] = PuzzleGenerator.decode_regions(e["s"])
	var givens: Array[int] = PuzzleGenerator.decode_regions(e.get("g", ""))
	return {"n": n, "regions": PuzzleGenerator.decode_regions(e["r"]), "solution": sol,
			"givens": givens}


## Generates a level from its fixed seed (slow for big grids - run on a thread).
## `taken` holds canonical keys that must be avoided; if null, the shipped levels
## of the same size are used.
static func generate_level(level: int, taken = null) -> Dictionary:
	var n := size_for(level)
	if taken == null:
		taken = _shipped_keys(n)
	var rng := RandomNumberGenerator.new()
	for attempt in 1000:
		rng.seed = seed_for(level, attempt)
		var d := PuzzleGenerator.generate(n, rng)
		if d.is_empty():
			continue
		var key := PuzzleGenerator.canonical_key(n, d["regions"])
		if taken.has(key):
			continue
		d["n"] = n
		d["key"] = key
		return d
	return {}


static func _shipped_keys(n: int) -> Dictionary:
	load_built()
	_keys_mutex.lock()
	if not _keys_by_size.has(n):
		var keys := {}
		for e in _built:
			if int(e["n"]) == n:
				keys[PuzzleGenerator.canonical_key(n, PuzzleGenerator.decode_regions(e["r"]))] = true
		_keys_by_size[n] = keys
	var out: Dictionary = _keys_by_size[n]
	_keys_mutex.unlock()
	return out
