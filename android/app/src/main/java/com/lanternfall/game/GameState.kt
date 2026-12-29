package com.lanternfall.game

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

enum class GameMode(val title: String) { SURVIVAL("Survival"), CREATIVE("Creative"), PEACEFUL("Peaceful") }

/** One inventory stack. Durability is -1 for items without durability. */
class Stack(val key: String, var count: Int, var durability: Int = -1)

/** Player avatar look. Saved in the world and in app settings; drawn in third-person view. */
class AvatarStyle(
    var skinTone: Int = 2, var hairColor: Int = 1, var hairStyle: Int = 1,
    var shirtColor: Int = 0, var trouserColor: Int = 0, var face: Int = 0
) {
    companion object {
        val skinNames = arrayOf("Porcelain", "Light", "Tan", "Olive", "Brown", "Deep")
        val skinTones = arrayOf(
            floatArrayOf(0.96f, 0.83f, 0.74f), floatArrayOf(0.92f, 0.76f, 0.62f), floatArrayOf(0.86f, 0.68f, 0.52f),
            floatArrayOf(0.74f, 0.56f, 0.40f), floatArrayOf(0.58f, 0.40f, 0.28f), floatArrayOf(0.40f, 0.27f, 0.19f)
        )
        val hairNames = arrayOf("Black", "Chestnut", "Auburn", "Blond", "Copper", "Silver")
        val hairColors = arrayOf(
            floatArrayOf(0.12f, 0.10f, 0.09f), floatArrayOf(0.30f, 0.20f, 0.12f), floatArrayOf(0.52f, 0.26f, 0.14f),
            floatArrayOf(0.86f, 0.70f, 0.36f), floatArrayOf(0.74f, 0.34f, 0.16f), floatArrayOf(0.88f, 0.88f, 0.86f)
        )
        val hairStyleNames = arrayOf("Bald", "Short", "Long", "Bun", "Mohawk", "Fringe")
        val shirtNames = arrayOf("Blue", "Green", "Red", "Gold", "Purple", "Teal", "Grey", "Orange")
        val shirtColors = arrayOf(
            floatArrayOf(0.32f, 0.52f, 0.78f), floatArrayOf(0.30f, 0.60f, 0.38f), floatArrayOf(0.78f, 0.30f, 0.28f),
            floatArrayOf(0.86f, 0.68f, 0.28f), floatArrayOf(0.52f, 0.36f, 0.74f), floatArrayOf(0.24f, 0.62f, 0.64f),
            floatArrayOf(0.55f, 0.57f, 0.60f), floatArrayOf(0.88f, 0.50f, 0.24f)
        )
        val trouserNames = arrayOf("Charcoal", "Brown", "Navy", "Olive", "Denim", "Tan", "Maroon", "Black")
        val trouserColors = arrayOf(
            floatArrayOf(0.28f, 0.30f, 0.36f), floatArrayOf(0.42f, 0.30f, 0.20f), floatArrayOf(0.20f, 0.26f, 0.44f),
            floatArrayOf(0.38f, 0.42f, 0.24f), floatArrayOf(0.30f, 0.42f, 0.58f), floatArrayOf(0.66f, 0.54f, 0.38f),
            floatArrayOf(0.46f, 0.22f, 0.26f), floatArrayOf(0.14f, 0.14f, 0.16f)
        )
        val faceNames = arrayOf("Calm", "Smile", "Grin", "Wink")

        fun pick(list: Array<FloatArray>, i: Int): FloatArray = list[i.coerceIn(0, list.size - 1)]
        fun random(): AvatarStyle = AvatarStyle(
            (0 until skinTones.size).random(), (0 until hairColors.size).random(), (0 until hairStyleNames.size).random(),
            (0 until shirtColors.size).random(), (0 until trouserColors.size).random(), (0 until faceNames.size).random()
        )
        fun decode(s: String): AvatarStyle {
            val p = s.split("|")
            if (p.size < 6) return AvatarStyle()
            return AvatarStyle(p[0].toIntOrNull() ?: 2, p[1].toIntOrNull() ?: 1, p[2].toIntOrNull() ?: 1,
                p[3].toIntOrNull() ?: 0, p[4].toIntOrNull() ?: 0, p[5].toIntOrNull() ?: 0)
        }
    }
    val skin: FloatArray get() = pick(skinTones, skinTone)
    val hair: FloatArray get() = pick(hairColors, hairColor)
    val shirt: FloatArray get() = pick(shirtColors, shirtColor)
    val trouser: FloatArray get() = pick(trouserColors, trouserColor)
    fun copy(): AvatarStyle = AvatarStyle(skinTone, hairColor, hairStyle, shirtColor, trouserColor, face)
    fun encode(): String = "$skinTone|$hairColor|$hairStyle|$shirtColor|$trouserColor|$face"
}

/** 3D mob on the Android side: head, body and four legs drawn in the renderer; legs swing with phase. */
class Mob(var kind: Int, var x: Float, var y: Float, var z: Float, var yaw: Float, var health: Float) {
    var phase = 0f
    var moving = false
    var hurt = 0f
    var attackTimer = 0f
    var wanderTimer = 0f
    var dirX = 0f
    var dirZ = 0f
}

object Mobs {
    class Kind(val name: String, val maxHealth: Float, val halfWidth: Float, val height: Float, val hostile: Boolean, val damage: Float, val speed: Float, val flying: Boolean, val drops: String)
    val KINDS = arrayOf(
        Kind("Puffram", 30f, 0.7f, 1.1f, false, 0f, 1.4f, false, "cloth:2,leather:1"),
        Kind("Mosshog", 24f, 0.7f, 0.9f, false, 0f, 1.3f, false, "leather:1"),
        Kind("Lanternfly", 6f, 0.25f, 0.4f, false, 0f, 1.8f, true, "fiber:1"),
        Kind("Hollowling", 30f, 0.45f, 1.5f, true, 5f, 3.5f, false, "coal:1"),
        Kind("Mirejaw", 70f, 0.45f, 1.5f, true, 11f, 3.2f, false, "fiber:1"),
        Kind("Gloom Moth", 35f, 0.45f, 0.6f, true, 6f, 2.6f, true, "fiber:2"),
        Kind("Shardback", 90f, 0.45f, 1.5f, true, 12f, 2.6f, false, "slate_shard:2,raw_iron:1"),
        Kind("Rimewight", 80f, 0.8f, 2.2f, true, 9f, 2.6f, false, "block:rime_ice:2"),
        Kind("Cinder Ox", 160f, 1.3f, 2.4f, true, 18f, 3.0f, false, "coal:3,iron_ingot:1")
    )
    const val PUFFRAM = 0
    const val MOSSHOG = 1
    const val LANTERNFLY = 2
    const val HOLLOWLING = 3
    const val MIREJAW = 4
    const val GLOOM_MOTH = 5
    const val SHARDBACK = 6
    const val RIMEWIGHT = 7
    const val CINDER_OX = 8
}

data class BlockHit(val x: Int, val y: Int, val z: Int, val nx: Int, val ny: Int, val nz: Int, val id: Int)

enum class PlaceResult { NONE, PLACED, OPENED_CHEST, BLOCKED }

/** All gameplay state for one world. Pure Kotlin so the offline check can test it without Android. */
class GameState(val world: World, var name: String, val seed: Long, var mode: GameMode, val id: String, var filePath: String? = null) {
    companion object {
        const val EYE = 1.62f
        const val REACH = 5.0f
        const val DAY_LENGTH = 960f
        const val INV_SIZE = 36
        const val CHEST_SIZE = 27
        const val AUTOSAVE_SECONDS = 60f
        val ACHIEVEMENTS = arrayOf(
            "firstItem" to "First Light — gather your first item",
            "workbench" to "Workshop — place a Workbench",
            "firstTool" to "Toolmaker — craft a pick, axe or spade",
            "survivedNight" to "Night Watch — survive the night with a Workbench placed",
            "explorer" to "Wayfinder — explore 9 map chunks",
            "copper" to "Copper Age — smelt a copper ingot",
            "iron" to "Iron Age — smelt an iron ingot",
            "voidglass" to "Voidglass — smelt a voidglass ingot",
            "firstDeath" to "Darkest Hour — fall and wake at spawn",
            "firstBlock" to "Groundbreaker — break your first block"
        )
        val ITEMS: Map<String, GameData.ItemSpec> = GameData.ITEMS.associateBy { it.key }
        private val RECIPE_BY_ID: Map<String, GameData.RecipeSpec> = GameData.RECIPES.associateBy { it.id }

        fun pkey(x: Int, y: Int, z: Int): Long =
            ((x.toLong() and 0x3FFFFFFL) shl 38) or ((z.toLong() and 0x3FFFFFFL) shl 12) or (y.toLong() and 0xFFFL)
        fun pkx(k: Long): Int = ((k shr 38).toInt() shl 6) shr 6
        fun pky(k: Long): Int = (k and 0xFFFL).toInt()
        fun pkz(k: Long): Int = (((k shr 12).toInt() and 0x3FFFFFF) shl 6) shr 6
        fun chunkKey(cx: Int, cz: Int): Long = (cx.toLong() shl 32) xor (cz.toLong() and 0xFFFFFFFFL)

        fun newWorld(name: String, seed: Long, mode: GameMode, id: String, filePath: String? = null): GameState {
            val w = World(seed)
            val s = GameState(w, name, seed, mode, id, filePath)
            s.px = 0.5f; s.pz = 0.5f
            s.py = w.topSolidY(0, 0) + 1f
            return s
        }

        fun fromSave(world: World, text: String, id: String, filePath: String? = null): GameState {
            val lines = text.split("\n")
            fun field(prefix: String): String? = lines.firstOrNull { it.startsWith(prefix) }?.substring(prefix.length)
            val name = field("name=") ?: "Untitled World"
            val seed = field("seed=")?.toLongOrNull() ?: 12345L
            val mode = runCatching { GameMode.valueOf(field("mode=") ?: "SURVIVAL") }.getOrDefault(GameMode.SURVIVAL)
            val s = GameState(world, name, seed, mode, id, filePath)
            s.px = 0.5f; s.pz = 0.5f; s.py = world.topSolidY(0, 0) + 1f
            field("time=")?.split("|")?.let { p ->
                if (p.size >= 2) { s.dayTime = p[0].toFloatOrNull() ?: 0.25f; s.day = p[1].toIntOrNull() ?: 1 }
            }
            val editsRaw = field("edits=") ?: ""
            if (editsRaw.isNotEmpty()) for (e in editsRaw.split(";")) {
                val p = e.split(",")
                if (p.size == 4) {
                    val x = p[0].toIntOrNull() ?: continue; val y = p[1].toIntOrNull() ?: continue
                    val z = p[2].toIntOrNull() ?: continue; val bid = p[3].toIntOrNull() ?: continue
                    world.setBlock(x, y, z, bid)
                    s.edits[pkey(x, y, z)] = bid
                }
            }
            field("player=")?.split("|")?.let { p ->
                if (p.size >= 6) {
                    s.px = p[0].toFloatOrNull() ?: s.px; s.py = p[1].toFloatOrNull() ?: s.py; s.pz = p[2].toFloatOrNull() ?: s.pz
                    s.yaw = p[3].toFloatOrNull() ?: s.yaw; s.pitch = p[4].toFloatOrNull() ?: s.pitch
                    s.health = p[5].toFloatOrNull() ?: 100f
                }
            }
            field("avatar=")?.let { s.avatar = AvatarStyle.decode(it) }
            field("inv=")?.let { raw ->
                if (raw.isNotEmpty()) for (e in raw.split(";")) {
                    val p = e.split(",")
                    if (p.size == 4) {
                        val slot = p[0].toIntOrNull() ?: continue
                        if (slot in 0 until INV_SIZE && ITEMS.containsKey(p[1])) {
                            s.inventory[slot] = Stack(p[1], p[2].toIntOrNull() ?: 1, p[3].toIntOrNull() ?: -1)
                        }
                    }
                }
            }
            field("chests=")?.let { raw ->
                if (raw.isNotEmpty()) for (e in raw.split(";")) {
                    val p = e.split(",")
                    if (p.size == 7) {
                        val x = p[0].toIntOrNull() ?: continue; val y = p[1].toIntOrNull() ?: continue; val z = p[2].toIntOrNull() ?: continue
                        val slot = p[3].toIntOrNull() ?: continue
                        if (slot in 0 until CHEST_SIZE && ITEMS.containsKey(p[4])) {
                            val arr = s.chests.getOrPut(pkey(x, y, z)) { arrayOfNulls(CHEST_SIZE) }
                            arr[slot] = Stack(p[4], p[5].toIntOrNull() ?: 1, p[6].toIntOrNull() ?: -1)
                        }
                    }
                }
            }
            field("ach=")?.let { raw -> if (raw.isNotEmpty()) s.achievements.addAll(raw.split(",")) }
            field("visited=")?.let { raw -> if (raw.isNotEmpty()) for (v in raw.split(",")) v.toLongOrNull()?.let { s.visitedChunks.add(it) } }
            return s
        }
    }

    // Time (0.25 = noon, 0.78 = night; a full day is 16 minutes like the Mac clock).
    var dayTime = 0.25f
    var day = 1

    // Player (px, py, pz is the feet position; the eye is EYE above it).
    var px = 0.5f; var py = 70f; var pz = 0.5f
    var yaw = 0.15f; var pitch = -0.20f
    var vy = 0f; var onGround = false
    var health = 100f
    var flying = false
    var avatar = AvatarStyle()
    var thirdPerson = false
    @Volatile var paused = false

    // Input set by the HUD.
    @Volatile var moveX = 0f
    @Volatile var moveZ = 0f
    @Volatile var jumpQueued = false
    @Volatile var breakHeld = false
    @Volatile var placeQueued = false
    private val lookLock = Any()
    private var lookDx = 0f; private var lookDy = 0f

    // Inventory and world state.
    val inventory = arrayOfNulls<Stack>(INV_SIZE)
    var selectedSlot = 0
    val chests = HashMap<Long, Array<Stack?>>()
    val edits = HashMap<Long, Int>()
    val flowing = HashMap<Long, Int>()
    private val fluidQueue = ArrayDeque<Long>()
    private val gravityQueue = ArrayDeque<Long>()
    val achievements = LinkedHashSet<String>()
    val visitedChunks = HashSet<Long>()
    val mobs = ArrayList<Mob>()
    val toasts = ArrayList<Pair<String, Float>>()

    // Mining / target state read by the HUD and renderer.
    var breakProgress = 0f
    var breakTarget: BlockHit? = null
    var lookTarget: BlockHit? = null
    var pendingChest: Long = -1L
    var lastPlace: PlaceResult = PlaceResult.NONE
    var steps = 0f
    var autosaveTimer = 0f
    var hurtFlash = 0f
    var onBreak: ((Int) -> Unit)? = null
    var onPlace: (() -> Unit)? = null
    var onHurt: (() -> Unit)? = null

    private var fluidTimer = 0f
    private var gravityTimer = 0f
    private var mobTimer = 0f
    private var fallStartY = 0f
    private var wasOnGround = false
    private var regenTimer = 0f
    private var jumpCooldown = 0f
    private var initializedMobs = false
    private var lastChunkKey = Long.MIN_VALUE

    // MARK: Basics

    fun eyeY(): Float = py + EYE
    fun lookX(): Float = -sin(yaw) * cos(pitch)
    fun lookY(): Float = sin(pitch)
    fun lookZ(): Float = -cos(yaw) * cos(pitch)

    fun daylight(): Float {
        val s = sin(dayTime * 2.0 * Math.PI).toFloat()
        val t = ((s + 0.10f) / 0.40f).coerceIn(0f, 1f)
        return t * t * (3 - 2 * t)
    }

    fun isNight(): Boolean = daylight() < 0.25f

    fun addLook(dx: Float, dy: Float) {
        synchronized(lookLock) { lookDx += dx; lookDy += dy }
    }

    fun toast(text: String) {
        toasts.add(text to 3.5f)
        if (toasts.size > 4) toasts.removeAt(0)
    }

    fun selectedStack(): Stack? = inventory[selectedSlot]

    fun selectedItem(): GameData.ItemSpec? = selectedStack()?.let { ITEMS[it.key] }

    fun itemName(key: String): String = ITEMS[key]?.name ?: key
    fun itemStackSize(key: String): Int = ITEMS[key]?.stack ?: 64
    fun isBlockItem(key: String): Boolean = key.startsWith("block:") && Blocks.byKey.containsKey(key.removePrefix("block:"))

    // MARK: Inventory

    fun countOf(key: String): Int = inventory.sumOf { if (it != null && it.key == key) it.count else 0 }

    /** Adds items; returns how many did not fit. */
    fun give(key: String, count: Int): Int {
        val spec = ITEMS[key] ?: return count
        var left = count
        val maxStack = spec.stack.coerceAtLeast(1)
        if (spec.kind == "tool" || maxStack == 1) {
            for (i in 0 until INV_SIZE) {
                if (left <= 0) break
                if (inventory[i] == null) {
                    inventory[i] = Stack(key, 1, spec.durability)
                    left--
                }
            }
        } else {
            // Fill existing stacks first.
            for (i in 0 until INV_SIZE) {
                if (left <= 0) break
                val st = inventory[i]
                if (st != null && st.key == key && st.count < maxStack) {
                    val add = min(left, maxStack - st.count)
                    st.count += add; left -= add
                }
            }
            for (i in 0 until INV_SIZE) {
                if (left <= 0) break
                if (inventory[i] == null) {
                    val add = min(left, maxStack)
                    inventory[i] = Stack(key, add, -1)
                    left -= add
                }
            }
        }
        if (left < count) markAchievement("firstItem")
        return left
    }

    fun removeItem(key: String, count: Int): Boolean {
        if (countOf(key) < count) return false
        var left = count
        for (i in INV_SIZE - 1 downTo 0) {
            if (left <= 0) break
            val st = inventory[i] ?: continue
            if (st.key == key) {
                val take = min(left, st.count)
                st.count -= take; left -= take
                if (st.count <= 0) inventory[i] = null
            }
        }
        return true
    }

    fun consumeSelected(n: Int) {
        if (mode == GameMode.CREATIVE) return
        val st = selectedStack() ?: return
        st.count -= n
        if (st.count <= 0) inventory[selectedSlot] = null
    }

    // MARK: Achievements

    fun markAchievement(id: String) {
        if (achievements.add(id)) {
            val title = ACHIEVEMENTS.firstOrNull { it.first == id }?.second ?: id
            toast("★ " + title.substringBefore(" — "))
        }
    }

    private fun checkAchievements() {
        if (countOf("copper_ingot") > 0) markAchievement("copper")
        if (countOf("iron_ingot") > 0) markAchievement("iron")
        if (countOf("voidglass_ingot") > 0) markAchievement("voidglass")
        if (visitedChunks.size >= 9) markAchievement("explorer")
        if (isNight() && countOf("block:workbench") > 0) markAchievement("workbench")
    }

    // MARK: Mining and building

    fun heldToolTier(): Int = selectedItem()?.takeIf { it.kind == "tool" }?.tier ?: 0

    fun canHarvest(def: Blocks.Def): Boolean {
        if (mode == GameMode.CREATIVE) return true
        if (def.minTier <= 0) return true
        val tool = selectedItem()
        return tool != null && tool.kind == "tool" && tool.tier >= def.minTier && tool.toolKind == def.tool
    }

    /** Mining speed for the held tool; same rules as the Mac updateMining. */
    fun miningSpeed(def: Blocks.Def): Float {
        val tool = selectedItem()
        val correct = tool != null && tool.kind == "tool" && tool.toolKind == def.tool
        if (correct && tool != null) return tool.speed.coerceAtLeast(1f)
        if (def.tool != "none" && def.minTier > 0) return 0.35f
        return 1f
    }

    /** Seconds needed to break one block with the current tool (0 in creative). */
    fun breakSeconds(def: Blocks.Def): Float {
        if (mode == GameMode.CREATIVE) return 0f
        if (!def.breakable) return Float.MAX_VALUE
        return max(0.05f, def.hardness.toFloat()) / miningSpeed(def)
    }

    fun raycast(maxDist: Float): BlockHit? {
        val dx = lookX(); val dy = lookY(); val dz = lookZ()
        val ox = px; val oy = eyeY(); val oz = pz
        var bx = floor(ox).toInt(); var by = floor(oy).toInt(); var bz = floor(oz).toInt()
        val stepX = if (dx > 0) 1 else -1
        val stepY = if (dy > 0) 1 else -1
        val stepZ = if (dz > 0) 1 else -1
        val tDeltaX = if (dx == 0f) 1e30f else abs(1f / dx)
        val tDeltaY = if (dy == 0f) 1e30f else abs(1f / dy)
        val tDeltaZ = if (dz == 0f) 1e30f else abs(1f / dz)
        var tMaxX = if (dx == 0f) 1e30f else ((if (dx > 0) (bx + 1 - ox) else (ox - bx)) * tDeltaX)
        var tMaxY = if (dy == 0f) 1e30f else ((if (dy > 0) (by + 1 - oy) else (oy - by)) * tDeltaY)
        var tMaxZ = if (dz == 0f) 1e30f else ((if (dz > 0) (bz + 1 - oz) else (oz - bz)) * tDeltaZ)
        var nx = 0; var ny = 0; var nz = 0
        var t = 0f
        while (t <= maxDist) {
            val id = world.blockAt(bx, by, bz)
            if (id != Blocks.AIR && !Blocks.isLiquid(id) && id != Blocks.TORCH && defIsTargetable(id)) return BlockHit(bx, by, bz, nx, ny, nz, id)
            if (tMaxX < tMaxY) {
                if (tMaxX < tMaxZ) { bx += stepX; t = tMaxX; tMaxX += tDeltaX; nx = -stepX; ny = 0; nz = 0 }
                else { bz += stepZ; t = tMaxZ; tMaxZ += tDeltaZ; nx = 0; ny = 0; nz = -stepZ }
            } else {
                if (tMaxY < tMaxZ) { by += stepY; t = tMaxY; tMaxY += tDeltaY; nx = 0; ny = -stepY; nz = 0 }
                else { bz += stepZ; t = tMaxZ; tMaxZ += tDeltaZ; nx = 0; ny = 0; nz = -stepZ }
            }
        }
        return null
    }

    private fun defIsTargetable(id: Int): Boolean = Blocks.def(id).breakable

    /** Index of the mob under the crosshair within [maxDist], or -1. */
    fun raycastMob(maxDist: Float): Int {
        val dx = lookX(); val dy = lookY(); val dz = lookZ()
        val ox = px; val oy = eyeY(); val oz = pz
        var best = -1; var bestT = maxDist
        for (i in mobs.indices) {
            val m = mobs[i]
            val k = Mobs.KINDS[m.kind]
            val t = (m.x - ox) * dx + (m.y + k.height * 0.5f - oy) * dy + (m.z - oz) * dz
            if (t < 0f || t > bestT) continue
            val cx = ox + dx * t; val cy = oy + dy * t; val cz = oz + dz * t
            val r = max(k.halfWidth, 0.45f)
            if (hypot(cx - m.x, cz - m.z) <= r && cy >= m.y && cy <= m.y + k.height + 0.3f) {
                best = i; bestT = t
            }
        }
        return best
    }

    /** Called when the player presses the Break button: attacks a mob under the crosshair if there is one. */
    fun pressBreak() {
        val mi = raycastMob(3.6f)
        if (mi >= 0) {
            attackMob(mi)
            return
        }
        breakHeld = true
    }

    fun releaseBreak() { breakHeld = false }

    fun attackMob(index: Int) {
        if (index !in mobs.indices) return
        val m = mobs[index]
        val base = 4f + heldToolTier() * 2f
        m.health -= base
        m.hurt = 0.25f
        val dx = m.x - px; val dz = m.z - pz
        val d = max(0.001f, hypot(dx, dz))
        val nx = m.x + dx / d * 0.35f; val nz = m.z + dz / d * 0.35f
        val g = world.topSolidY(floor(nx).toInt(), floor(nz).toInt())
        if (abs(g + 1f - m.y) <= 1.5f) { m.x = nx; m.z = nz; m.y = g + 1f }
        if (m.health <= 0f) {
            val k = Mobs.KINDS[m.kind]
            if (k.drops.isNotEmpty()) for (dstr in k.drops.split(",")) {
                val parts = dstr.split(":")
                val key = parts[0]; val cnt = parts.getOrNull(1)?.toIntOrNull() ?: 1
                if (ITEMS.containsKey(key)) give(key, cnt)
            }
            mobs.removeAt(index)
        }
    }

    fun place(): PlaceResult {
        val hit = raycast(REACH) ?: return PlaceResult.NONE.also { lastPlace = it }
        // Stations and crates are used with the same button.
        if (hit.id == Blocks.CRATE) {
            pendingChest = pkey(hit.x, hit.y, hit.z)
            return PlaceResult.OPENED_CHEST.also { lastPlace = it }
        }
        val st = selectedStack()
        val spec = st?.let { ITEMS[it.key] }
        if (st == null || spec == null || spec.kind != "block" || spec.blockId < 0) return PlaceResult.NONE.also { lastPlace = it }
        val tx = hit.x + hit.nx; val ty = hit.y + hit.ny; val tz = hit.z + hit.nz
        if (ty < 1 || ty >= world.worldHeight) return PlaceResult.NONE.also { lastPlace = it }
        if (!Blocks.isReplaceable(world.blockAt(tx, ty, tz))) return PlaceResult.BLOCKED.also { lastPlace = it }
        // Do not place inside the player.
        val pMinY = floor(py).toInt(); val pMaxY = floor(py + 1.8f).toInt()
        if (tx == floor(px).toInt() && tz == floor(pz).toInt() && ty in pMinY..pMaxY && Blocks.isSolidBlock(spec.blockId)) {
            return PlaceResult.BLOCKED.also { lastPlace = it }
        }
        setWorldBlock(tx, ty, tz, spec.blockId)
        if (spec.blockId == Blocks.CRATE) chests[pkey(tx, ty, tz)] = arrayOfNulls(CHEST_SIZE)
        if (spec.blockId == Blocks.WORKBENCH) markAchievement("workbench")
        consumeSelected(1)
        onPlace?.invoke()
        return PlaceResult.PLACED.also { lastPlace = it }
    }

    /** Writes a block, records it for saving, and queues fluid and gravity updates around it. */
    fun setWorldBlock(x: Int, y: Int, z: Int, id: Int) {
        world.setBlock(x, y, z, id)
        edits[pkey(x, y, z)] = id
        enqueueAround(x, y, z)
        if (id == Blocks.WATER && flowing.containsKey(pkey(x, y, z))) { /* placed water is a source */ }
        if (id != Blocks.WATER) flowing.remove(pkey(x, y, z))
    }

    private fun enqueueAround(x: Int, y: Int, z: Int) {
        for (dy in -1..1) for (dz in -1..1) for (dx in -1..1) {
            val nx = x + dx; val ny = y + dy; val nz = z + dz
            fluidQueue.add(pkey(nx, ny, nz) )
            gravityQueue.add(pkey(nx, ny, nz))
        }
        fluidQueue.add(pkey(x, y + 1, z))
        fluidQueue.add(pkey(x, y - 1, z))
    }

    private fun breakBlockAt(hit: BlockHit) {
        val def = Blocks.def(hit.id)
        val harvest = canHarvest(def)
        val key = pkey(hit.x, hit.y, hit.z)
        val chest = if (hit.id == Blocks.CRATE) chests.remove(key) else null
        setWorldBlock(hit.x, hit.y, hit.z, Blocks.AIR)
        markAchievement("firstBlock")
        if (mode != GameMode.CREATIVE) {
            val st = selectedStack()
            val spec = st?.let { ITEMS[it.key] }
            if (st != null && spec != null && spec.durability > 0) {
                if (st.durability < 0) st.durability = spec.durability
                st.durability -= 1
                if (st.durability <= 0) {
                    toast("Your ${spec.name} broke.")
                    inventory[selectedSlot] = null
                }
            }
        }
        if (harvest) {
            if (def.drop.isNotEmpty()) {
                val dropKey = def.drop.removePrefix("item:")
                if (ITEMS.containsKey(dropKey)) give(dropKey, 1)
            }
        }
        if (chest != null) for (st in chest) if (st != null) {
            val left = give(st.key, st.count)
            if (left > 0) toast("Inventory full; some loot was lost.")
        }
        onBreak?.invoke(hit.id)
    }

    // MARK: Fluids and falling blocks

    private fun scheduleFluid(x: Int, y: Int, z: Int) {
        fluidQueue.add(pkey(x, y, z))
    }

    private fun tickGravity(limit: Int) {
        var n = 0
        while (gravityQueue.isNotEmpty() && n < limit) {
            n++
            val k = gravityQueue.removeFirst()
            val x = pkx(k); val y = pky(k); val z = pkz(k)
            val id = world.blockAt(x, y, z)
            if (id == Blocks.AIR || !Blocks.isGravity(id) || y <= 1) continue
            val below = world.blockAt(x, y - 1, z)
            if (below == Blocks.AIR || below == Blocks.WATER) {
                setWorldBlock(x, y, z, Blocks.AIR)
                setWorldBlock(x, y - 1, z, id)
                gravityQueue.add(pkey(x, y + 1, z))
                gravityQueue.add(pkey(x, y - 1, z))
                for (dx in -1..1) for (dz in -1..1) gravityQueue.add(pkey(x + dx, y - 1, z + dz))
            }
        }
    }

    private fun tickWater(limit: Int) {
        var n = 0
        while (fluidQueue.isNotEmpty() && n < limit) {
            n++
            val k = fluidQueue.removeFirst()
            val x = pkx(k); val y = pky(k); val z = pkz(k)
            if (y < 1 || y >= world.worldHeight) continue
            val id = world.blockAt(x, y, z)
            if (id == Blocks.WATER) {
                val lvl = flowing[k] ?: 0
                if (lvl > 0) {
                    var fed = world.blockAt(x, y + 1, z) == Blocks.WATER
                    if (!fed) {
                        for ((dx, dz) in HORIZ) {
                            if (world.blockAt(x + dx, y, z + dz) == Blocks.WATER) {
                                val nl = flowing[pkey(x + dx, y, z + dz)] ?: 0
                                if ((lvl == 1 && nl == 0) || nl == lvl - 1) { fed = true; break }
                            }
                        }
                    }
                    if (!fed) {
                        setWorldBlock(x, y, z, Blocks.AIR)
                        continue
                    }
                    spreadWater(x, y, z, lvl)
                } else {
                    spreadWater(x, y, z, 0)
                }
            } else if (id == Blocks.AIR) {
                // Falling column first.
                if (world.blockAt(x, y + 1, z) == Blocks.WATER) {
                    val above = flowing[pkey(x, y + 1, z)] ?: 0
                    if (above + 1 <= 3 || above == 0) {
                        flowing[k] = 1
                        setWorldBlock(x, y, z, Blocks.WATER)
                        continue
                    }
                }
                // Sideways spread from a nearby source or flowing cell, if supported.
                val below = world.blockAt(x, y - 1, z)
                if (!(Blocks.isSolidBlock(below) || below == Blocks.WATER)) continue
                var best = 99
                for ((dx, dz) in HORIZ) {
                    if (world.blockAt(x + dx, y, z + dz) == Blocks.WATER) {
                        val nl = (flowing[pkey(x + dx, y, z + dz)] ?: 0) + 1
                        if (nl < best) best = nl
                    }
                }
                if (best <= 3) {
                    flowing[k] = best
                    setWorldBlock(x, y, z, Blocks.WATER)
                }
            }
        }
    }

    private fun spreadWater(x: Int, y: Int, z: Int, lvl: Int) {
        if (y <= 1) return
        val below = world.blockAt(x, y - 1, z)
        if (below == Blocks.AIR) scheduleFluid(x, y - 1, z)
        if (lvl >= 3) return
        for ((dx, dz) in HORIZ) {
            val nx = x + dx; val nz = z + dz
            val nid = world.blockAt(nx, y, nz)
            if (nid == Blocks.AIR) scheduleFluid(nx, y, nz)
            else if (nid == Blocks.WATER) {
                val nl = flowing[pkey(nx, y, nz)] ?: 0
                if (nl > lvl + 1) scheduleFluid(nx, y, nz)
            }
        }
    }

    // MARK: Player movement

    private fun solidAt(x: Float, y: Float, z: Float): Boolean =
        Blocks.isSolidBlock(world.blockAt(floor(x).toInt(), floor(y).toInt(), floor(z).toInt()))

    private fun collides(nx: Float, ny: Float, nz: Float): Boolean {
        val minX = floor(nx - 0.3f).toInt(); val maxX = floor(nx + 0.3f).toInt()
        val minY = floor(ny + 0.001f).toInt(); val maxY = floor(ny + 1.79f).toInt()
        val minZ = floor(nz - 0.3f).toInt(); val maxZ = floor(nz + 0.3f).toInt()
        for (x in minX..maxX) for (y in minY..maxY) for (z in minZ..maxZ) {
            if (Blocks.isSolidBlock(world.blockAt(x, y, z))) return true
        }
        return false
    }

    private fun movePlayer(dt: Float) {
        val speed = if (flying) 8f else 4.2f
        val cy = cos(yaw); val sy = sin(yaw)
        val fx = -sy; val fz = -cy
        val rx = cy; val rz = -sy
        val vx = (fx * moveZ + rx * moveX) * speed
        val vz = (fz * moveZ + rz * moveX) * speed
        val moving = abs(moveX) > 0.05f || abs(moveZ) > 0.05f
        if (flying) {
            val up = (if (jumpQueued) 1f else 0f) - if (moveZ < -0.5f && false) 1f else 0f
            vy = if (jumpQueued) 4.5f else -1.5f
            jumpQueued = false
            moveAxis(vx * dt, 0f, 0f, 0)
            moveAxis(0f, vy * dt, 0f, 1)
            moveAxis(0f, 0f, vz * dt, 2)
            return
        }
        if (moving) steps += dt * 1.8f
        vy -= 18f * dt
        if (jumpQueued && onGround) { vy = 7.2f; onGround = false; fallStartY = py }
        jumpQueued = false
        moveAxis(vx * dt, 0f, 0f, 0)
        moveAxis(0f, vy * dt, 0f, 1)
        moveAxis(0f, 0f, vz * dt, 2)
        if (py < -10f) { respawn(false) }
    }

    private fun moveAxis(dx: Float, dy: Float, dz: Float, axis: Int) {
        if (axis == 1) {
            val ny = py + dy
            if (!collides(px, ny, pz)) { py = ny }
            else {
                if (dy < 0f) {
                    val dist = fallStartY - py
                    onGround = true
                    if (dist > 3.5f) damage((dist - 3f) * 2.5f)
                    py = floor(py).toFloat().let { if (collides(px, it + 1.001f, pz)) it + 1f else py }
                }
                vy = 0f
            }
            return
        }
        val nx = if (axis == 0) px + dx else px
        val nz = if (axis == 2) pz + dz else pz
        if (!collides(nx, py, nz)) { px = nx; pz = nz }
        else if (onGround && !collides(nx, py + 1.05f, nz) && Blocks.isSolidBlock(world.blockAt(floor(nx).toInt(), floor(py + 1f).toInt(), floor(nz).toInt()))) {
            // Step up one block like the Mac player.
            py += 1.0f; px = nx; pz = nz
        }
    }

    fun damage(amount: Float) {
        if (mode == GameMode.CREATIVE || amount <= 0f) return
        health -= amount
        hurtFlash = 0.4f
        onHurt?.invoke()
        if (health <= 0f) respawn(true)
    }

    fun respawn(died: Boolean) {
        if (died) {
            markAchievement("firstDeath")
            toast("You wake at the camp.")
        }
        px = 0.5f; pz = 0.5f
        py = world.topSolidY(0, 0) + 1f
        vy = 0f; health = 100f; fallStartY = py; onGround = false
    }

    // MARK: Mobs

    private fun spawnInitialMobs() {
        if (initializedMobs) return
        initializedMobs = true
        val friendly = arrayOf(
            Mobs.PUFFRAM to floatArrayOf(7f, 5f), Mobs.PUFFRAM to floatArrayOf(10f, 3f),
            Mobs.MOSSHOG to floatArrayOf(-6f, 6f), Mobs.MOSSHOG to floatArrayOf(-8f, 4f),
            Mobs.LANTERNFLY to floatArrayOf(3f, -4f), Mobs.LANTERNFLY to floatArrayOf(-4f, -5f)
        )
        for ((kind, p) in friendly) {
            val x = p[0]; val z = p[1]
            val y = world.topSolidY(floor(x).toInt(), floor(z).toInt()) + 1f
            mobs.add(Mob(kind, x, y, z, (kind * 73 % 360) * 0.0174f, Mobs.KINDS[kind].maxHealth))
        }
    }

    private fun tickMobs(dt: Float) {
        spawnInitialMobs()
        mobTimer -= dt
        if (mobTimer <= 0f) {
            mobTimer = 2.5f
            if (mobs.size < 16) trySpawnMob()
        }
        val night = isNight()
        var i = 0
        while (i < mobs.size) {
            val m = mobs[i]
            val k = Mobs.KINDS[m.kind]
            if (m.hurt > 0f) m.hurt -= dt
            if (m.attackTimer > 0f) m.attackTimer -= dt
            val dx = px - m.x; val dz = pz - m.z
            val dist = hypot(dx, dz)
            if (dist > 72f) { mobs.removeAt(i); continue }
            val hostileActive = k.hostile && mode != GameMode.PEACEFUL && (night || dist < 6f)
            var moved = false
            var speed = k.speed
            if (hostileActive && dist > 0.01f) {
                // Chase the player.
                m.yaw = kotlin.math.atan2(dx, -dz)
                if (dist > 1.4f) {
                    moved = moveMob(m, dx / dist * speed * dt, dz / dist * speed * dt)
                }
                if (dist <= 2.2f && m.attackTimer <= 0f) {
                    m.attackTimer = 1.4f
                    damage(k.damage)
                }
            } else {
                m.wanderTimer -= dt
                if (m.wanderTimer <= 0f) {
                    m.wanderTimer = 1.8f + (m.kind * 37 % 20) * 0.1f
                    val a = ((m.x * 13f + m.z * 7f + m.phase * 3f + day * 5f) * 1.7f) % 6.283f
                    m.dirX = cos(a); m.dirZ = sin(a)
                }
                if (!k.flying) {
                    moved = moveMob(m, m.dirX * k.speed * 0.45f * dt, m.dirZ * k.speed * 0.45f * dt)
                    if (!moved) m.wanderTimer = min(m.wanderTimer, 0f)
                } else {
                    m.x += m.dirX * k.speed * 0.5f * dt; m.z += m.dirZ * k.speed * 0.5f * dt
                    moved = true
                    m.yaw = kotlin.math.atan2(m.dirX, -m.dirZ)
                }
            }
            m.moving = moved
            if (moved) m.phase += dt * (6f + speed * 1.6f)
            if (k.flying) {
                val gy = world.topSolidY(floor(m.x).toInt(), floor(m.z).toInt())
                val hover = if (hostileActive) 2.4f else 1.6f
                m.y += ((gy + 1f + hover + sin(m.phase * 0.5f) * 0.25f) - m.y) * min(1f, dt * 6f)
            }
            i++
        }
    }

    private fun moveMob(m: Mob, dx: Float, dz: Float): Boolean {
        val nx = m.x + dx; val nz = m.z + dz
        val gx = floor(nx).toInt(); val gz = floor(nz).toInt()
        val ground = world.topSolidY(gx, gz)
        val targetY = ground + 1f
        if (abs(targetY - m.y) > 1.2f) return false
        if (Blocks.isSolidBlock(world.blockAt(gx, ground + 2, gz))) return false
        val idBelow = world.blockAt(gx, ground, gz)
        if (idBelow == Blocks.WATER || idBelow == Blocks.LAVA) return false
        m.x = nx; m.z = nz
        m.y += (targetY - m.y) * min(1f, 10f * 0.016f)
        m.yaw = kotlin.math.atan2(dx, -dz)
        return true
    }

    private fun trySpawnMob() {
        val night = isNight()
        val angle = (mobs.size * 2.399f + day * 0.7f + steps * 0.11f)
        val r = 10f + (mobs.size * 37 % 14)
        val sx = floor(px + cos(angle) * r).toInt(); val sz = floor(pz + sin(angle) * r).toInt()
        val top = world.topSolidY(sx, sz)
        if (top <= 0 || top >= world.worldHeight - 3) return
        val above = world.blockAt(sx, top + 1, sz)
        if (above != Blocks.AIR) return
        if (world.blockAt(sx, top + 2, sz) != Blocks.AIR) return
        val surf = world.blockAt(sx, top, sz)
        if (surf == Blocks.WATER || surf == Blocks.SAND || surf == Blocks.SNOW || surf == Blocks.RIME_ICE) {
            if (!night) return
        }
        val hostile = night && mode != GameMode.PEACEFUL
        val kind = if (hostile) {
            when ((mobs.size * 5 + day) % 4) { 0 -> Mobs.HOLLOWLING; 1 -> Mobs.MIREJAW; 2 -> Mobs.GLOOM_MOTH; else -> Mobs.HOLLOWLING }
        } else {
            when (mobs.size % 3) { 0 -> Mobs.PUFFRAM; 1 -> Mobs.MOSSHOG; else -> Mobs.LANTERNFLY }
        }
        val m = Mob(kind, sx + 0.5f, top + 1f, sz + 0.5f, angle, Mobs.KINDS[kind].maxHealth)
        mobs.add(m)
    }

    // MARK: Main step

    fun step(dt: Float) {
        val ldx: Float; val ldy: Float
        synchronized(lookLock) { ldx = lookDx; ldy = lookDy; lookDx = 0f; lookDy = 0f }
        yaw -= ldx * 0.0035f
        pitch = (pitch - ldy * 0.0035f).coerceIn(-1.45f, 1.45f)

        // Clock.
        val prevTime = dayTime
        dayTime += dt / DAY_LENGTH
        if (dayTime >= 1f) { dayTime -= 1f; day++ }
        if (prevTime < 0.75f && dayTime >= 0.75f) {
            // Survived the middle of the night.
            if (mode != GameMode.CREATIVE) markAchievement("survivedNight")
        }

        if (hurtFlash > 0f) hurtFlash -= dt
        if (jumpQueued) { jumpQueued = true }
        if (!paused) movePlayer(dt)
        if (onGround && !wasOnGround) { fallStartY = py }
        if (!onGround && vy > 0f) fallStartY = max(fallStartY, py)
        if (py > fallStartY) fallStartY = py
        wasOnGround = onGround

        // Mining and placement.
        lookTarget = raycast(REACH)
        if (breakHeld && mode != GameMode.CREATIVE) {
            val hit = lookTarget
            if (hit == null || !Blocks.def(hit.id).breakable) { breakProgress = 0f; breakTarget = null }
            else {
                val t = breakTarget
                if (t == null || t.x != hit.x || t.y != hit.y || t.z != hit.z) {
                    breakTarget = hit; breakProgress = 0f
                }
                val def = Blocks.def(hit.id)
                breakProgress += dt * miningSpeed(def) / max(0.05f, def.hardness.toFloat())
                if (breakProgress >= 1f) {
                    breakBlockAt(hit)
                    breakProgress = 0f; breakTarget = null
                }
            }
        } else if (breakHeld && mode == GameMode.CREATIVE) {
            val hit = lookTarget
            if (hit != null && Blocks.def(hit.id).breakable) {
                val t = breakTarget
                if (t == null || t.x != hit.x || t.y != hit.y || t.z != hit.z) { breakTarget = hit; breakProgress = 0f }
                breakProgress += dt * 12f
                if (breakProgress >= 1f) { breakBlockAt(hit); breakProgress = 0f; breakTarget = null }
            } else { breakProgress = 0f; breakTarget = null }
        } else {
            breakProgress = 0f; breakTarget = null
        }
        if (placeQueued) { placeQueued = false; place() }

        // Fluids and falling sand at a fixed tick.
        fluidTimer += dt
        if (fluidTimer >= 0.12f) {
            fluidTimer = 0f
            tickWater(160)
            tickGravity(48)
        }

        tickMobs(dt)

        // Slow regeneration when not hurt recently.
        if (mode != GameMode.CREATIVE && health < 100f && health > 0f) {
            regenTimer += dt
            if (regenTimer >= 4f) { regenTimer = 0f; health = min(100f, health + 1f) }
        }

        // Visited chunks (map exploration achievement).
        val ck = chunkKey(Math.floorDiv(floor(px).toInt(), 32), Math.floorDiv(floor(pz).toInt(), 32))
        if (ck != lastChunkKey) { lastChunkKey = ck; visitedChunks.add(ck); checkAchievements() }

        // Toasts fade.
        var ti = 0
        while (ti < toasts.size) {
            val t = toasts[ti]
            val left = t.second - dt
            if (left <= 0f) toasts.removeAt(ti) else { toasts[ti] = t.first to left; ti++ }
        }

        autosaveTimer += dt
    }

    // MARK: Crafting

    fun stationNearby(station: String): Boolean {
        if (station == "hand") return true
        val want = when (station) {
            "workbench" -> Blocks.WORKBENCH
            "kiln" -> Blocks.KILN
            "forge" -> Blocks.FORGE
            "anvil" -> Blocks.ANVIL
            else -> return false
        }
        val bx = floor(px).toInt(); val by = floor(py).toInt(); val bz = floor(pz).toInt()
        for (x in (bx - 4)..(bx + 4)) for (y in (by - 3)..(by + 4)) for (z in (bz - 4)..(bz + 4)) {
            if (world.blockAt(x, y, z) == want) return true
        }
        return false
    }

    fun canCraft(r: GameData.RecipeSpec): Boolean {
        if (!stationNearby(r.station)) return false
        for (input in r.inputs) {
            if (countOf(input.first) < input.second) return false
        }
        return true
    }

    fun craft(r: GameData.RecipeSpec): Boolean {
        if (!canCraft(r)) return false
        for (input in r.inputs) removeItem(input.first, input.second)
        val left = give(r.output, r.count)
        if (left > 0) toast("Inventory full; some loot was lost.")
        if (r.output.startsWith("pick_") || r.output.startsWith("axe_") || r.output.startsWith("spade_")) markAchievement("firstTool")
        if (r.output == "block:workbench") markAchievement("workbench")
        checkAchievements()
        return true
    }

    fun recipe(id: String): GameData.RecipeSpec? = RECIPE_BY_ID[id]

    // MARK: Chests

    fun chestAt(x: Int, y: Int, z: Int): Array<Stack?>? = chests[pkey(x, y, z)]

    fun ensureChest(x: Int, y: Int, z: Int): Array<Stack?> = chests.getOrPut(pkey(x, y, z)) { arrayOfNulls(CHEST_SIZE) }

    /** Moves matching stacks from the backpack (slots 9..35) into the chest. Returns moved count. */
    fun storeAllToChest(chest: Array<Stack?>): Int {
        var moved = 0
        for (i in 9 until INV_SIZE) {
            val st = inventory[i] ?: continue
            val maxStack = itemStackSize(st.key)
            if (maxStack > 1) {
                for (j in 0 until CHEST_SIZE) {
                    val cs = chest[j]
                    if (cs != null && cs.key == st.key && cs.count < maxStack) {
                        val add = min(st.count, maxStack - cs.count)
                        cs.count += add; st.count -= add; moved += add
                        if (st.count <= 0) break
                    }
                }
            }
            if (st.count > 0) {
                for (j in 0 until CHEST_SIZE) {
                    if (chest[j] == null) {
                        chest[j] = Stack(st.key, st.count, st.durability)
                        moved += st.count; st.count = 0
                        break
                    }
                }
            }
            if (st.count <= 0) inventory[i] = null
        }
        return moved
    }

    /** Moves everything from the chest into the backpack. Returns moved count. */
    fun takeAllFromChest(chest: Array<Stack?>): Int {
        var moved = 0
        for (j in 0 until CHEST_SIZE) {
            val cs = chest[j] ?: continue
            val left = give(cs.key, cs.count)
            val put = cs.count - left
            moved += put
            if (put > 0) {
                if (left > 0) cs.count = left else chest[j] = null
            }
        }
        return moved
    }

    // MARK: Saving

    fun serialize(): String {
        val sb = StringBuilder()
        sb.append("LF2\n")
        sb.append("id=").append(id).append('\n')
        sb.append("name=").append(name).append('\n')
        sb.append("seed=").append(seed).append('\n')
        sb.append("mode=").append(mode.name).append('\n')
        sb.append("time=").append(dayTime).append('|').append(day).append('\n')
        sb.append("player=").append(px).append('|').append(py).append('|').append(pz).append('|').append(yaw).append('|').append(pitch).append('|').append(health).append('\n')
        sb.append("avatar=").append(avatar.encode()).append('\n')
        sb.append("inv=")
        val invParts = ArrayList<String>()
        for (i in 0 until INV_SIZE) {
            val st = inventory[i] ?: continue
            invParts.add("$i,${st.key},${st.count},${st.durability}")
        }
        sb.append(invParts.joinToString(";")).append('\n')
        sb.append("chests=")
        val chestParts = ArrayList<String>()
        for ((k, arr) in chests) {
            val x = pkx(k); val y = pky(k); val z = pkz(k)
            for (j in 0 until CHEST_SIZE) {
                val st = arr[j] ?: continue
                chestParts.add("$x,$y,$z,$j,${st.key},${st.count},${st.durability}")
            }
        }
        sb.append(chestParts.joinToString(";")).append('\n')
        sb.append("edits=")
        val editParts = ArrayList<String>()
        for ((k, id) in edits) editParts.add("${pkx(k)},${pky(k)},${pkz(k)},$id")
        sb.append(editParts.joinToString(";")).append('\n')
        sb.append("ach=").append(achievements.joinToString(",")).append('\n')
        sb.append("visited=").append(visitedChunks.joinToString(",")).append('\n')
        return sb.toString()
    }

    private val HORIZ = arrayOf(1 to 0, -1 to 0, 0 to 1, 0 to -1)
}
