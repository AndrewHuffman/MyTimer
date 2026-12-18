import AppKit
import MyTimerCore
import SwiftUI

/// One reusable menu bar position for a timer. The four slots are created
/// once and shown or hidden as needed.
@MainActor
private final class TimerSlot {
    let item: NSStatusItem
    let pill = TimerPillView()
    var timerID: UUID?

    init(target: AnyObject, action: Selector) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.isVisible = false
        if let button = item.button {
            button.target = target
            button.action = action
            pill.frame = button.bounds
            pill.autoresizingMask = [.width, .height]
            button.addSubview(pill)
        }
    }

    func show(_ content: PillContent, timerID: UUID) {
        self.timerID = timerID
        pill.content = content
        let length = pill.pillWidth + 6
        if item.length != length { item.length = length }
        if !item.isVisible { item.isVisible = true }
    }

    func hide() {
        timerID = nil
        pill.content = nil
        if item.isVisible { item.isVisible = false }
    }
}

/// The menu bar surface: the control icon, up to four timer pills, and the
/// quick-add popover.
@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private static let maxNameLength = 12

    private let store: TimerStore
    private let coordinator: DisplayCoordinator
    private let controlItem: NSStatusItem
    private var slots: [TimerSlot] = []
    private let popover = NSPopover()

    init(coordinator: DisplayCoordinator) {
        self.coordinator = coordinator
        store = coordinator.store
        controlItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = controlItem.button {
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "MyTimer")
            button.target = self
            button.action = #selector(itemClicked(_:))
        }
        slots = (0..<TimerSelection.menuBarLimit).map { _ in
            TimerSlot(target: self, action: #selector(itemClicked(_:)))
        }

        popover.behavior = .transient
        popover.delegate = self
    }

    /// Maps the coordinator's snapshots onto the pills.
    func update() {
        let visible = store.settings.showInMenuBar ? coordinator.visible : []
        // Oldest timer in the last slot, newest in slot 0 beside the control icon.
        for (index, slot) in slots.enumerated() {
            let position = visible.count - 1 - index
            guard position >= 0 else {
                slot.hide()
                continue
            }
            let snapshot = visible[position]
            slot.show(
                PillContent(
                    name: store.settings.showNames ? Self.shortName(snapshot.name) : nil,
                    time: snapshot.time,
                    color: snapshot.color,
                    inverted: snapshot.inverted,
                    dimmed: snapshot.paused
                ),
                timerID: snapshot.id
            )
        }
    }

    private static func shortName(_ name: String) -> String {
        name.count > maxNameLength ? name.prefix(maxNameLength - 1) + "…" : name
    }

    // MARK: - Clicks and popover

    @objc private func itemClicked(_ sender: NSStatusBarButton) {
        // Clicking a finished timer dismisses it.
        if let slot = slots.first(where: { $0.item.button === sender }),
           let id = slot.timerID,
           let timer = store.timers.first(where: { $0.id == id }),
           timer.isFinished(at: Date()) {
            store.remove(id)
            return
        }
        togglePopover(from: sender)
    }

    /// Opens the quick-add popover under the control icon.
    func showPopover() {
        guard !popover.isShown, let button = controlItem.button else { return }
        togglePopover(from: button)
    }

    private func togglePopover(from button: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        // Built fresh each time, so no SwiftUI work happens while it is closed.
        let host = NSHostingController(rootView: PopoverView(store: store) { [weak self] in
            self?.popover.performClose(nil)
        })
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        host.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }
}
