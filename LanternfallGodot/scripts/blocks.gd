class_name Blocks
extends RefCounted

# Block ids. Textures come from the real Lanternfall atlas (assets/terrain_atlas.png).
const AIR := 0
const GRASS := 1
const DIRT := 2
const SAND := 3
const STONE := 4
const OAK_LOG := 5
const OAK_LEAVES := 6
const OAK_PLANKS := 7
const COBBLESTONE := 8
const GLASS := 9
const WATER := 10
const COAL_ORE := 11
const STONE_BRICKS := 12
const CRAFTING_TABLE := 13
const TORCH := 14
const LANTERN := 15
const SNOW := 16
const CLAY := 17

# Minecraft-style names, mapped to the real Mac tile keys.
const DEFS := {
	GRASS: {"name": "Grass Block", "top": "mossturf_top", "side": "mossturf_side", "bottom": "loam", "hard": 0.7, "solid": true, "transparent": false},
	DIRT: {"name": "Dirt", "top": "loam", "side": "loam", "bottom": "loam", "hard": 0.65, "solid": true, "transparent": false},
	SAND: {"name": "Sand", "top": "pale_sand", "side": "pale_sand", "bottom": "pale_sand", "hard": 0.5, "solid": true, "transparent": false},
	STONE: {"name": "Stone", "top": "slate", "side": "slate", "bottom": "slate", "hard": 1.6, "solid": true, "transparent": false},
	OAK_LOG: {"name": "Oak Log", "top": "umbrellawood_log_top", "side": "umbrellawood_log_side", "bottom": "umbrellawood_log_top", "hard": 1.2, "solid": true, "transparent": false},
	OAK_LEAVES: {"name": "Oak Leaves", "top": "umbrellawood_leaves", "side": "umbrellawood_leaves", "bottom": "umbrellawood_leaves", "hard": 0.25, "solid": true, "transparent": true},
	OAK_PLANKS: {"name": "Oak Planks", "top": "umbrellawood_planks", "side": "umbrellawood_planks", "bottom": "umbrellawood_planks", "hard": 1.0, "solid": true, "transparent": false},
	COBBLESTONE: {"name": "Cobblestone", "top": "pebblebed", "side": "pebblebed", "bottom": "pebblebed", "hard": 1.8, "solid": true, "transparent": false},
	GLASS: {"name": "Glass", "top": "glass", "side": "glass", "bottom": "glass", "hard": 0.4, "solid": true, "transparent": true},
	WATER: {"name": "Water", "top": "water_0", "side": "water_0", "bottom": "water_0", "hard": 99.0, "solid": false, "transparent": true},
	COAL_ORE: {"name": "Coal Ore", "top": "coal_ore", "side": "coal_ore", "bottom": "coal_ore", "hard": 2.0, "solid": true, "transparent": false},
	STONE_BRICKS: {"name": "Stone Bricks", "top": "slate_brick", "side": "slate_brick", "bottom": "slate_brick", "hard": 1.8, "solid": true, "transparent": false},
	CRAFTING_TABLE: {"name": "Crafting Table", "top": "workbench_top", "side": "workbench_side", "bottom": "umbrellawood_planks", "hard": 1.2, "solid": true, "transparent": false},
	TORCH: {"name": "Torch", "top": "torch", "side": "torch", "bottom": "torch", "hard": 0.1, "solid": false, "transparent": true},
	LANTERN: {"name": "Lantern", "top": "lantern", "side": "lantern", "bottom": "lantern", "hard": 0.4, "solid": false, "transparent": true},
	SNOW: {"name": "Snow Block", "top": "snowpack", "side": "snowpack", "bottom": "snowpack", "hard": 0.5, "solid": true, "transparent": false},
	CLAY: {"name": "Clay", "top": "clay", "side": "clay", "bottom": "clay", "hard": 0.8, "solid": true, "transparent": false},
}

static var _loaded := false
static var tiles := {}
static var atlas: Texture2D
static var atlas_w := 640.0
static var atlas_h := 0.0
static var tile_cell := 20.0
static var tile_size := 16.0
static var columns := 32.0

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var path := "res://assets/atlas.json"
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				tiles = parsed.get("tiles", {})
				columns = float(parsed.get("columns", 32))
				tile_cell = float(parsed.get("tileCell", 20))
				tile_size = float(parsed.get("tileSize", 16))
	atlas = load("res://assets/terrain_atlas.png")
	if atlas != null:
		atlas_w = float(atlas.get_width())
		atlas_h = float(atlas.get_height())

static func tile_index(key: String) -> int:
	ensure_loaded()
	if tiles.has(key):
		return int(tiles[key])
	for cand in [key + "_0", key + "_1", key + "_2"]:
		if tiles.has(cand):
			return int(tiles[cand])
	return 0

static func tile_rect(tile_idx: int) -> Rect2:
	ensure_loaded()
	var col := tile_idx % int(columns)
	var row := int(floor(float(tile_idx) / columns))
	return Rect2(col * tile_cell + 2.0, row * tile_cell + 2.0, tile_size, tile_size)

static func def(id: int) -> Dictionary:
	return DEFS.get(id, {})

static func name_of(id: int) -> String:
	return str(DEFS.get(id, {}).get("name", "Air"))

static func is_solid(id: int) -> bool:
	return bool(DEFS.get(id, {}).get("solid", false))

static func is_liquid(id: int) -> bool:
	return id == WATER

static func is_opaque(id: int) -> bool:
	if id == AIR:
		return false
	if not DEFS.has(id):
		return false
	return not bool(DEFS[id]["transparent"])

static func face_tile(id: int, face: int) -> int:
	var d: Dictionary = DEFS[id]
	var key: String
	if face == 2:
		key = d["top"]
	elif face == 3:
		key = d["bottom"]
	else:
		key = d["side"]
	return tile_index(key)

static func hardness(id: int) -> float:
	return float(DEFS.get(id, {}).get("hard", 1.0))

static func region_of(id: int) -> Rect2:
	return tile_rect(face_tile(id, 1))
