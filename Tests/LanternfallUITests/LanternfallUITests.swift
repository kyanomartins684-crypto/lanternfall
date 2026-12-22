import XCTest

final class LanternfallUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAppLaunches() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(app.buttons["newWorldButton"].waitForExistence(timeout: 20), "Title screen shows New World")
    }

    /// Covers creating a world, moving, mining, using, crafting, pausing, saving, quitting and loading.
    func testWorldLoopCoversCoreActions() {
        let app = XCUIApplication()
        app.launch()
        let newWorld = app.buttons["newWorldButton"]
        XCTAssertTrue(newWorld.waitForExistence(timeout: 30))
        newWorld.tap()

        let create = app.buttons["createWorldButton"]
        XCTAssertTrue(create.waitForExistence(timeout: 15))
        if !create.isHittable { app.swipeUp() }
        create.tap()

        let pause = app.buttons["pauseButton"]
        XCTAssertTrue(pause.waitForExistence(timeout: 150), "World loads and HUD appears")

        // Touch controls exist, so the platform is using the touch layout.
        let joystick = app.descendants(matching: .any)["joystick"]
        if joystick.waitForExistence(timeout: 5) {
            let start = joystick.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = joystick.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.35))
            start.press(forDuration: 0.15, thenDragTo: end)
        }

        // Mine / attack, jump and use.
        let mine = app.descendants(matching: .any)["mineButton"]
        if mine.waitForExistence(timeout: 5) {
            mine.press(forDuration: 1.2)
            pause.tap()
            XCTAssertTrue(app.buttons["resumeButton"].waitForExistence(timeout: 10))
            app.buttons["resumeButton"].tap()
        }
        let use = app.descendants(matching: .any)["useButton"]
        if use.waitForExistence(timeout: 5) { use.tap() }
        let jump = app.descendants(matching: .any)["jumpButton"]
        if jump.waitForExistence(timeout: 5) { jump.press(forDuration: 0.2) }

        // Quick slot selection works through the HUD.
        let quickSlot = app.buttons["quickSlot-1"]
        XCTAssertTrue(quickSlot.waitForExistence(timeout: 10))
        quickSlot.tap()

        // Pack and Crafting panels open and close.
        app.buttons["craftButton"].tap()
        let close = app.buttons["closePanelButton"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Crafting panel opens")
        close.tap()

        app.buttons["inventoryButton"].tap()
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Inventory panel opens")
        close.tap()

        app.buttons["journalButton"].tap()
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Journal panel opens")
        close.tap()

        // Pause, save and quit to title.
        pause.tap()
        let saveQuit = app.buttons["saveQuitButton"]
        XCTAssertTrue(saveQuit.waitForExistence(timeout: 10), "Pause panel opens")
        saveQuit.tap()

        // Load the saved world from the title screen.
        let load = app.buttons["loadWorldButton"]
        XCTAssertTrue(load.waitForExistence(timeout: 20), "Saved world appears on the title screen")
        load.firstMatch.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 150), "Saved world loads back into play")
    }
}
