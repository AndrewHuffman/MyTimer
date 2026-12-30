import AppKit
import MyTimerCore

/// What one shown timer looks like right now. Equatable so surfaces can skip unchanged updates.
struct TimerSnapshot: Identifiable, Equatable {
    let id: UUID
    var name: String
    var isStopwatch: Bool
    var time: String
    var color: PaletteColor
    /// Swapped fill and text colors; alternates once a second to flash a finished timer.
    var inverted: Bool
    var paused: Bool
    var finished: Bool
}

/// A timer that has reached zero and has not been dismissed.
struct FinishedTimer: Identifiable, Equatable {
    let id: UUID
    var name: String
    var color: PaletteColor
    var endDate: Date
}

/// The app's one refresh loop. It turns store state into snapshots for every
/// surface (menu bar, floating window, finish alert), plays the finish sound,
/// and arms the single wake-up for the moment something next changes.
@MainActor
final class DisplayCoordinator: NSObject {
    let store: TimerStore
    /// Up to four timers, oldest first.
    private(set) var visible: [TimerSnapshot] = []
    /// Every finished timer, oldest first.
    private(set) var finished: [FinishedTimer] = []

    private let scheduler = TickScheduler()
    private let alertPlayer = AlertPlayer()
    private var observers: [() -> Void] = []
    private var isRefreshing = false

    init(store: TimerStore) {
        self.store = store
        super.init()

        store.onChange = { [weak self] in self?.refresh() }
        scheduler.onFire = { [weak self] in self?.refresh() }

        // Sleep and clock changes move "now" under us; re-sync when they happen.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(timeDidJump), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(timeDidJump), name: .NSSystemClockDidChange, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(timeDidJump), name: .NSSystemTimeZoneDidChange, object: nil)
    }

    /// Registers a surface to be told after every refresh.
    func addObserver(_ observer: @escaping () -> Void) {
        observers.append(observer)
    }

    @objc private func timeDidJump() {
        refresh()
    }

    func refresh() {
        // Marking timers as alerted changes the store, which calls back in here.
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let now = Date()

        let due = store.timers.filter { $0.isFinished(at: now) && !$0.alerted }
        if !due.isEmpty {
            store.markAlerted(due.map(\.id))
            alertPlayer.play(store.settings.soundName)
        }

        var nextWake: TimeInterval?
        func wake(in interval: TimeInterval) {
            nextWake = min(nextWake ?? interval, interval)
        }

        let shown = TimerSelection.visible(store.timers, at: now)
        visible = shown.map { timer in
            let remaining = timer.remaining(at: now)
            let isFinished = timer.isFinished(at: now)
            if isFinished {
                // Flashing needs every second even when the text changes less often.
                let overdue = -remaining
                wake(in: overdue.rounded(.down) + 1 - overdue)
            } else if !timer.isPaused {
                wake(in: timer.secondsUntilDisplayChange(at: now))
            }
            return TimerSnapshot(
                id: timer.id,
                name: timer.name,
                isStopwatch: timer.isStopwatch,
                time: timer.displayText(at: now),
                color: Palette.color(id: timer.colorID),
                inverted: isFinished && Int(-remaining) % 2 == 0,
                paused: timer.isPaused,
                finished: isFinished
            )
        }

        // A running countdown that is not shown still has to be noticed when it ends.
        let shownIDs = Set(shown.map(\.id))
        for timer in store.timers where !shownIDs.contains(timer.id) && !timer.isPaused && !timer.isStopwatch {
            let remaining = timer.remaining(at: now)
            if remaining > 0 { wake(in: remaining) }
        }

        finished = store.timers
            .filter { $0.isFinished(at: now) }
            .sorted { $0.endDate < $1.endDate }
            .map { FinishedTimer(id: $0.id, name: $0.name, color: Palette.color(id: $0.colorID), endDate: $0.endDate) }

        scheduler.schedule(after: nextWake)
        observers.forEach { $0() }
    }
}
