class_name GData
extends RefCounted
## Shared Lanternfall data loader. Reads the five JSON files from res://data/
## (a copy of LanternfallShared/data, checked byte-for-byte by tests/full_test.gd).

const SEARCH_DIRS := ["res://data/", "../LanternfallShared/data/"]

static var loaded := false
static var build_version := 0
static var blocks: Array = []          # dicts, index 0..197
static var items: Array = []           # dicts
static var recipes: Array = []
static var mobs: Array = []
static var biomes: Array = []
static var realms: Array = []

static var block_id := {}              # key -> id (1..198), 0 is air
static var block_by_id: Array = [{}]   # id -> block dict
static var entry := {}                 # key -> dict (block or item)
static var blocks_by_key := {}
static var items_by_key := {}
static var mob_by_key := {}
static var biome_by_key := {}
static var recipe_by_output := {}      # key -> Array of recipes

static func _read(file_name: String) -> Dictionary:
	for dir in SEARCH_DIRS:
		var path: String = dir + file_name
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f != null:
				var parsed = JSON.parse_string(f.get_as_text())
				if parsed is Dictionary:
					return parsed
	push_error("GData: cannot read " + file_name)
	return {}

static func ensure_loaded() -> void:
	if loaded:
		return
	loaded = true
	var bj := _read("blocks.json")
	var ij := _read("items.json")
	var rj := _read("recipes.json")
	var mj := _read("mobs.json")
	var cj := _read("biomes.json")
	build_version = int(bj.get("version", 0))
	for d in bj.get("blocks", []):
		d["kind"] = "block"
		d["id"] = blocks.size() + 1
		d["hardness"] = float(d.get("hardness", 1.0)) if not (d.get("hardness") is String) else d["hardness"]
		blocks.append(d)
		block_id[d["key"]] = int(d["id"])
		block_by_id.append(d)
		blocks_by_key[d["key"]] = d
		entry[d["key"]] = d
	for d in ij.get("items", []):
		d["kind"] = "item"
		entry[d["key"]] = d
		items.append(d)
		items_by_key[d["key"]] = d
	for d in rj.get("recipes", []):
		d["id"] = int(d["id"])
		d["count"] = int(d["count"])
		for inp in d["inputs"]:
			inp["count"] = int(inp["count"])
		recipes.append(d)
		if not recipe_by_output.has(d["output"]):
			recipe_by_output[d["output"]] = []
		recipe_by_output[d["output"]].append(d)
	for d in mj.get("mobs", []):
		d["health"] = int(d["health"])
		mobs.append(d)
		mob_by_key[d["key"]] = d
	for d in cj.get("biomes", []):
		biomes.append(d)
		biome_by_key[d["key"]] = d
	realms = cj.get("realms", [])

# --- lookups -------------------------------------------------------------

static func is_block_key(key: String) -> bool:
	return blocks_by_key.has(key)

static func is_known(key: String) -> bool:
	return entry.has(key)

static func name_of(key: String) -> String:
	if entry.has(key):
		return str(entry[key]["name"])
	return key

static func stack_of(key: String) -> int:
	if entry.has(key):
		return int(entry[key].get("stack", 64))
	return 64

static func colors_of(key: String) -> Dictionary:
	if entry.has(key):
		return entry[key].get("colors", {})
	return {}

static func main_color(key: String, fallback := Color(0.7, 0.7, 0.7)) -> Color:
	var c: Dictionary = colors_of(key)
	if c.has("main"):
		return Color(str(c["main"]))
	return fallback

static func recipe_list() -> Array:
	return recipes

static func biome(key: String) -> Dictionary:
	return biome_by_key.get(key, biomes[0] if biomes.size() > 0 else {})

static func recipe_using(output_key: String, input_key: String) -> Dictionary:
	for r in recipe_by_output.get(output_key, []):
		for inp in r["inputs"]:
			if str(inp["item"]) == input_key:
				return r
	return {}

static func recipe_text(r: Dictionary) -> String:
	var parts: Array = []
	for inp in r["inputs"]:
		parts.append(str(inp["count"]) + "x " + name_of(str(inp["item"])))
	return str(r["station"]).replace("_", " ").capitalize() + ": " + ", ".join(parts)
