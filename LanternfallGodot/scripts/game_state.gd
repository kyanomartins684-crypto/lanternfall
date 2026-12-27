class_name GState
extends RefCounted
## Inventory, crafting, survival and effect rules. No scene nodes, so tests can drive it headless.

const MAX_HEALTH := 20.0
const MAX_HUNGER := 20.0
const MAX_STAMINA := 100.0
const REGEN_HUNGER_MIN := 16.0
const DROWN_SECONDS := 15.0
const MAIN_SLOTS := 30            # 6x5 satchel bag
const HOTBAR_SLOTS := 7           # curved quick belt
const TOTAL_SLOTS := 37
const STARVE_INTERVAL := 4.0
const REGEN_INTERVAL := 4.0
const GRAVE_SECONDS := 600.0
const ARMOR_SLOTS := ["hood", "coat", "leggings", "boots"]
const DIFFICULTY := {
	"peaceful": {"mob_damage": 0.0, "hunger_speed": 0.0, "starve_floor": 1.5, "label": "Peaceful"},
	"easy": {"mob_damage": 0.5, "hunger_speed": 0.75, "starve_floor": 1.0, "label": "Easy"},
	"normal": {"mob_damage": 1.0, "hunger_speed": 1.0, "starve_floor": 1.0, "label": "Normal"},
	"hard": {"mob_damage": 1.5, "hunger_speed": 1.25, "starve_floor": 0.0, "label": "Hard"},
}
# hunger restored by eating
const FOOD := {
	"bread": 5.0, "baked_potato": 5.0, "pumpkin_pie": 8.0, "dewmelon_slice": 2.0, "amberberry": 2.0, "apple": 4.0,
	"honey": 6.0, "sugar": 1.0, "egg": 2.0, "milk_flask": 6.0, "cheese": 5.0, "roast_meat": 8.0, "roast_fowl": 6.0,
	"cooked_glimmerfish": 6.0, "glow_eel": 3.0, "glowcap_stew": 10.0, "garden_stew": 10.0, "cookie": 2.0,
	"raw_meat": 2.0, "raw_fowl": 2.0, "glimmerfish": 1.0, "sunroot": 2.0, "potato": 1.0, "emberbeet": 1.0,
	"pumpkin": 2.0, "moonwheat": 1.0,
}
const EFFECT_NAMES := ["swiftness", "leaping", "strength", "night_sight", "water_breath", "fireward", "stoneskin", "feather", "stamina_tonic"]
# Tinkerfolk village trades: job -> [give key, give count, get key, get count]
const TRADES := {
	"farmer": [["moonwheat", 4, "bread", 1], ["apple", 3, "moonwheat", 4], ["emberbeet", 1, "meadow_seeds", 2], ["sunroot", 2, "honey", 1]],
	"fisher": [["glimmerfish", 2, "bread", 1], ["glow_eel", 1, "paper", 2], ["stick", 4, "fishing_rod", 1], ["glimmerfish", 3, "cheese", 1]],
	"smith": [["coal", 2, "copper_ingot", 1], ["raw_copper", 3, "copper_ingot", 1], ["raw_iron", 2, "iron_ingot", 1], ["copper_ingot", 3, "iron_ingot", 1]],
}
const TRADE_JOBS := ["farmer", "fisher", "smith"]
const EFFECT_SECONDS := 180.0

var health := MAX_HEALTH
var hunger := MAX_HUNGER
var stamina := MAX_STAMINA
var air := DROWN_SECONDS
var difficulty := "normal"
var mode := "survival"
var dead := false
var slots: Array = []              # 37 slots: 0..29 satchel bag (6x5), 30..36 quick belt (7)
var hotbar_index := 0
var armor := {"hood": "", "coat": "", "leggings": "", "boots": ""}
var offhand := ""
var effects := {}                  # name -> seconds left
var hunger_timer := 0.0
var regen_timer := 0.0
var starve_timer := 0.0
var drown_timer := 0.0
var stamina_idle := 0.0
var grave := {}                    # {"pos": Vector3, "items": Array, "time_left": float}
var remap_key := ""                # hotbar/offhand quick assign

func _init() -> void:
	reset()

func reset() -> void:
	health = MAX_HEALTH
	hunger = MAX_HUNGER
	stamina = MAX_STAMINA
	air = DROWN_SECONDS
	dead = false
	slots = []
	slots.resize(TOTAL_SLOTS)
	for i in TOTAL_SLOTS:
		slots[i] = null
	hotbar_index = 0
	armor = {"hood": "", "coat": "", "leggings": "", "boots": ""}
	offhand = ""
	effects.clear()
	hunger_timer = 0.0
	regen_timer = 0.0
	starve_timer = 0.0
	drown_timer = 0.0
	stamina_idle = 0.0
	grave = {}

# --- inventory -----------------------------------------------------------

func slot_order() -> Array:
	# hotbar first so picked-up items show up on the bar
	var order: Array = []
	for i in HOTBAR_SLOTS:
		order.append(MAIN_SLOTS + i)
	for i in MAIN_SLOTS:
		order.append(i)
	return order

func count(key: String) -> int:
	var n := 0
	for s in slots:
		if s != null and s["key"] == key:
			n += int(s["count"])
	return n

func add_item(key: String, n := 1) -> int:
	if not GData.is_known(key) or n <= 0:
		return n
	var max_stack: int = GData.stack_of(key)
	for idx in slot_order():
		var s = slots[idx]
		if s != null and s["key"] == key and int(s["count"]) < max_stack:
			var room := max_stack - int(s["count"])
			var put: int = mini(room, n)
			s["count"] = int(s["count"]) + put
			n -= put
			if n <= 0:
				return 0
	for idx in slot_order():
		if slots[idx] == null:
			var put: int = mini(max_stack, n)
			slots[idx] = {"key": key, "count": put}
			n -= put
			if n <= 0:
				return 0
	return n

func remove_item(key: String, n := 1) -> bool:
	if count(key) < n:
		return false
	var left := n
	# take from main slots first, then hotbar
	var order: Array = []
	for i in MAIN_SLOTS:
		order.append(i)
	for i in HOTBAR_SLOTS:
		order.append(MAIN_SLOTS + i)
	for idx in order:
		var s = slots[idx]
		if s != null and s["key"] == key:
			var take: int = mini(int(s["count"]), left)
			s["count"] = int(s["count"]) - take
			left -= take
			if int(s["count"]) <= 0:
				slots[idx] = null
			if left <= 0:
				return true
	return left <= 0

## Barter with a Tinkerfolk: give `give_n` of `give` and get `get_n` of `get_key`.
func trade(give: String, give_n: int, get_key: String, get_n: int) -> bool:
	if give_n <= 0 or get_n <= 0:
		return false
	if not GData.entry.has(give) or not GData.entry.has(get_key):
		return false
	if count(give) < give_n:
		return false
	if is_creative():
		add_item(get_key, get_n)
		return true
	var backup: Array = []
	for s in slots:
		backup.append(null if s == null else s.duplicate())
	remove_item(give, give_n)
	var left := add_item(get_key, get_n)
	if left > 0:
		slots = backup
		return false
	return true

func has_inputs(recipe: Dictionary) -> bool:
	for inp in recipe["inputs"]:
		if count(str(inp["item"])) < int(inp["count"]):
			return false
	return true

func missing_text(recipe: Dictionary) -> String:
	var parts: Array = []
	for inp in recipe["inputs"]:
		var have := count(str(inp["item"]))
		if have < int(inp["count"]):
			parts.append("%s %d/%d" % [GData.name_of(str(inp["item"])), have, int(inp["count"])])
	return ", ".join(parts)

func can_craft(recipe: Dictionary) -> bool:
	return has_inputs(recipe)

func craft(recipe: Dictionary) -> bool:
	if not has_inputs(recipe):
		return false
	# check output room before consuming
	var backup: Array = []
	for s in slots:
		backup.append(null if s == null else s.duplicate())
	for inp in recipe["inputs"]:
		remove_item(str(inp["item"]), int(inp["count"]))
	var left := add_item(str(recipe["output"]), int(recipe["count"]))
	if left > 0:
		# roll back: no room
		slots = backup
		return false
	return true

func selected_key() -> String:
	var s = slots[MAIN_SLOTS + hotbar_index]
	return "" if s == null else str(s["key"])

func use_selected(n := 1) -> void:
	var s = slots[MAIN_SLOTS + hotbar_index]
	if s == null:
		return
	s["count"] = int(s["count"]) - n
	if int(s["count"]) <= 0:
		slots[MAIN_SLOTS + hotbar_index] = null

func swap_slots(a: int, b: int) -> void:
	if a < 0 or b < 0 or a >= TOTAL_SLOTS or b >= TOTAL_SLOTS or a == b:
		return
	var tmp = slots[a]
	slots[a] = slots[b]
	slots[b] = tmp

func drop_slot(idx: int, all := true) -> Dictionary:
	if idx < 0 or idx >= TOTAL_SLOTS or slots[idx] == null:
		return {}
	var s = slots[idx]
	var n := int(s["count"]) if all else int(ceil(float(s["count"]) / 2.0))
	var out := {"key": str(s["key"]), "count": n}
	s["count"] = int(s["count"]) - n
	if int(s["count"]) <= 0:
		slots[idx] = null
	return out

func equip_armor(idx: int) -> bool:
	if idx < 0 or idx >= TOTAL_SLOTS or slots[idx] == null:
		return false
	var key := str(slots[idx]["key"])
	var info: Dictionary = GData.entry.get(key, {})
	if str(info.get("category", "")) != "armor":
		return false
	var piece := key.split("_")[-1]
	if not armor.has(piece):
		return false
	var old: String = armor[piece]
	armor[piece] = key
	slots[idx] = null
	if old != "":
		add_item(old, 1)
	return true

func armor_points() -> float:
	var pts := 0.0
	for piece in ARMOR_SLOTS:
		var k: String = armor[piece]
		if k != "":
			var t := int(GData.entry.get(k, {}).get("tier", 1))
			pts += 0.8 + float(t) * 0.6
	return pts

func set_offhand(idx: int) -> void:
	if idx < 0 or idx >= TOTAL_SLOTS or slots[idx] == null:
		return
	if offhand != "":
		add_item(offhand, 1)
	offhand = str(slots[idx]["key"])
	slots[idx] = null

# --- survival ------------------------------------------------------------

func diff() -> Dictionary:
	return DIFFICULTY.get(difficulty, DIFFICULTY["normal"])

func is_creative() -> bool:
	return mode == "creative"

func set_difficulty(d: String) -> void:
	if DIFFICULTY.has(d):
		difficulty = d

func damage(amount: float, ignore_armor := false) -> void:
	if dead or is_creative() or amount <= 0.0:
		return
	var dmg := amount
	if not ignore_armor and effects.has("stoneskin"):
		dmg *= 0.7
	elif not ignore_armor and armor_points() > 0.0:
		dmg *= clampf(1.0 - armor_points() * 0.04, 0.4, 1.0)
	health = maxf(0.0, health - dmg)
	if health <= 0.0:
		_die()

func _die() -> void:
	dead = true
	health = 0.0
	var items: Array = []
	for i in TOTAL_SLOTS:
		if slots[i] != null:
			items.append(slots[i].duplicate())
			slots[i] = null
	for piece in ARMOR_SLOTS:
		if armor[piece] != "":
			items.append({"key": armor[piece], "count": 1})
			armor[piece] = ""
	if offhand != "":
		items.append({"key": offhand, "count": 1})
		offhand = ""
	grave = {"items": items, "time_left": GRAVE_SECONDS, "pos": Vector3.ZERO}

func respawn() -> void:
	dead = false
	health = MAX_HEALTH
	hunger = maxf(hunger, 12.0)
	stamina = MAX_STAMINA
	air = DROWN_SECONDS
	hunger_timer = 0.0
	regen_timer = 0.0
	starve_timer = 0.0
	drown_timer = 0.0

func eat(key: String) -> bool:
	if not FOOD.has(key) or count(key) <= 0:
		return false
	if hunger >= MAX_HUNGER:
		return false
	remove_item(key, 1)
	hunger = minf(MAX_HUNGER, hunger + float(FOOD[key]))
	return true

func use_potion(key: String) -> bool:
	if count(key) <= 0:
		return false
	match key:
		"healing_potion":
			remove_item(key, 1)
			if not is_creative():
				health = minf(MAX_HEALTH, health + 6.0)
			return true
		"swiftness_potion", "leaping_potion", "strength_potion", "night_sight_potion", "water_breath_potion", "fireward_potion", "stoneskin_potion", "feather_potion":
			remove_item(key, 1)
			effects[key.replace("_potion", "")] = EFFECT_SECONDS
			return true
		"stamina_tonic":
			remove_item(key, 1)
			stamina = MAX_STAMINA
			effects["stamina_tonic"] = 120.0
			return true
	return false

func speed_multiplier(base: float) -> float:
	if effects.has("swiftness"):
		return base * 1.2
	return base

func jump_impulse(base: float) -> float:
	if effects.has("leaping"):
		return sqrt(2.0 * 30.0 * (1.25 + 0.5))
	return base

## Ticks hunger, health, stamina, drowning and effects.
## ctx: {underwater, sprinting, stamina_use (0..1 per s extra), on_ground}
func tick(dt: float, ctx: Dictionary = {}) -> void:
	# effects timers run even when dead? no
	if dead:
		return
	for k in effects.keys():
		effects[k] = float(effects[k]) - dt
		if float(effects[k]) <= 0.0:
			effects.erase(k)
	if is_creative():
		health = MAX_HEALTH
		hunger = MAX_HUNGER
		stamina = MAX_STAMINA
		air = DROWN_SECONDS
		return
	var d := diff()
	var sprinting: bool = bool(ctx.get("sprinting", false)) and stamina > 0.0
	# stamina
	if sprinting:
		stamina = maxf(0.0, stamina - 8.0 * dt)
		stamina_idle = 0.0
	else:
		stamina_idle += dt
		if stamina_idle >= 1.0:
			stamina = minf(MAX_STAMINA, stamina + 12.0 * dt)
	# hunger
	if float(d["hunger_speed"]) > 0.0:
		var drain := 1.0 / 40.0
		if sprinting:
			drain += 2.0
		hunger = maxf(0.0, hunger - drain * float(d["hunger_speed"]) * dt)
	# regen above 16 hunger
	if hunger > REGEN_HUNGER_MIN and health < MAX_HEALTH and health > 0.0:
		regen_timer += dt
		if regen_timer >= REGEN_INTERVAL:
			regen_timer -= REGEN_INTERVAL
			health = minf(MAX_HEALTH, health + 1.0)
	else:
		regen_timer = 0.0
	# starvation
	if hunger <= 0.0 and float(d["hunger_speed"]) > 0.0 and health > float(d["starve_floor"]):
		starve_timer += dt
		if starve_timer >= STARVE_INTERVAL:
			starve_timer -= STARVE_INTERVAL
			health = maxf(float(d["starve_floor"]), health - 1.0)
			if health <= 0.0:
				_die()
	else:
		starve_timer = 0.0
	# drowning
	if bool(ctx.get("underwater", false)) and not effects.has("water_breath"):
		air = maxf(0.0, air - dt)
		if air <= 0.0001:
			drown_timer += dt
			if drown_timer >= 1.0:
				drown_timer -= 1.0
				damage(2.0, true)
	else:
		air = DROWN_SECONDS
		drown_timer = 0.0
	# grave timer
	if not grave.is_empty():
		grave["time_left"] = float(grave["time_left"]) - dt

func take_grave_items() -> Array:
	if grave.is_empty():
		return []
	var out: Array = []
	for s in grave.get("items", []):
		var left := add_item(str(s["key"]), int(s["count"]))
		if left > 0:
			out.append({"key": str(s["key"]), "count": left})
	grave = {}
	return out

# --- saving --------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"health": health, "hunger": hunger, "stamina": stamina, "air": air, "difficulty": difficulty, "mode": mode,
		"hotbar_index": hotbar_index, "slots": slots.duplicate(true), "armor": armor.duplicate(), "offhand": offhand,
		"effects": effects.duplicate(), "grave": {"items": grave.get("items", []), "time_left": grave.get("time_left", 0.0), "pos": [grave.get("pos", Vector3.ZERO).x, grave.get("pos", Vector3.ZERO).y, grave.get("pos", Vector3.ZERO).z]} if not grave.is_empty() else {},
	}

func from_dict(d: Dictionary) -> void:
	reset()
	health = float(d.get("health", MAX_HEALTH))
	hunger = float(d.get("hunger", MAX_HUNGER))
	stamina = float(d.get("stamina", MAX_STAMINA))
	air = float(d.get("air", DROWN_SECONDS))
	difficulty = str(d.get("difficulty", "normal"))
	mode = str(d.get("mode", "survival"))
	hotbar_index = int(d.get("hotbar_index", 0))
	var sl: Array = d.get("slots", [])
	for i in range(mini(TOTAL_SLOTS, sl.size())):
		var s = sl[i]
		slots[i] = null if s == null else {"key": str(s["key"]), "count": int(s["count"])}
	var ar: Dictionary = d.get("armor", {})
	for piece in ARMOR_SLOTS:
		armor[piece] = str(ar.get(piece, ""))
	offhand = str(d.get("offhand", ""))
	var ef: Dictionary = d.get("effects", {})
	for k in ef.keys():
		effects[k] = float(ef[k])
	var g: Dictionary = d.get("grave", {})
	if not g.is_empty():
		var p: Array = g.get("pos", [0, 0, 0])
		grave = {"items": g.get("items", []), "time_left": float(g.get("time_left", 0.0)), "pos": Vector3(float(p[0]), float(p[1]), float(p[2]))}
