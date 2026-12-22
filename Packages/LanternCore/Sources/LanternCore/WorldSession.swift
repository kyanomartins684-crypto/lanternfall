import Foundation

/// App-level world lifecycle: open a new world, save it, quit to title, list saved worlds and
/// reopen one. The app's `GameModel` uses this exact path, so saving and reopening can be
/// tested without launching the app or creating a Metal renderer.
public final class WorldSession: @unchecked Sendable {
    public let store: SaveStore
    public private(set) var currentSaveID: UUID?
    public private(set) var engine: GameEngine?
    public private(set) var lastSavedText: String = ""
    private let lock = NSLock()

    public init(store: SaveStore = .shared) {
        self.store = store
    }

    public func worlds() -> [SavedWorldInfo] {
        store.list()
    }

    /// Prepares a fresh session with no saved ID. The next save creates a new world file.
    public func beginNewWorld() {
        lock.lock(); defer { lock.unlock() }
        currentSaveID = nil
        engine = nil
        lastSavedText = ""
    }

    /// Makes an engine the current world, with its existing save ID (or nil for a new world).
    public func adopt(engine: GameEngine, id: UUID?) {
        lock.lock(); defer { lock.unlock() }
        self.engine = engine
        currentSaveID = id
    }

    /// Saves the current engine. Uses the current save ID, or a new ID on the first save.
    @discardableResult
    public func saveCurrent(silent: Bool = false) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let engine = engine else {
            lastSavedText = "No world open"
            return false
        }
        let id = currentSaveID ?? UUID()
        if let saved = store.save(engine: engine, id: id) {
            currentSaveID = saved
            lastSavedText = "Saved"
            if !silent { engine.toast("World saved.") }
            return true
        }
        lastSavedText = "Save failed"
        engine.toast("Could not save the world.")
        return false
    }

    /// Loads a saved world and makes it current. Returns nil if the file is missing or broken.
    @discardableResult
    public func loadWorld(id: UUID) -> GameEngine? {
        guard let loaded = store.load(id: id) else { return nil }
        lock.lock(); defer { lock.unlock() }
        currentSaveID = id
        engine = loaded
        lastSavedText = ""
        return loaded
    }

    public func deleteWorld(id: UUID) {
        store.delete(id: id)
        lock.lock(); defer { lock.unlock() }
        if currentSaveID == id {
            currentSaveID = nil
            engine = nil
        }
    }

    /// Saves if asked, then closes the current world and returns to the title screen state.
    @discardableResult
    public func quitToTitle(save: Bool) -> Bool {
        var saved = true
        if save { saved = saveCurrent(silent: true) }
        lock.lock(); defer { lock.unlock() }
        engine = nil
        currentSaveID = nil
        return saved
    }
}
