import Foundation
import Observation

/// How the floating window arranges timers.
public enum FloatingLayout: String, Codable, Sendable {
    /// Every shown timer as a tile, two per row.
    case grid
    /// Every shown timer as a compact one-line row, stacked.
    case rows
    /// One timer, large.
    case single
    /// One timer as a compact one-line row.
    case singleRow

    /// True for the layouts that show one timer at a time.
    public var showsOneTimer: Bool { self == .single || self == .singleRow }
}

extension Comparable {
    /// The nearest value inside the range.
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    /// Name of a system sound; empty for silence.
    public var soundName: String
    /// Show timers as pills in the menu bar.
    public var showInMenuBar: Bool
    /// Show the always-on-top floating timer window.
    public var showFloatingPanel: Bool
    /// Show a window over everything when a timer finishes.
    public var showFinishAlert: Bool
    public var floatingLayout: FloatingLayout
    /// Size multiplier for the floating window.
    public var floatingScale: Double
    /// Opacity of the floating window; 1 is solid.
    public var floatingOpacity: Double

    public static let floatingScaleRange: ClosedRange<Double> = 0.7...3
    /// Stops well short of invisible, so the window can always be found.
    public static let floatingOpacityRange: ClosedRange<Double> = 0.2...1

    public init(
        soundName: String = "Glass",
        showInMenuBar: Bool = true,
        showFloatingPanel: Bool = true,
        showFinishAlert: Bool = true,
        floatingLayout: FloatingLayout = .grid,
        floatingScale: Double = 1,
        floatingOpacity: Double = 1
    ) {
        self.soundName = soundName
        self.showInMenuBar = showInMenuBar
        self.showFloatingPanel = showFloatingPanel
        self.showFinishAlert = showFinishAlert
        self.floatingLayout = floatingLayout
        self.floatingScale = floatingScale
        self.floatingOpacity = floatingOpacity
    }

    /// Missing keys fall back to defaults and unknown ones (such as the removed
    /// showNames) are ignored, so older state files keep loading.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        func bool(_ key: CodingKeys, _ fallback: Bool) throws -> Bool {
            try container.decodeIfPresent(Bool.self, forKey: key) ?? fallback
        }
        soundName = try container.decodeIfPresent(String.self, forKey: .soundName) ?? defaults.soundName
        showInMenuBar = try bool(.showInMenuBar, defaults.showInMenuBar)
        showFloatingPanel = try bool(.showFloatingPanel, defaults.showFloatingPanel)
        showFinishAlert = try bool(.showFinishAlert, defaults.showFinishAlert)
        floatingLayout = try container.decodeIfPresent(FloatingLayout.self, forKey: .floatingLayout)
            ?? defaults.floatingLayout
        floatingScale = try (container.decodeIfPresent(Double.self, forKey: .floatingScale)
            ?? defaults.floatingScale).clamped(to: Self.floatingScaleRange)
        floatingOpacity = try (container.decodeIfPresent(Double.self, forKey: .floatingOpacity)
            ?? defaults.floatingOpacity).clamped(to: Self.floatingOpacityRange)
    }
}

/// Picks which timers are shown in the menu bar and the floating window.
public enum TimerSelection {
    public static let menuBarLimit = 4

    /// Finished timers win a slot first, then running stopwatches (newest first:
    /// unlike countdowns, they never call for attention themselves), then running
    /// countdowns ending soonest, then paused ones. The winners are returned in creation order so they
    /// keep a stable position in the menu bar.
    public static func visible(
        _ timers: [TimerItem],
        at now: Date,
        limit: Int = menuBarLimit
    ) -> [TimerItem] {
        guard timers.count > limit else { return timers.sorted { $0.createdAt < $1.createdAt } }

        func rank(_ timer: TimerItem) -> (Int, TimeInterval) {
            if timer.isFinished(at: now) { return (0, timer.endDate.timeIntervalSince(now)) }
            if timer.isPaused { return (3, abs(timer.remaining(at: now))) }
            if timer.isStopwatch { return (1, timer.elapsed(at: now)) }
            return (2, timer.remaining(at: now))
        }
        return timers
            .sorted { rank($0) < rank($1) }
            .prefix(limit)
            .sorted { $0.createdAt < $1.createdAt }
    }
}

/// The app's state: the timer list and settings, saved as JSON on every
/// change (never on ticks).
@MainActor
@Observable
public final class TimerStore {
    public private(set) var timers: [TimerItem] = []
    public private(set) var settings = AppSettings()

    /// Called after any change, for non-SwiftUI observers.
    @ObservationIgnored public var onChange: (() -> Void)?
    @ObservationIgnored private let fileURL: URL?

    private struct Persisted: Codable {
        var timers: [TimerItem]
        var settings: AppSettings
    }

    /// - Parameter fileURL: where state is saved; nil keeps it in memory only.
    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL
        load()
    }

    // MARK: - Timers

    @discardableResult
    public func add(_ parsed: ParsedTimer, now: Date = Date()) -> TimerItem {
        let item = TimerItem(
            name: parsed.name.isEmpty ? nextDefaultName("Timer") : parsed.name,
            colorID: Palette.nextColorID(used: timers.map(\.colorID)),
            endDate: parsed.endDate,
            originalDuration: parsed.duration,
            createdAt: now
        )
        timers.append(item)
        changed()
        return item
    }

    /// Starts a stopwatch from zero.
    @discardableResult
    public func addStopwatch(name: String = "", now: Date = Date()) -> TimerItem {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = TimerItem(
            kind: .stopwatch,
            name: trimmed.isEmpty ? nextDefaultName("Stopwatch") : trimmed,
            colorID: Palette.nextColorID(used: timers.map(\.colorID)),
            endDate: now,
            originalDuration: 0,
            createdAt: now
        )
        timers.append(item)
        changed()
        return item
    }

    public func remove(_ id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers.remove(at: index)
        changed()
    }

    public func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate(id) { $0.name = trimmed }
    }

    public func setColor(_ id: UUID, colorID: String) {
        mutate(id) { $0.colorID = colorID }
    }

    public func togglePause(_ id: UUID, now: Date = Date()) {
        mutate(id) { timer in
            if timer.isPaused { timer.resume(at: now) } else { timer.pause(at: now) }
        }
    }

    public func extend(_ id: UUID, by seconds: TimeInterval, now: Date = Date()) {
        mutate(id) { $0.extend(by: seconds, at: now) }
    }

    public func restart(_ id: UUID, now: Date = Date()) {
        mutate(id) { $0.restart(at: now) }
    }

    /// Records that the finish sound has played, so it does not repeat.
    public func markAlerted(_ ids: [UUID]) {
        var didChange = false
        for index in timers.indices where ids.contains(timers[index].id) && !timers[index].alerted {
            timers[index].alerted = true
            didChange = true
        }
        if didChange { changed() }
    }

    // MARK: - Settings

    public func updateSettings(_ body: (inout AppSettings) -> Void) {
        var updated = settings
        body(&updated)
        guard updated != settings else { return }
        settings = updated
        changed()
    }

    // MARK: - Internals

    private func mutate(_ id: UUID, _ body: (inout TimerItem) -> Void) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        var timer = timers[index]
        body(&timer)
        guard timer != timers[index] else { return }
        timers[index] = timer
        changed()
    }

    /// "Timer N" or "Stopwatch N" with the smallest N not already in use.
    private func nextDefaultName(_ prefix: String) -> String {
        let names = Set(timers.map(\.name))
        var number = 1
        while names.contains("\(prefix) \(number)") { number += 1 }
        return "\(prefix) \(number)"
    }

    private func changed() {
        save()
        onChange?()
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let persisted = try? JSONDecoder().decode(Persisted.self, from: data) else { return }
        timers = persisted.timers
        settings = persisted.settings
    }

    private func save() {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(Persisted(timers: timers, settings: settings))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("MyTimer: could not save state: \(error.localizedDescription)")
        }
    }
}
