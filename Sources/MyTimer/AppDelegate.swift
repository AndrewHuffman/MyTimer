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
        let floatingPanel = FloatingPanelController(coordinator: coordinator) {
            statusBar.showPopover()
        }
        let finishAlert = FinishAlertController(coordinator: coordinator)

        // The coordinator keeps the three surfaces alive through this closure.
        coordinator.addObserver {
            statusBar.update()
            floatingPanel.update()
            finishAlert.update()
        }
        coordinator.refresh()
        self.coordinator = coordinator
    }
}
