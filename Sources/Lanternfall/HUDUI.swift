import SwiftUI
import LanternCore

func shortItemName(_ item: String) -> String {
    guard !item.isEmpty else { return "" }
    let full = ItemCatalog.shared.name(item)
    let words = full.split(separator: " ")
    if words.count > 1, let last = words.last, last.count <= 9 { return String(last) }
    return String(full.prefix(8))
}

struct GameScreenView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.06, blue: 0.08).ignoresSafeArea()
            if let renderer = model.renderer {
                MetalGameView(renderer: renderer)
                    .ignoresSafeArea()
            } else {
                ProgressView("Lighting the lumen…")
                    .tint(.white)
                    .foregroundStyle(.white)
            }
            WeatherOverlay(model: model)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            if model.panel == .none {
                HUDOverlay(model: model)
            } else {
                PanelOverlay(model: model)
            }
        }
    }
}

// MARK: HUD

struct HUDOverlay: View {
    @ObservedObject var model: GameModel

    var body: some View {
        ZStack {
            if model.touchControls {
                TouchLookLayer(model: model)
            }
            CrosshairView(progress: model.miningProgress)
                .allowsHitTesting(false)
            VStack(spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    StatusBarsView(model: model)
                    Spacer(minLength: 6)
                    TopInfoView(model: model)
                    Spacer(minLength: 6)
                    TopButtonsView(model: model)
                }
                if !model.bossName.isEmpty {
                    BossBarView(name: model.bossName, fraction: model.bossHealth, phase: model.bossPhase)
                }
                if !model.subtitles.isEmpty {
                    SubtitleStack(lines: model.subtitles)
                }
                Spacer(minLength: 0)
                if model.showDebugHUD {
                    Text(model.debugText)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Color.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityIdentifier("debugOverlay")
                }
                Spacer(minLength: 0)
                ToastsView(toasts: Array(model.toasts.suffix(2)))
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)

            VStack {
                Spacer()
                QuickbarView(model: model)
                    .padding(.bottom, 6)
            }
            if model.touchControls {
                TouchControlsView(model: model)
            } else {
                VStack {
                    Spacer()
                    HStack {
                        Text("WASD move · Mouse look · F mine/attack · R use/place · Q eat · 1–8 slots · B bag · C craft · M map · P pause · G soul lantern")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.45), in: Capsule())
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }
            }
        }
    }
}

struct CrosshairView: View {
    let progress: Float

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Rectangle().fill(Color.white.opacity(0.85)).frame(width: 16, height: 2)
                Rectangle().fill(Color.white.opacity(0.85)).frame(width: 2, height: 16)
                Circle().stroke(Color.black.opacity(0.45), lineWidth: 1).frame(width: 7, height: 7)
            }
            if progress > 0.01 {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.6)).frame(width: 46, height: 5)
                    Capsule().fill(Color(red: 1.0, green: 0.75, blue: 0.3)).frame(width: 46 * CGFloat(min(1, progress)), height: 5)
                }
            }
        }
    }
}

struct StatBar: View {
    let title: String
    let value: Float
    let color: Color
    let width: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .frame(width: 34, alignment: .leading)
                .foregroundStyle(.white.opacity(0.85))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.55))
                Capsule().fill(color)
                    .frame(width: max(0, min(width, width * CGFloat(max(0, min(1, value)) / 1.0))))
            }
            .frame(width: width, height: 7)
            Text("\(Int(max(0, value)))")
                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 24, alignment: .trailing)
        }
    }
}

struct StatusBarsView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            StatBar(title: "HP", value: model.health / 100, color: Color(red: 0.92, green: 0.34, blue: 0.32), width: 104)
            StatBar(title: "STA", value: model.stamina / 100, color: Color(red: 0.93, green: 0.74, blue: 0.26), width: 104)
            StatBar(title: "FOOD", value: model.hunger / 100, color: Color(red: 0.52, green: 0.76, blue: 0.34), width: 104)
            if model.breath < 99.5 {
                StatBar(title: "AIR", value: model.breath / 100, color: Color(red: 0.38, green: 0.72, blue: 0.95), width: 104)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("statusBars")
    }
}

struct TopInfoView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        VStack(spacing: 1) {
            Text("\(model.clockText) · \(model.dayText) · \(model.weatherText)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
            Text("\(model.biomeText) · \(model.modeText) · \(model.progressText)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.62))
            if model.isFlying {
                Text("Flying").font(.system(size: 9, weight: .bold)).foregroundStyle(.cyan)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.42), in: Capsule())
        .accessibilityIdentifier("worldInfo")
    }
}

struct TopButtonsView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        HStack(spacing: 5) {
            HudIconButton(title: "Bag", system: "bag.fill", id: "inventoryButton") { model.openPanel(.inventory) }
            HudIconButton(title: "Craft", system: "hammer.fill", id: "craftButton") { model.openPanel(.craft) }
            HudIconButton(title: "Map", system: "map.fill", id: "journalButton") { model.openPanel(.journal) }
            HudIconButton(title: "Pause", system: "pause.fill", id: "pauseButton") { model.pauseGame() }
        }
    }
}

struct HudIconButton: View {
    let title: String
    let system: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: system).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.white)
            .frame(width: 40, height: 36)
            .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct BossBarView: View {
    let name: String
    let fraction: Float
    let phase: Int

    var body: some View {
        VStack(spacing: 2) {
            Text("\(name) · Phase \(phase)")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.72))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.65))
                Capsule().fill(LinearGradient(colors: [Color(red: 0.95, green: 0.25, blue: 0.55), Color(red: 0.7, green: 0.3, blue: 0.95)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 260 * CGFloat(max(0, min(1, fraction))))
            }
            .frame(width: 260, height: 9)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("bossBar")
    }
}

struct SubtitleStack: View {
    let lines: [String]

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.35), in: Capsule())
    }
}

struct ToastsView: View {
    let toasts: [String]

    var body: some View {
        VStack(spacing: 3) {
            ForEach(Array(toasts.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.93, blue: 0.76))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55), in: Capsule())
            }
        }
        .accessibilityIdentifier("toastStack")
    }
}

struct QuickbarView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<Inventory.quickCount, id: \.self) { i in
                let stack = model.quickSlots[safe: i] ?? .empty
                Button {
                    model.selectQuickFromUI(i)
                } label: {
                    VStack(spacing: 1) {
                        Text(stack.isEmpty ? "—" : shortItemName(stack.item))
                            .font(.system(size: 9, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                        if !stack.isEmpty {
                            if let maxDur = stack.maxDurability, let dur = stack.durability {
                                Text("\(dur)/\(maxDur)")
                                    .font(.system(size: 8, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(Color(red: 0.65, green: 0.95, blue: 1.0))
                            } else {
                                Text("\(stack.count)")
                                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                                    .foregroundStyle(Color(red: 1.0, green: 0.9, blue: 0.65))
                            }
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(width: 43, height: 40)
                    .background(model.selectedQuick == i ? Color(red: 0.85, green: 0.52, blue: 0.2).opacity(0.75) : Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(model.selectedQuick == i ? Color(red: 1.0, green: 0.88, blue: 0.55) : Color.white.opacity(0.18), lineWidth: model.selectedQuick == i ? 2 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quickSlot-\(i)")
                .accessibilityLabel("Quick slot \(i + 1) \(stack.isEmpty ? "empty" : stack.displayName)")
            }
        }
        .padding(4)
        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: Touch controls

struct TouchLookLayer: View {
    @ObservedObject var model: GameModel
    @State private var last = CGSize.zero

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { value in
                        let dx = value.translation.width - last.width
                        let dy = value.translation.height - last.height
                        model.addTouchLook(dx: dx, dy: dy)
                        last = value.translation
                    }
                    .onEnded { _ in last = .zero }
            )
            .accessibilityIdentifier("lookArea")
    }
}

struct HoldCircleButton: View {
    let title: String
    let system: String?
    let id: String
    let size: CGFloat
    let tint: Color
    var onDown: (Bool) -> Void
    var onTap: (() -> Void)? = nil
    @State private var pressed = false

    var body: some View {
        VStack(spacing: 0) {
            if let system = system {
                Image(systemName: system).font(.system(size: size * 0.28, weight: .bold))
            }
            Text(title).font(.system(size: size * 0.2, weight: .heavy))
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(Circle().fill(tint.opacity(pressed ? 0.82 : 0.42)))
        .overlay(Circle().stroke(Color.white.opacity(pressed ? 0.9 : 0.45), lineWidth: 2))
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed {
                        pressed = true
                        if let tap = onTap { tap() } else { onDown(true) }
                    }
                }
                .onEnded { _ in
                    if pressed {
                        pressed = false
                        if onTap == nil { onDown(false) }
                    }
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(id)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}

struct TouchControlsView: View {
    @ObservedObject var model: GameModel
    @State private var knob = CGSize.zero

    var body: some View {
        VStack {
            Spacer()
            HStack(alignment: .bottom) {
                if model.controls.touchLeftHanded {
                    buttonCluster.padding(.leading, 10).padding(.bottom, 6)
                    Spacer(minLength: 0)
                    joystick.padding(.trailing, 10).padding(.bottom, 6)
                } else {
                    joystick.padding(.leading, 10).padding(.bottom, 6)
                    Spacer(minLength: 0)
                    buttonCluster.padding(.trailing, 10).padding(.bottom, 6)
                }
            }
        }
    }

    /// The six on-screen buttons, each showing the action assigned to its slot in Control Settings.
    private var buttonCluster: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(spacing: 8) {
                touchButton(model.controls.touch.smallTop)
                touchButton(model.controls.touch.smallBottom)
            }
            touchButton(model.controls.touch.middle)
            touchButton(model.controls.touch.side)
            touchButton(model.controls.touch.large)
            touchButton(model.controls.touch.run)
        }
    }

    @ViewBuilder
    private func touchButton(_ action: TouchAction) -> some View {
        switch action {
        case .jump:
            HoldCircleButton(title: action.title, system: action.systemImage, id: action.buttonID, size: 50, tint: Color(red: 0.25, green: 0.55, blue: 0.78), onDown: { model.setJumpHeld($0) })
        case .sneak:
            HoldCircleButton(title: action.title, system: action.systemImage, id: action.buttonID, size: 46, tint: Color(red: 0.35, green: 0.4, blue: 0.48), onDown: { model.setCrouchHeld($0) })
        case .use:
            HoldCircleButton(title: action.title, system: action.systemImage, id: action.buttonID, size: 56, tint: Color(red: 0.28, green: 0.62, blue: 0.42), onDown: { _ in }, onTap: { model.requestUse() })
        case .glide:
            HoldCircleButton(title: action.title, system: action.systemImage, id: action.buttonID, size: 46, tint: Color(red: 0.42, green: 0.45, blue: 0.7), onDown: { model.setGlideHeld($0) })
        case .mine:
            HoldCircleButton(title: action.title, system: action.systemImage, id: action.buttonID, size: 74, tint: Color(red: 0.8, green: 0.45, blue: 0.2), onDown: { model.setTouchPrimary($0) })
        case .sprint:
            HoldCircleButton(title: action.title, system: action.systemImage, id: action.buttonID, size: 46, tint: Color(red: 0.68, green: 0.5, blue: 0.25), onDown: { model.setSprintHeld($0) })
        }
    }

    private var joystick: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.32))
            Circle().stroke(Color.white.opacity(0.45), lineWidth: 2)
            Circle()
                .fill(Color.white.opacity(0.55))
                .frame(width: 48, height: 48)
                .offset(knob)
        }
        .frame(width: 112, height: 112)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { value in
                    model.setTouchMove(value.translation)
                    let limit: CGFloat = 32
                    knob = CGSize(width: max(-limit, min(limit, value.translation.width)),
                                  height: max(-limit, min(limit, value.translation.height)))
                }
                .onEnded { _ in
                    knob = .zero
                    model.setTouchMove(.zero)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("joystick")
        .accessibilityLabel("Movement joystick")
    }
}

// MARK: Weather and sky overlay

struct WeatherOverlay: View {
    @ObservedObject var model: GameModel

    private func rnd(_ i: Int, _ salt: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(salt) * 78.233 + 1.3) * 43758.5453
        return v - floor(v)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let w = Double(size.width), h = Double(size.height)
                let daylight = Double(model.daylight)
                let weather = model.weatherPhase
                if daylight < 0.5 && (weather == .clear || weather == .snow) {
                    let alpha = min(0.9, (0.5 - daylight) * 2.2)
                    for i in 0..<64 {
                        let x = rnd(i, 3) * w, y = rnd(i, 7) * h * 0.52
                        let radius = 0.7 + rnd(i, 11) * 1.1
                        let twinkle = 0.65 + 0.35 * sin(t * (0.8 + rnd(i, 5) * 2.0) + Double(i))
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(alpha * twinkle)))
                    }
                }
                if weather == .rain || weather == .lumenStorm {
                    let color: Color = weather == .lumenStorm ? Color(red: 0.45, green: 0.95, blue: 1.0) : Color(red: 0.78, green: 0.86, blue: 0.95)
                    for i in 0..<95 {
                        let speed = 420.0 + rnd(i, 13) * 360.0
                        let x = rnd(i, 2) * (w + 80) - 20
                        let y = (rnd(i, 17) * h + t * speed).truncatingRemainder(dividingBy: h + 30) - 20
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: y))
                        p.addLine(to: CGPoint(x: x - 5, y: y + 16))
                        context.stroke(p, with: .color(color.opacity(0.42)), lineWidth: 1.4)
                    }
                }
                if weather == .snow {
                    for i in 0..<75 {
                        let speed = 24.0 + rnd(i, 19) * 34.0
                        let x = (rnd(i, 23) * w + sin(t * 0.9 + Double(i)) * 18 + w).truncatingRemainder(dividingBy: w)
                        let y = (rnd(i, 29) * h + t * speed).truncatingRemainder(dividingBy: h)
                        let r = 1.2 + rnd(i, 31) * 1.8
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.72)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
