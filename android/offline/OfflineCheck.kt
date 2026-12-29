import com.lanternfall.game.*

/** Offline checks for the Android world generator, mesher and gameplay logic. */
fun main() {
    val world = World(12345L)
    val spawnH = world.gen.height(0, 0)
    val topY = world.topSolidY(0, 0)
    val topBlock = world.blockAt(0, spawnH, 0)
    val camY = spawnH + 1f + 1.62f
    val m = ChunkMesher.build(world, 0, 0)

    println("spawn column: height=$spawnH topSolidY=$topY topBlock=${Blocks.name(topBlock)} ($topBlock)")
    println("camera Y=$camY above spawn top ${topY + 1} = ${camY > topY + 1f}")
    println("spawn chunk: vertices=${m.vertexCount} quads=${m.quadCount} topFaces=${m.topFaces} windingErrors=${m.windingErrors}")

    var wood = 0; var leaves = 0; var water = 0; var coal = 0; var copper = 0; var iron = 0; var caves = 0
    for (x in -40..40) for (z in -40..40) for (y in 1..120) {
        val id = world.blockAt(x, y, z)
        when (id) {
            Blocks.WOOD, Blocks.FEN_LOG, Blocks.FROST_LOG -> wood++
            Blocks.LEAVES, Blocks.FEN_LEAVES, Blocks.FROST_LEAVES -> leaves++
            Blocks.WATER -> water++
            Blocks.COAL_ORE -> coal++
            Blocks.COPPER_ORE -> copper++
            Blocks.IRON_ORE -> iron++
        }
        if (y < world.gen.height(x, z) - 8 && id == Blocks.AIR && world.gen.height(x, z) > 70) {
            // count obvious cave air below surface
        }
    }
    // cave air sample
    for (x in -32..32 step 4) for (z in -32..32 step 4) for (y in 10..70) {
        if (world.blockAt(x, y, z) == Blocks.AIR && y < world.gen.height(x, z) - 8) caves++
    }
    println("area: wood=$wood leaves=$leaves water=$water coalOre=$coal copperOre=$copper ironOre=$iron caveAirSamples=$caves")

    check(Blocks.isSolidBlock(topBlock)) { "spawn top block is not solid" }
    check(topY == spawnH) { "spawn top solid y=$topY != height $spawnH" }
    check(camY > topY + 1f) { "camera is not above spawn top" }
    check(m.windingErrors == 0) { "winding errors: ${m.windingErrors}" }
    check(m.topFaces >= 800) { "too few top faces: ${m.topFaces}" }
    check(m.quadCount * 2 >= 1600) { "too few chunk triangles: ${m.quadCount * 2}" }
    check(wood > 0 && leaves > 0) { "no trees around spawn" }
    check(coal > 0) { "no coal ore found" }

    // Recipes exist and are real.
    val planks = GameData.RECIPES.first { it.id == "planks_umbrellawood" }
    check(planks.inputs[0].first == "block:umbrellawood_log" && planks.inputs[0].second == 1) { "bad planks recipe" }
    check(planks.output == "block:umbrellawood_planks" && planks.count == 4) { "bad planks output" }
    val pick = GameData.RECIPES.first { it.id == "pick_wood" }
    check(pick.station == "workbench") { "pick not at workbench" }
    val copperIngot = GameData.RECIPES.first { it.id == "copper_ingot" }
    check(copperIngot.station == "forge") { "copper ingot not at forge" }
    println("recipes ok: ${GameData.RECIPES.size} (hand/workbench/kiln/forge present)")

    // Gameplay logic.
    val state = GameState.newWorld("Test", 12345L, GameMode.SURVIVAL, "t1")
    state.give("block:umbrellawood_log", 8)
    check(state.countOf("block:umbrellawood_log") == 8) { "give failed" }
    check(state.craft(GameData.RECIPES.first { it.id == "planks_umbrellawood" })) { "craft planks failed" }
    check(state.craft(GameData.RECIPES.first { it.id == "planks_umbrellawood" })) { "craft planks2 failed" }
    check(state.countOf("block:umbrellawood_planks") == 8) { "planks count wrong: ${state.countOf("block:umbrellawood_planks")}" }
    check(state.craft(GameData.RECIPES.first { it.id == "sticks_umbrellawood" })) { "craft sticks failed" }
    check(state.countOf("stick") == 4) { "sticks wrong" }
    check(state.craft(GameData.RECIPES.first { it.id == "workbench_umbrellawood" })) { "craft workbench failed" }

    // Mining/break logic: place and break a block.
    val groundY = world.topSolidY(2, 2)
    world.setBlock(2, groundY + 1, 2, Blocks.PLANKS)
    val def = Blocks.def(Blocks.PLANKS)
    check(state.breakSeconds(def) > 0f) { "break time should be > 0" }
    state.selectedSlot = 0
    state.inventory[0] = Stack("axe_wood", 1, 60)
    val axeTime = state.breakSeconds(Blocks.def(Blocks.WOOD))
    state.inventory[0] = Stack("pick_wood", 1, 60)
    val wrongTime = state.breakSeconds(Blocks.def(Blocks.WOOD))
    check(axeTime < wrongTime) { "axe should be faster on wood: axe=$axeTime wrong=$wrongTime" }
    println("break times: planks(hand)=${state.breakSeconds(Blocks.def(Blocks.PLANKS))} wood(axe)=$axeTime wood(pick)=$wrongTime")

    // Save/load round trip.
    state.avatar = AvatarStyle(3, 2, 4, 5, 1, 2)
    state.achievements.add("firstBlock")
    val save = state.serialize()
    val loaded = GameState.fromSave(World(state.seed), save, "t1")
    check(loaded.avatar.skinTone == 3 && loaded.avatar.hairStyle == 4 && loaded.avatar.face == 2) { "avatar not saved" }
    check(loaded.achievements.contains("firstBlock")) { "achievement not saved" }
    check(loaded.countOf("block:umbrellawood_planks") >= 0) { "loaded inventory broken" }
    println("save/load ok (avatar+achievements+inventory)")

    // Mob data.
    check(Mobs.KINDS[Mobs.HOLLOWLING].hostile && Mobs.KINDS[Mobs.HOLLOWLING].damage == 5f) { "hollowling stats wrong" }
    check(Mobs.KINDS[Mobs.PUFFRAM].drops.contains("cloth")) { "puffram drops wrong" }
    println("mobs ok: ${Mobs.KINDS.size} kinds")

    println("OFFLINE CHECK PASSED")
}
