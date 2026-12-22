import Foundation

extension Foundation.Bundle {
    static let module: Bundle = {
        let mainPath = Bundle.main.bundleURL.appendingPathComponent("LanternCore_LanternCore.bundle").path
        let buildPath = "/Users/kyano/.config/freebuff-desktop/local-projects/a1140782-e477-49c7-bcfd-f2b899761f5e/Packages/LanternCore/.build/x86_64-apple-macosx/debug/LanternCore_LanternCore.bundle"

        let preferredBundle = Bundle(path: mainPath)

        guard let bundle = preferredBundle ?? Bundle(path: buildPath) else {
            // Users can write a function called fatalError themselves, we should be resilient against that.
            Swift.fatalError("could not load resource bundle: from \(mainPath) or \(buildPath)")
        }

        return bundle
    }()
}