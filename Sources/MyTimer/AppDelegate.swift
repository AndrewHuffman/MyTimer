import AppKit
import MyTimerCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: DisplayCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let stateURL = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MyTimer", isDirectory: true)
            .appendingPathComponent("state.json")
        let coordinator = DisplayCoordinator(store: TimerStore(fileURL: stateURL))
        let statusBar = StatusBarController(coordinator: coordinator)

        // The coordinator keeps the status bar alive through this closure.
        coordinator.addObserver {
            statusBar.update()
        }
        coordinator.refresh()
        self.coordinator = coordinator
    }
}
