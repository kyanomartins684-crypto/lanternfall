package com.lanternfall.game

/**
 * Block catalog for the Android port. IDs, keys, names, hardness, tools, tiers, drops, light,
 * gravity and textures come from the Mac block list (see GameData.kt, generated from the Mac data).
 */
object Blocks {
    const val AIR = 0
    const val LOAM = 1
    const val MOSSTURF = 2
    const val GOLDTURF = 3
    const val CLAY = 4
    const val PEBBLE = 5
    const val SAND = 6
    const val FEN_MUD = 7
    const val SNOW = 8
    const val RIME_ICE = 9
    const val SLATE = 10
    const val CHALK = 11
    const val BASALT = 12
    const val CINDER = 13
    const val DEEP = 14
    const val WOOD = 15
    const val FEN_LOG = 16
    const val FROST_LOG = 17
    const val LEAVES = 19
    const val FEN_LEAVES = 21
    const val FROST_LEAVES = 23
    const val COAL_ORE = 41
    const val COPPER_ORE = 42
    const val IRON_ORE = 43
    const val SILVER_ORE = 44
    const val LUMEN = 45
    const val VOIDGLASS_ORE = 46
    const val WATER = 47
    const val LAVA = 48
    const val PLANKS = 49
    const val CUT_SLATE = 68
    const val SLATE_BRICK = 71
    const val GLASS = 80
    const val COPPER_BLOCK = 91
    const val IRON_BLOCK = 92
    const val SILVER_BLOCK = 93
    const val VOIDGLASS_BLOCK = 94
    const val WORKBENCH = 95
    const val KILN = 96
    const val FORGE = 97
    const val ANVIL = 98
    const val CRATE = 99
    const val TORCH = 101
    const val LANTERN = 102
    const val LAMP = 103
    const val BEACON = 107
    const val GRASS = MOSSTURF

    // Atlas geometry (pure constants so the mesher and offline test need no Android classes).
    const val TILE = GameData.TILE
    const val COLS = GameData.COLS
    const val ROWS = GameData.ROWS
    const val ATLAS_W = GameData.ATLAS_W
    const val ATLAS_H = GameData.ATLAS_H

    // Texture tiles in the 8 x 5 atlas.
    const val T_MOSS_TOP = 0
    const val T_MOSS_SIDE = 1
    const val T_LOAM = 2
    const val T_SLATE = 3
    const val T_SAND = 4
    const val T_LOG_SIDE = 5
    const val T_LOG_TOP = 6
    const val T_LEAVES = 7
    const val T_PLANKS = 8
    const val T_PEBBLE = 9
    const val T_SNOW = 10
    const val T_FEN_MUD = 11
    const val T_GOLD_TOP = 12
    const val T_WATER = 13
    const val T_COAL_ORE = 14
    const val T_COPPER_ORE = 15
    const val T_IRON_ORE = 16
    const val T_SILVER_ORE = 17
    const val T_LUMEN = 18
    const val T_VOID_ORE = 19
    const val T_RIME_ICE = 20
    const val T_CHALK = 21
    const val T_BASALT = 22
    const val T_CINDER = 23
    const val T_DEEP = 24
    const val T_TORCH = 25
    const val T_LANTERN = 26
    const val T_WORKBENCH = 27
    const val T_KILN = 28
    const val T_FORGE = 29
    const val T_CRATE = 30
    const val T_LAMP = 31
    const val T_ANVIL = 32
    const val T_CUT_SLATE = 33
    const val T_SLATE_BRICK = 34
    const val T_GOLD_SIDE = 35
    const val T_LAVA = 36
    const val T_COPPER_BLOCK = 37
    const val T_IRON_BLOCK = 38
    const val T_VOID_BLOCK = 39

    class Def(
        val id: Int, val key: String, val name: String, val hardness: Double, val tool: String,
        val minTier: Int, val drop: String, val light: Int, val solid: Boolean, val gravity: Boolean,
        val liquid: Boolean, val opaque: Boolean, val top: Int, val side: Int, val bottom: Int
    ) {
        val itemKey: String get() = "block:$key"
        val breakable: Boolean get() = id != AIR && hardness >= 0
    }

    private val fallback = Def(0, "air", "Air", -1.0, "none", 0, "", 0, false, false, false, false, 0, 0, 0)
    val defs: Array<Def> = Array(128) { fallback }
    val byKey: Map<String, Def>

    init {
        val map = HashMap<String, Def>()
        for (s in GameData.BLOCKS) {
            val d = Def(s.id, s.key, s.name, s.hardness, s.tool, s.minTier, s.drop, s.light, s.solid, s.gravity, s.liquid, s.opaque, s.top, s.side, s.bottom)
            defs[s.id] = d
            map[s.key] = d
        }
        byKey = map
    }

    val hotbar = intArrayOf(PLANKS, MOSSTURF, LOAM, SLATE, SAND, WOOD, LEAVES, PEBBLE, GLASS)

    fun def(id: Int): Def = if (id in defs.indices) defs[id] else fallback
    fun name(id: Int): String = def(id).name
    fun itemKey(id: Int): String = def(id).itemKey
    fun byItemKey(key: String): Int = if (key.startsWith("block:")) byKey[key.removePrefix("block:")]?.id ?: AIR else AIR

    /** Blocks the player collides with (water, lava, torches, lanterns and leaves do not block). */
    fun isSolidBlock(id: Int): Boolean = id != AIR && def(id).solid

    /** Full opaque cubes that hide the face of a neighbour. */
    fun isOpaque(id: Int): Boolean = id != AIR && def(id).opaque

    fun isLiquid(id: Int): Boolean = id == WATER || id == LAVA
    fun isReplaceable(id: Int): Boolean = id == AIR || id == WATER
    fun isGravity(id: Int): Boolean = id != AIR && def(id).gravity
    fun isStation(id: Int): Boolean = id == WORKBENCH || id == KILN || id == FORGE || id == ANVIL
}
