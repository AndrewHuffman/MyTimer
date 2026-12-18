import Foundation

/// One countdown. Time is stored as an absolute end date, so nothing has to
/// be decremented while it runs and sleep or a relaunch cannot make it drift.
public struct TimerItem: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var colorID: String
    /// When the timer reaches zero. Ignored while paused.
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
        name: String,
        colorID: String,
        endDate: Date,
        originalDuration: TimeInterval,
        createdAt: Date = Date(),
        pausedRemaining: TimeInterval? = nil,
        alerted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.colorID = colorID
        self.endDate = endDate
        self.originalDuration = originalDuration
        self.createdAt = createdAt
        self.pausedRemaining = pausedRemaining
        self.alerted = alerted
    }

    public var isPaused: Bool { pausedRemaining != nil }

    /// Seconds left; zero or negative once finished (negative = overdue by that much).
    public func remaining(at now: Date) -> TimeInterval {
        pausedRemaining ?? endDate.timeIntervalSince(now)
    }

    public func isFinished(at now: Date) -> Bool {
        !isPaused && remaining(at: now) <= 0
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
    public mutating func extend(by seconds: TimeInterval, at now: Date) {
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
