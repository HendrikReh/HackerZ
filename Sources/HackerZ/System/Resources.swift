import Foundation

/// The files the app brings along.
enum Resources {
    /// `Bundle.module` stops the app if the bundle is not where the build left it, so look for it by hand.
    nonisolated static func folder(_ name: String) -> URL? {
        let places = [Bundle.main.resourceURL, Bundle.main.bundleURL].compactMap { $0 }
        return places.flatMap { place in
            let bundle = place.appending(path: "HackerZ_HackerZ.bundle")
            return [bundle.appending(path: name), bundle.appending(path: "Contents/Resources/" + name)]
        }.first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
