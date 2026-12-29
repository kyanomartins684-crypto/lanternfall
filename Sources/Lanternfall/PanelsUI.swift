import SwiftUI
import LanternCore

struct PanelContainer<Content: View>: View {
    let title: String
    let subtitle: String
    let close: () -> Void
    let content: Content

    init(title: String, subtitle: String = "", close: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.close = close
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 19, weight: .heavy, design: .serif))
                        .foregroundStyle(Color(red: 1.0, green: 0.87, blue: 0.6))
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption2).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                    }
                }
                Spacer()
                Button(action: close) {
                    Label("Close", systemImage: "xmark")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("closePanelButton")
            }
            content
        }
        .padding(12)
        .foregroundStyle(.white)
        .background(
            LinearGradient(colors: [Color(red: 0.09, green: 0.13, blue: 0.16).opacity(0.97), Color(red: 0.06, green: 0.08, blue: 0.11).opacity(0.97)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .frame(maxWidth: 760)
        .padding(6)
    }
}

struct PanelOverlay: View {
    @ObservedObject var model: GameModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            switch model.panel {
            case .inventory:
                InventoryPanel(model: model)
            case .craft:
                CraftPanel(model: model)
            case .journal:
                JournalPanel(model: model)
            case .pause:
                PausePanel(model: model)
            case .debug:
                DebugPanel(model: model)
            case .trade(let role):
                TradePanel(model: model, role: role)
            case .none:
                EmptyView()
            }
        }
    }
}

// MARK: Inventory

struct ItemTile: View {
    let stack: ItemStack
    let selected: Bool
    let size: CGFloat
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(stack.isEmpty ? "·" : shortItemName(stack.item))
                    .font(.system(size: 8.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if !stack.isEmpty {
                    if stack.maxDurability != nil, let dur = stack.durability {
                        Text("\(dur)")
                            .font(.system(size: 8, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color(red: 0.62, green: 0.95, blue: 1.0))
                    } else if stack.count > 1 {
                        Text("\(stack.count)")
                            .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color(red: 1.0, green: 0.9, blue: 0.65))
                    }
                }
            }
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background((selected ? accent.opacity(0.72) : Color.white.opacity(0.07)), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(selected ? Color(red: 1.0, green: 0.9, blue: 0.6) : Color.white.opacity(0.16), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
    }
}

struct InventoryPanel: View {
    @ObservedObject var model: GameModel

    private var selectedStack: ItemStack { model.engine?.inventory.selectedStack ?? .empty }

    private func detailText(_ stack: ItemStack) -> String {
        guard let def = stack.definition else { return "Empty slot" }
        switch def.kind {
        case .tool:
            return "\(def.toolKind?.capitalized ?? "Tool") · tier \(def.tier ?? 0) · speed \(String(format: "%.1f", def.speed ?? 1.0)) · hardness \(stack.durability ?? 0)/\(stack.maxDurability ?? 0)"
        case .weapon:
            if def.damage == 0 {
                return "\(def.weaponKind?.capitalized ?? "Weapon") · blocks 70% damage · stagger nearby foes"
            }
            return "\(def.weaponKind?.capitalized ?? "Weapon") · damage \(Int(def.damage ?? 0)) · speed \(String(format: "%.1f", def.attackSpeed ?? 1)) · durability \(stack.durability ?? 0)/\(stack.maxDurability ?? 0)"
        case .armor:
            return "\(def.armorSlot?.capitalized ?? "Armor") · armor \(Int(def.armor ?? 0)) · set \(def.setKey?.capitalized ?? "—")"
        case .food:
            return "Food · hunger +\(def.hunger ?? 0) · heals \(def.heal ?? 0)\(def.buff.map { " · \($0) (\(def.buffText ?? ""))" } ?? "")"
        case .ammo, .throwable:
            return "\(def.kind.rawValue.capitalized) · stack of \(stack.count)"
        case .charm:
            return "Charm · \(def.name)"
        case .material:
            return "Material · stack of \(stack.count)"
        case .block:
            return "Block · stack of \(stack.count) · place with Use"
        }
    }

    var body: some View {
        let engine = model.engine
        let inventory = engine?.inventory ?? Inventory()
        let selected = inventory.selected
        PanelContainer(title: "Pack", subtitle: "Tap a backpack item to swap it into the highlighted quick slot. Tap armor to equip it.", close: { model.closePanel() }) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("QUICK BAR · slot \(selected + 1) selected")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 3) {
                        ForEach(0..<Inventory.quickCount, id: \.self) { i in
                            ItemTile(stack: inventory.slots[safe: i] ?? .empty, selected: i == selected, size: 38, accent: Color(red: 0.85, green: 0.52, blue: 0.2), action: { model.selectQuickFromUI(i) })
                                .accessibilityIdentifier("invQuick-\(i)")
                        }
                    }
                    Text("BACKPACK")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 3), count: 9), spacing: 3) {
                        ForEach(0..<Inventory.backpackCount, id: \.self) { i in
                            let index = Inventory.quickCount + i
                            let stack = inventory.slots[safe: index] ?? .empty
                            ItemTile(stack: stack, selected: false, size: 40, accent: Color(red: 0.85, green: 0.52, blue: 0.2), action: { model.moveSlotToQuick(index) })
                                .accessibilityIdentifier("invSlot-\(index)")
                        }
                    }
                }
                Divider().overlay(Color.white.opacity(0.16))
                VStack(alignment: .leading, spacing: 5) {
                    Text("ARMOR & CHARM")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { i in
                            ItemTile(stack: inventory.armor[safe: i] ?? .empty, selected: false, size: 38, accent: Color(red: 0.25, green: 0.55, blue: 0.72), action: { model.unequipSlot(i) })
                                .accessibilityIdentifier("armorSlot-\(i)")
                        }
                    }
                    Text(selectedStack.isEmpty ? "Selected: empty" : selectedStack.displayName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(detailText(selectedStack))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Armor \(Int(inventory.armorValue))\(inventory.activeSetBonus.map { " · set bonus: \($0)" } ?? "")")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.65, green: 0.9, blue: 1.0))
                    HStack(spacing: 5) {
                        Button("Eat") { model.eatSelected() }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.36, green: 0.6, blue: 0.32))
                            .disabled(selectedStack.definition?.kind != .food)
                            .accessibilityIdentifier("eatButton")
                        if selected >= 0, let def = selectedStack.definition, def.kind == .armor || def.kind == .charm {
                            Button("Unequip slot") { model.unequipSlot(0) }.hidden()
                        }
                    }
                    Text("Tap an equipped armor piece to remove it.")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(width: 170, alignment: .leading)
            }
            .frame(maxHeight: 255, alignment: .top)
        }
    }
}

// MARK: Crafting

struct CraftPanel: View {
    @ObservedObject var model: GameModel
    @State private var query = ""

    private func recipeList() -> [RecipeDefinition] {
        guard let engine = model.engine else { return [] }
        let unlocked = engine.unlockedRecipes
        let stations = engine.availableStations()
        let inventory = engine.inventory
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let all = RecipeCatalog.shared.recipes.filter { recipe in
            if q.isEmpty { return true }
            return ItemCatalog.shared.name(recipe.output.item).lowercased().contains(q)
                || recipe.output.item.lowercased().contains(q)
                || recipe.station.rawValue.contains(q)
        }
        func score(_ recipe: RecipeDefinition) -> Int {
            let isUnlocked = RecipeCatalog.shared.isUnlocked(recipe, unlocked: unlocked)
            let hasStation = stations.contains(recipe.station)
            let can = RecipeCatalog.shared.canCraft(recipe, inventory: inventory)
            if isUnlocked && hasStation && can { return 0 }
            if isUnlocked && hasStation { return 1 }
            if isUnlocked { return 2 }
            return 3
        }
        return all.sorted { a, b in
            let sa = score(a), sb = score(b)
            if sa != sb { return sa < sb }
            return ItemCatalog.shared.name(a.output.item) < ItemCatalog.shared.name(b.output.item)
        }
    }

    var body: some View {
        let engine = model.engine
        let stations = engine?.availableStations() ?? [.hand]
        let recipes = recipeList()
        PanelContainer(title: "Crafting", subtitle: "Search by item or station. Build a Workbench, Kiln, Forge and Anvil and stand nearby to use them.", close: { model.closePanel() }) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
                    TextField("Search recipes or stations", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("craftSearchField")
                    ForEach(Station.allCases, id: \.self) { station in
                        Text(station.title)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(stations.contains(station) ? Color(red: 0.3, green: 0.58, blue: 0.36).opacity(0.75) : Color.white.opacity(0.08), in: Capsule())
                            .foregroundStyle(stations.contains(station) ? .white : .white.opacity(0.45))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(recipes) { recipe in
                            CraftRow(recipe: recipe, engine: engine, stations: stations)
                        }
                        if recipes.isEmpty {
                            Text("No recipes match “\(query)”.").font(.caption).foregroundStyle(.white.opacity(0.6)).padding(12)
                        }
                    }
                }
                .frame(maxHeight: 236)
            }
        }
    }
}

struct CraftRow: View {
    let recipe: RecipeDefinition
    let engine: GameEngine?
    let stations: Set<Station>
    @ObservedObject private var model = GameModel.shared

    var body: some View {
        let unlocked = engine.map { RecipeCatalog.shared.isUnlocked(recipe, unlocked: $0.unlockedRecipes) } ?? false
        let hasStation = stations.contains(recipe.station)
        let canCraft = engine.map { RecipeCatalog.shared.canCraft(recipe, inventory: $0.inventory) } ?? false
        let inputs = recipe.inputs.map { "\($0.count)× \(ItemCatalog.shared.name($0.item))" }.joined(separator: ", ")
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(recipe.output.count)× \(ItemCatalog.shared.name(recipe.output.item))")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(unlocked ? .white : .white.opacity(0.45))
                    .lineLimit(1)
                Text("\(recipe.station.title) · \(inputs)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            if !unlocked {
                Text("Locked: discover \(recipe.unlock ?? "?")")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            } else if !hasStation {
                Text("Needs \(recipe.station.title)")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.72, blue: 0.45))
            }
            Button("Craft") { model.craft(recipe.id) }
                .font(.system(size: 10, weight: .bold))
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.82, green: 0.5, blue: 0.2))
                .disabled(!unlocked || !hasStation || !canCraft)
                .accessibilityIdentifier("craftButton-\(recipe.id)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.white.opacity(unlocked ? 0.055 : 0.025), in: RoundedRectangle(cornerRadius: 7))
    }
}

// MARK: Journal and map

struct JournalPanel: View {
    @ObservedObject var model: GameModel

    private let achievementList: [(String, String)] = [
        ("firstItem", "First Light — gather your first item"),
        ("workbench", "Workshop — place a Workbench"),
        ("firstTool", "Toolmaker — craft a pick, axe or spade"),
        ("survivedNight", "Night Watch — survive the night with a Workbench placed"),
        ("explorer", "Wayfinder — explore 9 map chunks"),
        ("village", "Tinkerfolk Friend — visit the stilt village"),
        ("copper", "Copper Age — smelt a copper ingot"),
        ("iron", "Iron Age — smelt an iron ingot"),
        ("voidglass", "Voidglass — smelt a voidglass ingot"),
        ("storm", "Storm Chaser — catch a lumen shard in a storm"),
        ("firstBossEngaged", "Beacon Waker — awaken an arena boss"),
        ("boss_2", "Fen Mother felled"),
        ("boss_3", "Glass Colossus felled"),
        ("boss_4", "Frost Choir silenced"),
        ("boss_5", "Hollow King dethroned"),
        ("victory", "The Unlit banished — the lampwright's vow is kept"),
        ("soulRecovered", "Returned — recover your soul lantern"),
    ]

    var body: some View {
        let engine = model.engine
        let steps = engine?.questSteps ?? []
        let hints = engine?.hints ?? []
        let achievements = engine?.achievements ?? []
        let map = engine?.exploredMap ?? [:]
        let playerChunk = (x: floorDiv(Int(floor(engine?.player.position.x ?? 0)), 32), z: floorDiv(Int(floor(engine?.player.position.z ?? 0)), 32))
        PanelContainer(title: "Journal", subtitle: "Goals, trail hints, explored map and achievements", close: { model.closePanel() }) {
            HStack(alignment: .top, spacing: 12) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("GOALS · \(engine?.progressSummary ?? "")")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.62))
                        ForEach(steps) { step in
                            HStack(alignment: .top, spacing: 5) {
                                Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(step.done ? Color(red: 0.55, green: 0.92, blue: 0.55) : .white.opacity(0.5))
                                    .font(.system(size: 12))
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("\(step.id + 1). \(step.title)")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(step.done ? .white.opacity(0.7) : .white)
                                    Text(step.detail)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.6))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        Text("TRAIL HINTS")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(red: 0.65, green: 0.9, blue: 1.0))
                            .padding(.top, 2)
                        ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                            Text("• \(hint)")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.white.opacity(0.72))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 300)
                Divider().overlay(Color.white.opacity(0.16))
                VStack(alignment: .leading, spacing: 5) {
                    Text("EXPLORED MAP · chunks around you")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    HStack(alignment: .top, spacing: 8) {
                        MapCanvas(map: map, playerChunk: playerChunk)
                            .frame(width: 156, height: 132)
                            .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Biome.allCases, id: \.self) { biome in
                                HStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 2).fill(biomeColor(biome)).frame(width: 8, height: 8)
                                    Text(biome.title).font(.system(size: 8.5)).foregroundStyle(.white.opacity(0.75))
                                }
                            }
                            Text("Orange = you").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(Color(red: 1.0, green: 0.75, blue: 0.35)).padding(.top, 2)
                        }
                    }
                    Text("ACHIEVEMENTS · \(achievements.count)/\(achievementList.count)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 2)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(achievementList, id: \.0) { id, title in
                                let got = achievements.contains(id)
                                Text("\(got ? "★" : "☆") \(title)")
                                    .font(.system(size: 9.5, weight: got ? .semibold : .regular))
                                    .foregroundStyle(got ? Color(red: 1.0, green: 0.86, blue: 0.55) : .white.opacity(0.42))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 95)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 248, alignment: .top)
        }
    }
}

func biomeColor(_ biome: Biome) -> Color {
    switch biome {
    case .amberMeadows: return Color(red: 0.3, green: 0.6, blue: 0.4)
    case .mistfen: return Color(red: 0.22, green: 0.45, blue: 0.45)
    case .glassDunes: return Color(red: 0.82, green: 0.72, blue: 0.48)
    case .frostspine: return Color(red: 0.7, green: 0.84, blue: 0.92)
    case .fungalHollows: return Color(red: 0.42, green: 0.28, blue: 0.52)
    case .cinderReach: return Color(red: 0.6, green: 0.26, blue: 0.18)
    }
}

struct MapCanvas: View {
    let map: [String: Biome]
    let playerChunk: (x: Int, z: Int)

    var body: some View {
        Canvas { context, size in
            let range = 6
            let cells = Double(range * 2 + 1)
            let cw = Double(size.width) / cells
            let ch = Double(size.height) / cells
            for (key, biome) in map {
                let parts = key.split(separator: ",")
                guard parts.count == 2, let x = Int(parts[0]), let z = Int(parts[1]) else { continue }
                let dx = x - playerChunk.x, dz = z - playerChunk.z
                if abs(dx) > range || abs(dz) > range { continue }
                let rect = CGRect(x: Double(dx + range) * cw, y: Double(dz + range) * ch, width: cw - 0.6, height: ch - 0.6)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(biomeColor(biome).opacity(0.88)))
            }
            let px = Double(range) * cw + cw * 0.5, py = Double(range) * ch + ch * 0.5
            context.fill(Path(ellipseIn: CGRect(x: px - cw * 0.35, y: py - ch * 0.35, width: cw * 0.7, height: ch * 0.7)), with: .color(Color(red: 1.0, green: 0.72, blue: 0.3)))
            context.stroke(Path(ellipseIn: CGRect(x: px - cw * 0.48, y: py - ch * 0.48, width: cw * 0.96, height: ch * 0.96)), with: .color(.white), lineWidth: 1)
        }
        .accessibilityIdentifier("journalMap")
    }
}

// MARK: Pause, settings and debug

struct PausePanel: View {
    @ObservedObject var model: GameModel
    @State private var showControls = false
    @State private var showAvatar = false

    var body: some View {
        PanelContainer(title: "Paused", subtitle: "\(model.currentWorldName) · \(model.dayText) · \(model.weatherText)", close: { model.resumeGame() }) {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 6) {
                    Button("Resume") { model.uiClick(); model.resumeGame() }
                        .buttonStyle(PrimaryPillButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("resumeButton")
                    Button("Save World") { model.uiClick(); model.saveCurrent() }
                        .buttonStyle(SecondaryPillButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("saveButton")
                    Button("Save & Quit to Title") { model.uiClick(); model.quitToTitle(save: true) }
                        .buttonStyle(SecondaryPillButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("saveQuitButton")
                    Button("Debug Menu") { model.uiClick(); model.openPanel(.debug) }
                        .buttonStyle(SecondaryPillButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("debugMenuButton")
                    Button("Remap Controls…") { model.uiClick(); showControls = true }
                        .buttonStyle(SecondaryPillButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("pauseRemapButton")
                    Button("Edit Avatar…") { model.uiClick(); showAvatar = true }
                        .buttonStyle(SecondaryPillButtonStyle())
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("pauseAvatarButton")
                    Button("Quit Without Saving") { model.quitToTitle(save: false) }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("quitNoSaveButton")
                    if !model.lastSavedText.isEmpty {
                        Text(model.lastSavedText).font(.caption).foregroundStyle(Color(red: 0.65, green: 0.92, blue: 0.7))
                    }
                }
                .frame(width: 190)
                Divider().overlay(Color.white.opacity(0.16))
                VStack(alignment: .leading, spacing: 8) {
                    Text("CONTROLS & SETTINGS")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    Toggle("Show touch controls", isOn: Binding(get: { model.touchControls }, set: { model.setTouchControls($0) }))
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("pauseTouchToggle")
                    Toggle("Music on", isOn: Binding(get: { model.musicEnabled }, set: { model.setMusicEnabled($0) }))
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("pauseMusicToggle")
                    Toggle("Sound effects on", isOn: Binding(get: { model.sfxEnabled }, set: { model.setSfxEnabled($0) }))
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("pauseSfxToggle")
                    HStack(spacing: 6) {
                        Text("Mouse sensitivity").font(.system(size: 11, weight: .semibold))
                        Slider(value: Binding(get: { model.lookSensitivity }, set: { model.setSensitivity($0) }), in: 0.3...2.5)
                        Text(String(format: "%.1f×", model.lookSensitivity)).font(.caption.monospacedDigit())
                    }
                    Toggle("Invert look", isOn: Binding(get: { model.invertLook }, set: { model.setInvertLook($0) }))
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("pauseInvertLookToggle")
                    AudioVolumeControls(model: model)
                    Toggle("Debug overlay (J)", isOn: Binding(get: { model.showDebugHUD }, set: { model.setDebugHUD($0) }))
                        .font(.system(size: 12, weight: .semibold))
                    Text("Keyboard: WASD, mouse look, F mine/attack, R or E use, Q eat, 1–8 quick slots, B pack, C craft, M journal, P pause, T fly (creative), J debug overlay.\nTouch: left stick moves, drag the view to look, hold Mine to break or attack, Use to place or talk. Touch buttons and the left-handed layout can be changed in Remap Controls.\nController: sticks move and look. Default buttons are A jump, B use, X next slot, Y eat, RT mine/attack, LT sneak, LB sprint, RB glide, D-pad left previous slot. These can be changed in Remap Controls.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Autosave runs every 60 seconds and when the app goes to the background.")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 330, alignment: .top)
        }
        .sheet(isPresented: $showControls) { ControlRemapSheet(model: model) }
        .sheet(isPresented: $showAvatar) { AvatarEditorSheet(model: model) }
    }
}

struct DebugPanel: View {
    @ObservedObject var model: GameModel

    var body: some View {
        PanelContainer(title: "Debug Menu", subtitle: "Live world and performance data", close: { model.openPanel(.pause) }) {
            HStack(alignment: .top, spacing: 12) {
                ScrollView {
                    Text(model.debugText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color(red: 0.7, green: 0.95, blue: 0.82))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityIdentifier("debugPanelText")
                    Text("Active boss: \(model.bossName.isEmpty ? "none" : "\(model.bossName) · phase \(model.bossPhase) · \(Int(model.bossHealth * 100))%")").font(.caption).foregroundStyle(.white.opacity(0.65)).padding(.top, 4)
                    Text("Flying: \(model.isFlying ? "yes" : "no") · Mode: \(model.modeText)").font(.caption).foregroundStyle(.white.opacity(0.65))
                }
                .frame(width: 270)
                VStack(alignment: .leading, spacing: 6) {
                    Text("TIME & WEATHER").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55))
                    HStack(spacing: 5) {
                        debugButton("Dawn", "debugDawn") { model.debugSetTime(0.02) }
                        debugButton("Day", "debugDay") { model.debugSetTime(0.25) }
                        debugButton("Dusk", "debugDusk") { model.debugSetTime(0.6) }
                        debugButton("Night", "debugNight") { model.debugSetTime(0.78) }
                    }
                    Text("PLAYER").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55)).padding(.top, 2)
                    HStack(spacing: 5) {
                        debugButton("Heal", "debugHeal") { model.debugHeal() }
                        debugButton("Toggle Fly", "debugFly") { model.debugToggleFly() }
                        debugButton("Debug Kit", "debugKit") { model.debugGiveKit() }
                        debugButton("Spawn", "debugSpawn") { model.debugTeleportSpawn() }
                    }
                    Text("MODE").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55)).padding(.top, 2)
                    HStack(spacing: 5) {
                        debugButton("Survival", "debugModeSurvival") { model.debugSetMode(.survival) }
                        debugButton("Creative", "debugModeCreative") { model.debugSetMode(.creative) }
                        debugButton("Peaceful", "debugModePeaceful") { model.debugSetMode(.peaceful) }
                    }
                    Toggle("Debug overlay while playing (J)", isOn: Binding(get: { model.showDebugHUD }, set: { model.setDebugHUD($0) }))
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.top, 4)
                    Text("Teleport returns to the world spawn. Fly only works in Creative. The Debug Kit adds building blocks, tools and stew.")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 250, alignment: .top)
        }
    }

    private func debugButton(_ title: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 10, weight: .bold))
            .buttonStyle(.bordered)
            .tint(Color(red: 0.35, green: 0.65, blue: 0.82))
            .accessibilityIdentifier(id)
    }
}

// MARK: Avatar editor

/// Change skin tone, hair, shirt and trouser colours and the face; saves at once.
struct AvatarEditorSheet: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.1, blue: 0.13).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Avatar Editor")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.58))
                    Text("Changes save at once. Switch to third-person view (V or the 1st/3rd button) to see your avatar.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        swatchRow("Skin tone", AvatarStyle.skinNames, AvatarStyle.skinTones, model.avatar.skinTone, "avatarSkin") { index in
                            update { $0.skinTone = index }
                        }
                        swatchRow("Hair colour", AvatarStyle.hairNames, AvatarStyle.hairColors, model.avatar.hairColor, "avatarHairColor") { index in
                            update { $0.hairColor = index }
                        }
                        pickerRow("Hair style", AvatarStyle.hairStyleNames, model.avatar.hairStyle, "avatarHairStyle") { index in
                            update { $0.hairStyle = index }
                        }
                        swatchRow("Shirt colour", AvatarStyle.shirtNames, AvatarStyle.shirtColors, model.avatar.shirtColor, "avatarShirt") { index in
                            update { $0.shirtColor = index }
                        }
                        swatchRow("Trouser colour", AvatarStyle.trouserNames, AvatarStyle.trouserColors, model.avatar.trouserColor, "avatarTrouser") { index in
                            update { $0.trouserColor = index }
                        }
                        pickerRow("Face", AvatarStyle.faceNames, model.avatar.face, "avatarFace") { index in
                            update { $0.face = index }
                        }
                        HStack {
                            Button("Randomize") { model.uiClick(); model.randomizeAvatar() }
                                .buttonStyle(SecondaryPillButtonStyle())
                                .accessibilityIdentifier("avatarRandomize")
                            Spacer()
                            Button("Done") { model.uiClick(); dismiss() }
                                .buttonStyle(PrimaryPillButtonStyle())
                                .accessibilityIdentifier("avatarDoneButton")
                        }
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .frame(maxWidth: 480)
        }
        .accessibilityIdentifier("avatarEditorSheet")
    }

    private func update(_ change: (inout AvatarStyle) -> Void) {
        var style = model.avatar
        change(&style)
        model.setAvatar(style)
    }

    private func swatchRow(_ title: String, _ names: [String], _ colors: [SIMD3<Float>], _ selected: Int, _ id: String, _ choose: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased() + " · " + (names.indices.contains(selected) ? names[selected] : ""))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.62))
            HStack(spacing: 8) {
                ForEach(Array(colors.enumerated()), id: \.offset) { index, rgb in
                    Button {
                        model.uiClick()
                        choose(index)
                    } label: {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z)))
                            .frame(width: 30, height: 30)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(index == selected ? Color.white : Color.white.opacity(0.2), lineWidth: index == selected ? 3 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("\(id)-\(index)")
                }
            }
        }
    }

    private func pickerRow(_ title: String, _ names: [String], _ selected: Int, _ id: String, _ choose: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Picker(title, selection: Binding(get: { selected }, set: { choose($0) })) {
                ForEach(Array(names.enumerated()), id: \.offset) { index, name in Text(name).tag(index) }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 220)
            .accessibilityIdentifier(id)
        }
    }
}

// MARK: Trades

struct TradePanel: View {
    @ObservedObject var model: GameModel
    let role: EntityKind

    var body: some View {
        let engine = model.engine
        let offers = engine?.offers(for: role) ?? []
        let coins = engine?.inventory.count(of: "copper_coin") ?? 0
        PanelContainer(title: role.title, subtitle: "Copper coins: \(coins) · Trades unlock recipes and stock", close: {
            model.activeTradeRole = nil
            model.closePanel()
        }) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
                ForEach(offers) { offer in
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(offer.receiveCount)× \(ItemCatalog.shared.name(offer.receive))")
                                .font(.system(size: 11, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("Costs \(offer.giveCount) copper coins")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.white.opacity(0.62))
                        }
                        Spacer(minLength: 2)
                        Button("Trade") { model.trade(offer) }
                            .font(.system(size: 10, weight: .bold))
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.82, green: 0.5, blue: 0.2))
                            .disabled(coins < offer.giveCount)
                            .accessibilityIdentifier("tradeButton-\(offer.id)")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .frame(maxHeight: 250, alignment: .top)
            .clipped()
        }
    }
}
