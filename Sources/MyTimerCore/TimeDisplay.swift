import Foundation

/// Turns seconds remaining or elapsed into the text shown in the menu bar, and reports
/// how long that text stays valid so the app can sleep until it changes.
public enum TimeDisplay {
    /// - Above one hour: `2h 14m` (changes once a minute).
    /// - One hour or less: `14:05`.
    /// - Finished: `+2:15`, then `+1h 05m`, counting up.
    public static func text(remaining: TimeInterval) -> String {
        if remaining > 0 {
            let seconds = Int(remaining.rounded(.up))
            if seconds > 3600 {
                let minutes = (seconds + 59) / 60
                return "\(minutes / 60)h \(pad(minutes % 60))m"
            }
            return "\(seconds / 60):\(pad(seconds % 60))"
        }
        return "+" + text(elapsed: -remaining)
    }

    /// Counting up: `2:15`, then `1h 05m` from one hour (changes once a minute).
    public static func text(elapsed: TimeInterval) -> String {
        let seconds = Int(elapsed.rounded(.down))
        if seconds >= 3600 {
            let minutes = seconds / 60
            return "\(minutes / 60)h \(pad(minutes % 60))m"
        }
        return "\(seconds / 60):\(pad(seconds % 60))"
    }

    /// Seconds until `text(remaining:)` next returns something different.
    public static func secondsUntilChange(remaining: TimeInterval) -> TimeInterval {
        if remaining > 0 {
            let seconds = remaining.rounded(.up)
            if seconds > 3600 {
                let minutes = ((seconds + 59) / 60).rounded(.down)
                return remaining - (minutes - 1) * 60
            }
            return remaining - (seconds - 1)
        }
        return secondsUntilChange(elapsed: -remaining)
    }

    /// Seconds until `text(elapsed:)` next returns something different.
    public static func secondsUntilChange(elapsed: TimeInterval) -> TimeInterval {
        if elapsed >= 3600 {
            return ((elapsed / 60).rounded(.down) + 1) * 60 - elapsed
        }
        return elapsed.rounded(.down) + 1 - elapsed
    }

    private static func pad(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}
