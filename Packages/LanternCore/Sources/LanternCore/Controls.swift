import Foundation

// MARK: Touch controls

/// What an on-screen touch button does.
public enum TouchAction: String, CaseIterable, Codable, Sendable {
    case jump, sneak, use, glide, mine, sprint

    public var title: String {
        switch self {
        case .jump: return "Jump"
        case .sneak: return "Sneak"
        case .use: return "Use"
        case .glide: return "Glide"
        case .mine: return "Mine / Attack"
        case .sprint: return "Run"
        }
    }

    public var systemImage: String {
        switch self {
        case .jump: return "arrow.up"
        case .sneak: return "arrow.down"
        case .use: return "hand.tap.fill"
        case .glide: return "wind"
        case .mine: return "hammer.fill"
        case .sprint: return "figure.run"
        }
    }

    /// Stable accessibility identifier of the button that performs this action.
    public var buttonID: String {
        switch self {
        case .jump: return "jumpButton"
        case .sneak: return "sneakButton"
        case .use: return "useButton"
        case .glide: return "glideButton"
        case .mine: return "mineButton"
        case .sprint: return "sprintButton"
        }
    }
}

/// A physical on-screen button slot. The player can assign any touch action to each slot.
public enum TouchSlot: String, CaseIterable, Codable, Sendable {
    case smallTop, smallBottom, middle, side, large, run

    public var title: String {
        switch self {
        case .smallTop: return "Top small button"
        case .smallBottom: return "Bottom small button"
        case .middle: return "Middle button"
        case .side: return "Side button"
        case .large: return "Large button"
        case .run: return "Far right button"
        }
    }
}

/// Which action each touch button performs. Always a one-to-one mapping, so every action
/// stays reachable. Assigning an action that is already on another slot swaps the two slots.
public struct TouchBindings: Codable, Equatable, Sendable {
    public var smallTop: TouchAction
    public var smallBottom: TouchAction
    public var middle: TouchAction
    public var side: TouchAction
    public var large: TouchAction
    public var run: TouchAction

    public static let defaults = TouchBindings(
        smallTop: .jump, smallBottom: .sneak, middle: .use, side: .glide, large: .mine, run: .sprint
    )

    public init(smallTop: TouchAction, smallBottom: TouchAction, middle: TouchAction,
                side: TouchAction, large: TouchAction, run: TouchAction) {
        self.smallTop = smallTop
        self.smallBottom = smallBottom
        self.middle = middle
        self.side = side
        self.large = large
        self.run = run
    }

    public init() { self = .defaults }

    public func action(for slot: TouchSlot) -> TouchAction {
        switch slot {
        case .smallTop: return smallTop
        case .smallBottom: return smallBottom
        case .middle: return middle
        case .side: return side
        case .large: return large
        case .run: return run
        }
    }

    public func slot(for action: TouchAction) -> TouchSlot? {
        TouchSlot.allCases.first { self.action(for: $0) == action }
    }

    private mutating func set(_ action: TouchAction, on slot: TouchSlot) {
        switch slot {
        case .smallTop: smallTop = action
        case .smallBottom: smallBottom = action
        case .middle: middle = action
        case .side: side = action
        case .large: large = action
        case .run: run = action
        }
    }

    /// Assigns an action to a slot. If the action already lives on another slot, the old
    /// action of the target slot moves there.
    public mutating func assign(_ action: TouchAction, to slot: TouchSlot) {
        let previous = self.action(for: slot)
        if previous == action { return }
        if let other = self.slot(for: action) {
            set(previous, on: other)
        }
        set(action, on: slot)
    }

    public var isValid: Bool {
        Set(TouchSlot.allCases.map { action(for: $0) }).count == TouchAction.allCases.count
    }
}

// MARK: Controller buttons

/// What a game controller button does.
public enum ControllerAction: String, CaseIterable, Codable, Sendable {
    case jump, sneak, use, eat, attack, sprint, glide, quickNext, quickPrev

    public var title: String {
        switch self {
        case .jump: return "Jump / swim up"
        case .sneak: return "Sneak / descend"
        case .use: return "Use / place / talk"
        case .eat: return "Eat selected food"
        case .attack: return "Mine / attack"
        case .sprint: return "Sprint"
        case .glide: return "Glide"
        case .quickNext: return "Next quick slot"
        case .quickPrev: return "Previous quick slot"
        }
    }
}

/// A game controller button that can be assigned to one action.
public enum ControllerButton: String, CaseIterable, Codable, Sendable {
    case buttonA, buttonB, buttonX, buttonY
    case leftShoulder, rightShoulder, leftTrigger, rightTrigger
    case dpadUp, dpadDown, dpadLeft, dpadRight

    public var title: String {
        switch self {
        case .buttonA: return "A"
        case .buttonB: return "B"
        case .buttonX: return "X"
        case .buttonY: return "Y"
        case .leftShoulder: return "Left shoulder (LB)"
        case .rightShoulder: return "Right shoulder (RB)"
        case .leftTrigger: return "Left trigger (LT)"
        case .rightTrigger: return "Right trigger (RT)"
        case .dpadUp: return "D-pad up"
        case .dpadDown: return "D-pad down"
        case .dpadLeft: return "D-pad left"
        case .dpadRight: return "D-pad right"
        }
    }
}

/// Which controller button performs each action. Always one-to-one; reassigning a button that
/// is already in use swaps the two actions.
public struct ControllerBindings: Codable, Equatable, Sendable {
    public var jump: ControllerButton
    public var sneak: ControllerButton
    public var use: ControllerButton
    public var eat: ControllerButton
    public var attack: ControllerButton
    public var sprint: ControllerButton
    public var glide: ControllerButton
    public var quickNext: ControllerButton
    public var quickPrev: ControllerButton

    public static let defaults = ControllerBindings(
        jump: .buttonA, sneak: .leftTrigger, use: .buttonB, eat: .buttonY, attack: .rightTrigger,
        sprint: .leftShoulder, glide: .rightShoulder, quickNext: .buttonX, quickPrev: .dpadLeft
    )

    public init(jump: ControllerButton, sneak: ControllerButton, use: ControllerButton,
                eat: ControllerButton, attack: ControllerButton, sprint: ControllerButton,
                glide: ControllerButton, quickNext: ControllerButton, quickPrev: ControllerButton) {
        self.jump = jump
        self.sneak = sneak
        self.use = use
        self.eat = eat
        self.attack = attack
        self.sprint = sprint
        self.glide = glide
        self.quickNext = quickNext
        self.quickPrev = quickPrev
    }

    public init() { self = .defaults }

    public func button(for action: ControllerAction) -> ControllerButton {
        switch action {
        case .jump: return jump
        case .sneak: return sneak
        case .use: return use
        case .eat: return eat
        case .attack: return attack
        case .sprint: return sprint
        case .glide: return glide
        case .quickNext: return quickNext
        case .quickPrev: return quickPrev
        }
    }

    public func action(for button: ControllerButton) -> ControllerAction? {
        ControllerAction.allCases.first { self.button(for: $0) == button }
    }

    private mutating func set(_ button: ControllerButton, for action: ControllerAction) {
        switch action {
        case .jump: jump = button
        case .sneak: sneak = button
        case .use: use = button
        case .eat: eat = button
        case .attack: attack = button
        case .sprint: sprint = button
        case .glide: glide = button
        case .quickNext: quickNext = button
        case .quickPrev: quickPrev = button
        }
    }

    /// Assigns a button to an action. If the button is already used by another action, that
    /// action receives this action's old button.
    public mutating func assign(_ button: ControllerButton, to action: ControllerAction) {
        let previous = self.button(for: action)
        if previous == button { return }
        if let other = self.action(for: button) {
            set(previous, for: other)
        }
        set(button, for: action)
    }

    public var isValid: Bool {
        Set(ControllerAction.allCases.map { button(for: $0) }).count == ControllerAction.allCases.count
    }
}

// MARK: Combined settings and storage

public struct ControlSettings: Codable, Equatable, Sendable {
    public var touch: TouchBindings
    public var controller: ControllerBindings
    /// When true, the joystick sits on the right and the buttons on the left.
    public var touchLeftHanded: Bool

    public static let defaults = ControlSettings(touch: .defaults, controller: .defaults, touchLeftHanded: false)

    public init(touch: TouchBindings = .defaults, controller: ControllerBindings = .defaults, touchLeftHanded: Bool = false) {
        self.touch = touch
        self.controller = controller
        self.touchLeftHanded = touchLeftHanded
    }
}

/// Saves touch and controller remapping in UserDefaults as JSON under one key.
public final class ControlSettingsStore: @unchecked Sendable {
    public static let key = "lf.controlSettings"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> ControlSettings {
        guard let data = defaults.data(forKey: Self.key),
              let decoded = try? JSONDecoder().decode(ControlSettings.self, from: data),
              decoded.touch.isValid, decoded.controller.isValid else {
            return .defaults
        }
        return decoded
    }

    public func save(_ settings: ControlSettings) {
        guard settings.touch.isValid, settings.controller.isValid else { return }
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.key)
        }
    }

    public func reset() {
        defaults.removeObject(forKey: Self.key)
    }
}
