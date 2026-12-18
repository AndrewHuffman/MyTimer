import AppKit

/// Plays the built-in macOS alert sounds.
@MainActor
final class AlertPlayer {
    static let availableSounds: [String] = {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: "/System/Library/Sounds"),
            includingPropertiesForKeys: nil
        )) ?? []
        return urls.map { $0.deletingPathExtension().lastPathComponent }.sorted()
    }()

    private var current: NSSound?

    func play(_ name: String) {
        guard !name.isEmpty, let sound = NSSound(named: name) else { return }
        current?.stop()
        sound.play()
        current = sound
    }
}
