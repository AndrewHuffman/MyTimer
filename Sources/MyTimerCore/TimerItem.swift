import Foundation

/// One countdown or stopwatch. Time is stored as an absolute date, so nothing
/// has to be counted while it runs and sleep or a relaunch cannot make it drift.
///
/// A stopwatch is a countdown of zero length that never finishes: its
/// `endDate` is when it started and its remaining time is minus the elapsed time.
public struct TimerItem: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case countdown, stopwatch
    }

    public let id: UUID
    public let kind: Kind
    public var name: String
    public var colorID: String
    /// When the timer reaches zero (for a stopwatch, when it was at zero). Ignored while paused.
    public var endDate: Date
    /// Seconds left at the moment of pausing; nil while running or finished.
    public var pausedRemaining: TimeInterval?
    /// Length used by restart.
    public var originalDuration: TimeInterval
    public var createdAt: Date
    /// True once the finish sound has played for the current run.
    public var alerted: Bool

    public init(
        id: UUID = UUID(),
        kind: Kind = .countdown,
        name: String,
        colorID: String,
        endDate: Date,
        originalDuration: TimeInterval,
        createdAt: Date = Date(),
        pausedRemaining: TimeInterval? = nil,
        alerted: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.colorID = colorID
        self.endDate = endDate
        self.originalDuration = originalDuration
        self.createdAt = createdAt
        self.pausedRemaining = pausedRemaining
        self.alerted = alerted
    }

    /// Files saved before stopwatches existed have no kind; those are countdowns.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .countdown
        name = try container.decode(String.self, forKey: .name)
        colorID = try container.decode(String.self, forKey: .colorID)
        endDate = try container.decode(Date.self, forKey: .endDate)
        pausedRemaining = try container.decodeIfPresent(TimeInterval.self, forKey: .pausedRemaining)
        originalDuration = try container.decode(TimeInterval.self, forKey: .originalDuration)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        alerted = try container.decode(Bool.self, forKey: .alerted)
    }

    public var isStopwatch: Bool { kind == .stopwatch }
    public var isPaused: Bool { pausedRemaining != nil }

    /// Seconds left; zero or negative once finished (negative = overdue by that much,
    /// or a stopwatch's elapsed time).
    public func remaining(at now: Date) -> TimeInterval {
        pausedRemaining ?? endDate.timeIntervalSince(now)
    }

    public func isFinished(at now: Date) -> Bool {
        !isStopwatch && !isPaused && remaining(at: now) <= 0
    }

    /// Seconds counted so far by a stopwatch. Never negative, even if the clock is set back.
    public func elapsed(at now: Date) -> TimeInterval {
        max(0, -remaining(at: now))
    }

    public func displayText(at now: Date) -> String {
        isStopwatch
            ? TimeDisplay.text(elapsed: elapsed(at: now))
            : TimeDisplay.text(remaining: remaining(at: now))
    }

    /// Seconds until `displayText(at:)` next returns something different, while running.
    public func secondsUntilDisplayChange(at now: Date) -> TimeInterval {
        isStopwatch
            ? TimeDisplay.secondsUntilChange(elapsed: elapsed(at: now))
            : TimeDisplay.secondsUntilChange(remaining: remaining(at: now))
    }

    public mutating func pause(at now: Date) {
        guard !isPaused, !isFinished(at: now) else { return }
        pausedRemaining = remaining(at: now)
    }

    public mutating func resume(at now: Date) {
        guard let left = pausedRemaining else { return }
        endDate = now.addingTimeInterval(left)
        pausedRemaining = nil
    }

    /// Adds time. A finished timer starts again with just the added amount.
    /// Does nothing to a stopwatch.
    public mutating func extend(by seconds: TimeInterval, at now: Date) {
        guard !isStopwatch else { return }
        if let left = pausedRemaining {
            pausedRemaining = left + seconds
        } else if isFinished(at: now) {
            endDate = now.addingTimeInterval(seconds)
            alerted = false
        } else {
            endDate = endDate.addingTimeInterval(seconds)
        }
    }

    public mutating func restart(at now: Date) {
        endDate = now.addingTimeInterval(originalDuration)
        pausedRemaining = nil
        alerted = false
    }
}
