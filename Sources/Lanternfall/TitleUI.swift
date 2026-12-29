import SwiftUI
import LanternCore

struct TitleView: View {
    @ObservedObject var model: GameModel
    @State private var showNewWorld = false
    @State private var showSettings = false
    @State private var pendingDelete: SavedWorldInfo?
    @State private var showDeleteAlert = false

    var body: some View {
        ZStack {
            titleBackground
            HStack(alignment: .center, spacing: 30) {
                leftColumn
                    .frame(maxWidth: 400, alignment: .leading)
                savedWorldsColumn
                    .frame(maxWidth: 380)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 18)
        }
        .sheet(isPresented: $showNewWorld) {
            NewWorldSheet(model: model)
        }
        .sheet(isPresented: $showSettings) {
            TitleSettingsSheet(model: model)
        }
        .alert("Delete this world?", isPresented: $showDeleteAlert, presenting: pendingDelete) { info in
            Button("Delete", role: .destructive) { model.deleteWorld(info) }
            Button("Cancel", role: .cancel) {}
        } message: { info in
            Text("“\(info.name)” and all its builds will be removed. This cannot be undone.")
        }
        .onAppear { model.refreshWorlds() }
    }

    private var titleBackground: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.12), Color(red: 0.08, green: 0.16, blue: 0.19), Color(red: 0.22, green: 0.14, blue: 0.10)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(red: 1.0, green: 0.72, blue: 0.32).opacity(0.42), .clear], center: .init(x: 0.18, y: 0.72), startRadius: 10, endRadius: 330)
            RadialGradient(colors: [Color(red: 0.25, green: 0.7, blue: 0.75).opacity(0.25), .clear], center: .init(x: 0.82, y: 0.18), startRadius: 8, endRadius: 400)
        }
        .ignoresSafeArea()
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LANTERNFALL")
                .font(.system(size: 46, weight: .black, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.58))
                .shadow(color: .black.opacity(0.8), radius: 0, x: 3, y: 3)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text("A voxel survival world lit by your own hands.")
                .font(.headline)
                .foregroundStyle(.white.opacity(0.9))
            Text("Explore six biomes, craft tools, shelter from the dark, trade with the Tinkerfolk and wake five great beacons.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                Button {
                    model.uiClick()
                    showNewWorld = true
                } label: {
                    Label("New World", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryPillButtonStyle())
                .accessibilityIdentifier("newWorldButton")

                Button {
                    model.uiClick()
                    showSettings = true
                } label: {
                    Label("Settings", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryPillButtonStyle())
                .accessibilityIdentifier("titleSettingsButton")

#if os(macOS)
                Button {
                    model.uiClick()
                    NSApp.terminate(nil)
                } label: {
                    Label("Quit", systemImage: "power")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryPillButtonStyle())
                .accessibilityIdentifier("quitButton")
#endif
            }
            .padding(.top, 4)
            if !model.statusMessage.isEmpty {
                Text(model.statusMessage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.45))
            }
        }
    }

    private var savedWorldsColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SAVED WORLDS")
                .font(.caption.weight(.bold))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.65))
            if model.worlds.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No saved worlds yet.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Start a New World. Lanternfall saves automatically while you play.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
            } else {
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(Array(model.worlds.enumerated()), id: \.element.id) { index, info in
                            SavedWorldRow(info: info, slot: index + 1, load: {
                                model.uiClick()
                                model.loadWorld(info)
                            }, delete: {
                                model.uiClick()
                                pendingDelete = info
                                showDeleteAlert = true
                            })
                        }
                    }
                }
                .frame(maxHeight: 190)
            }
            Text("Touch, keyboard, mouse and game controllers are supported.")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(12)
        .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }
}

struct SavedWorldRow: View {
    let info: SavedWorldInfo
    let slot: Int
    let load: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Slot \(slot): \(info.name)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(info.mode.title) · Seed \(info.seed) · \(info.beaconCount)/5 beacons")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Load", action: load)
                .font(.caption.weight(.bold))
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.9, green: 0.55, blue: 0.22))
                .accessibilityIdentifier("loadWorldButton")
            Button(role: .destructive, action: delete) {
                Image(systemName: "trash")
            }
            .font(.caption)
            .buttonStyle(.bordered)
            .accessibilityIdentifier("deleteWorldButton")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct NewWorldSheet: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Lanternfall"
    @State private var seedText = "12345"
    @State private var mode: GameMode = .survival
    @State private var difficulty: GameDifficulty = .normal

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.1, blue: 0.14), Color(red: 0.12, green: 0.1, blue: 0.1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text("New World")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.58))
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("World name").font(.caption).foregroundStyle(.white.opacity(0.7))
                        TextField("World name", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("worldNameField")
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Seed (number or words)").font(.caption).foregroundStyle(.white.opacity(0.7))
                        TextField("Seed", text: $seedText)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("worldSeedField")
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mode").font(.caption).foregroundStyle(.white.opacity(0.7))
                    Picker("Mode", selection: $mode) {
                        ForEach(GameMode.allCases) { m in Text(m.title).tag(m) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("worldModePicker")
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Difficulty").font(.caption).foregroundStyle(.white.opacity(0.7))
                    Picker("Difficulty", selection: $difficulty) {
                        ForEach(GameDifficulty.allCases) { d in Text(d.title).tag(d) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("worldDifficultyPicker")
                }
                Text(modeDescription)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Cancel") {
                        model.uiClick()
                        dismiss()
                    }
                        .buttonStyle(SecondaryPillButtonStyle())
                    Button("Create World") {
                        model.uiClick()
                        model.createWorld(name: name, seedText: seedText, mode: mode, difficulty: difficulty)
                        dismiss()
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                    .accessibilityIdentifier("createWorldButton")
                }
            }
            .padding(20)
            }
            .padding(20)
            .frame(maxWidth: 520)
            .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.1), lineWidth: 1))
            .padding(16)
        }
    }

    private var modeDescription: String {
        switch mode {
        case .survival: return "Gather, craft, eat, and fight. Beat the Unlit on normal difficulty in any mode."
        case .creative: return "Fly freely, place blocks without using items, and break blocks instantly. Bosses and The Unlit ending still unlock."
        case .peaceful: return "No hostile creatures spawn. Bosses can still be awakened at arena beacons."
        }
    }
}

struct TitleSettingsSheet: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var showControls = false
    @State private var showAvatar = false

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.1, blue: 0.13).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("Settings")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.58))
                Toggle("Show touch controls", isOn: Binding(get: { model.touchControls }, set: { model.setTouchControls($0) }))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("touchControlsToggle")
                Toggle("Music on", isOn: Binding(get: { model.musicEnabled }, set: { model.setMusicEnabled($0) }))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("musicEnabledToggle")
                Toggle("Sound effects on", isOn: Binding(get: { model.sfxEnabled }, set: { model.setSfxEnabled($0) }))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("sfxEnabledToggle")
                HStack {
                    Text("Mouse sensitivity").foregroundStyle(.white)
                    Slider(value: Binding(get: { model.lookSensitivity }, set: { model.setSensitivity($0) }), in: 0.3...2.5)
                    Text(String(format: "%.1f×", model.lookSensitivity)).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                }
                Toggle("Invert look", isOn: Binding(get: { model.invertLook }, set: { model.setInvertLook($0) }))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("invertLookToggle")
                AudioVolumeControls(model: model)
                Button("Remap Touch & Controller Controls…") {
                    model.uiClick()
                    showControls = true
                }
                .buttonStyle(SecondaryPillButtonStyle())
                .accessibilityIdentifier("openRemapButton")
                Button("Edit Avatar…") {
                    model.uiClick()
                    showAvatar = true
                }
                .buttonStyle(SecondaryPillButtonStyle())
                .accessibilityIdentifier("openAvatarButton")
                Text("On iPhone and iPad, drag the left stick to move and drag the rest of the screen to look. Turn touch controls off when you use a keyboard, mouse or controller.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                HStack {
                    Spacer()
                    Button("Done") {
                        model.uiClick()
                        dismiss()
                    }
                        .buttonStyle(PrimaryPillButtonStyle())
                        .accessibilityIdentifier("settingsDoneButton")
                }
            }
            .padding(20)
            .frame(maxWidth: 480)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 18))
            .padding(16)
        }
        .sheet(isPresented: $showControls) { ControlRemapSheet(model: model) }
        .sheet(isPresented: $showAvatar) { AvatarEditorSheet(model: model) }
    }
}

/// Settings screen for remapping the six touch buttons, their handedness and controller buttons.
struct ControlRemapSheet: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.1, blue: 0.13).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Control Settings")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.58))
                    Text("TOUCH CONTROLS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    Toggle("Show touch controls", isOn: Binding(get: { model.touchControls }, set: { model.setTouchControls($0) }))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("remapTouchToggle")
                    Toggle("Left-handed layout (joystick on the right)", isOn: Binding(get: { model.controls.touchLeftHanded }, set: { model.setTouchLeftHanded($0) }))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("leftHandedToggle")
                    ForEach(TouchSlot.allCases, id: \.self) { slot in
                        HStack(spacing: 8) {
                            Text(slot.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            Spacer(minLength: 8)
                            Picker(slot.title, selection: Binding(
                                get: { model.controls.touch.action(for: slot) },
                                set: { model.assignTouchAction($0, to: slot) }
                            )) {
                                ForEach(TouchAction.allCases, id: \.self) { action in Text(action.title).tag(action) }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: 230)
                            .accessibilityIdentifier("touchSlot-\(slot.rawValue)")
                        }
                    }
                    Text("Each touch button can do any action. Picking an action that is already on another button swaps the two buttons.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    Divider().overlay(Color.white.opacity(0.16))
                    Text("CONTROLLER BUTTONS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    ForEach(ControllerAction.allCases, id: \.self) { action in
                        HStack(spacing: 8) {
                            Text(action.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            Spacer(minLength: 8)
                            Picker(action.title, selection: Binding(
                                get: { model.controls.controller.button(for: action) },
                                set: { model.assignControllerButton($0, to: action) }
                            )) {
                                ForEach(ControllerButton.allCases, id: \.self) { button in Text(button.title).tag(button) }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: 230)
                            .accessibilityIdentifier("controllerAction-\(action.rawValue)")
                        }
                    }
                    Text("The sticks always move and look. Picking a button that is already in use swaps the two actions. Changes save at once.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    HStack {
                        Button("Reset to Defaults") {
                            model.uiClick()
                            model.resetControls()
                        }
                        .buttonStyle(SecondaryPillButtonStyle())
                        .accessibilityIdentifier("resetControlsButton")
                        Spacer()
                        Button("Done") {
                            model.uiClick()
                            dismiss()
                        }
                        .buttonStyle(PrimaryPillButtonStyle())
                        .accessibilityIdentifier("remapDoneButton")
                    }
                    .padding(.top, 4)
                }
                .padding(20)
                .frame(maxWidth: 540)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 18))
                .padding(16)
            }
        }
    }
}

/// Shared music and sound-effect volume sliders used by the title settings sheet and pause menu.
struct AudioVolumeControls: View {
    @ObservedObject var model: GameModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "music.note").foregroundStyle(.white.opacity(0.75))
                Text("Music volume").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                Slider(value: Binding(get: { model.musicVolume }, set: { model.setMusicVolume($0) }), in: 0...1)
                    .accessibilityIdentifier("musicVolumeSlider")
                Text("\(Int(model.musicVolume * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.75)).frame(width: 38, alignment: .trailing)
            }
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.2").foregroundStyle(.white.opacity(0.75))
                Text("Sound volume").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                Slider(value: Binding(get: { model.sfxVolume }, set: { model.setSfxVolume($0) }), in: 0...1)
                    .accessibilityIdentifier("sfxVolumeSlider")
                Text("\(Int(model.sfxVolume * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.75)).frame(width: 38, alignment: .trailing)
            }
        }
    }
}

struct PrimaryPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color(red: 0.12, green: 0.08, blue: 0.04))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(LinearGradient(colors: [Color(red: 1.0, green: 0.8, blue: 0.42), Color(red: 0.92, green: 0.55, blue: 0.24)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SecondaryPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Color.white.opacity(configuration.isPressed ? 0.2 : 0.11), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1))
    }
}
