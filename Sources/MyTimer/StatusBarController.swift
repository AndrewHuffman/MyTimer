import AppKit
import MyTimerCore
import SwiftUI

/// One reusable menu bar position for a timer. The slots are created once and
/// shown or hidden as needed. A slot with an idle image never hides: with no
/// timer it shows that image, so the control icon turns into a pill in place.
@MainActor
private final class TimerSlot {
    /// Space between neighbouring pills.
    private static let gap: CGFloat = 4

    let item: NSStatusItem
    let pill = TimerPillView()
    var timerID: UUID?
    private let idleImage: NSImage?

    init(target: AnyObject, action: Selector, idleImage: NSImage? = nil) {
        self.idleImage = idleImage
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = target
            button.action = action
            pill.frame = button.bounds
            pill.autoresizingMask = [.width, .height]
            button.addSubview(pill)
        }
        hide()
    }

    func show(_ content: PillContent, timerID: UUID) {
        self.timerID = timerID
        pill.content = content
        if item.button?.image != nil { item.button?.image = nil }
        let length = pill.pillWidth + Self.gap
        if item.length != length { item.length = length }
        if !item.isVisible { item.isVisible = true }
    }

    func hide() {
        timerID = nil
        pill.content = nil
        guard let idleImage else {
            if item.isVisible { item.isVisible = false }
            return
        }
        if item.button?.image !== idleImage { item.button?.image = idleImage }
        if item.length != NSStatusItem.squareLength { item.length = NSStatusItem.squareLength }
    }

    /// Where the item sits in the menu bar right now.
    var screenX: CGFloat { item.button?.window?.frame.minX ?? 0 }

    func owns(_ window: NSWindow) -> Bool { item.button?.window === window }
}

/// The menu bar surface: up to four timer pills and the quick-add popover.
/// With no timer to show, the first slot is the stopwatch control icon.
@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let store: TimerStore
    private let coordinator: DisplayCoordinator
    private var slots: [TimerSlot] = []
    private let popover = NSPopover()
    private var isUpdating = false

    init(coordinator: DisplayCoordinator) {
        self.coordinator = coordinator
        store = coordinator.store
        super.init()

        let icon = NSImage(systemSymbolName: "timer", accessibilityDescription: "MyTimer")
        slots = (0..<TimerSelection.menuBarLimit).map { index in
            TimerSlot(target: self, action: #selector(itemClicked(_:)), idleImage: index == 0 ? icon : nil)
        }
        // Timers are matched to slots by position, so re-match whenever the menu
        // bar moves a slot: after it lays out a newly shown one, or a Command-drag.
        // (Not filtered by object: a slot's window may not exist yet.)
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowDidMove(_:)), name: NSWindow.didMoveNotification, object: nil)

        popover.behavior = .transient
        popover.delegate = self
    }

    /// Maps the coordinator's snapshots onto the pills.
    func update() {
        // Showing a slot can move others, which calls back in here.
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }

        let visible = store.settings.showInMenuBar ? coordinator.visible : []
        // The first visible.count slots show timers; slot 0 is always among them,
        // so the control icon is what turns into a pill. Unused slots hide (slot 0
        // back to the icon).
        for slot in slots.dropFirst(visible.count) {
            slot.hide()
        }
        // macOS, not creation order, decides where a slot appears when it is
        // shown, so match by where the slots are: oldest timer rightmost, newer
        // ones to its left (the same order as the floating window).
        let used = slots.prefix(visible.count).enumerated()
            .sorted { ($0.element.screenX, $1.offset) > ($1.element.screenX, $0.offset) }
            .map(\.element)
        for (snapshot, slot) in zip(visible, used) {
            slot.show(
                PillContent(
                    time: snapshot.time,
                    color: snapshot.color,
                    inverted: snapshot.inverted,
                    dimmed: snapshot.paused
                ),
                timerID: snapshot.id
            )
        }
    }

    @objc private func windowDidMove(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              slots.contains(where: { $0.owns(window) }) else { return }
        update()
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

    /// Opens the quick-add popover under the control icon (or the pill it became).
    func showPopover() {
        guard !popover.isShown, let button = slots.first?.item.button else { return }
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
