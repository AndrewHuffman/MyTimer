import Foundation

public struct ParsedTimer: Equatable, Sendable {
    public let endDate: Date
    public let duration: TimeInterval
    /// Empty when the input had no name.
    public let name: String
    /// True for `4:32pm` style input, false for `3h` style.
    public let isClockTime: Bool
}

/// Parses quick-add shorthand such as `3h tea`, `4:32pm standup` or `16:32`.
///
/// The time normally comes first and the rest is the name. If the first word
/// is not a time, the end of the input is tried instead (`tea 3h`).
public enum TimerInputParser {
    static let maxDuration: TimeInterval = 366 * 86_400

    public static func parse(
        _ input: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ParsedTimer? {
        let tokens = input.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return nil }

        let spec: TimeSpec
        let nameTokens: ArraySlice<String>
        if let (found, used) = leadingTime(tokens) {
            spec = found
            nameTokens = tokens.dropFirst(used)
        } else if let (found, used) = trailingTime(tokens) {
            spec = found
            nameTokens = tokens.dropLast(used)
        } else {
            return nil
        }

        guard let endDate = resolve(spec, now: now, calendar: calendar) else { return nil }
        let duration = endDate.timeIntervalSince(now)
        guard duration >= 1, duration <= maxDuration else { return nil }

        var isClock = false
        if case .clock = spec { isClock = true }
        return ParsedTimer(
            endDate: endDate,
            duration: duration,
            name: nameTokens.joined(separator: " "),
            isClockTime: isClock
        )
    }

    /// Reads `stopwatch` or `sw` plus an optional name (`sw run`). Returns the
    /// name, empty when there is none, or nil when the input is not a stopwatch.
    public static func parseStopwatch(_ input: String) -> String? {
        let tokens = input.split(whereSeparator: \.isWhitespace)
        guard let first = tokens.first, ["stopwatch", "sw"].contains(first.lowercased()) else { return nil }
        return tokens.dropFirst().joined(separator: " ")
    }

    // MARK: - Grammar

    enum Meridiem { case am, pm }

    enum TimeSpec: Equatable {
        case duration(TimeInterval)
        case clock(hour: Int, minute: Int, meridiem: Meridiem?)
    }

    /// Reads a time from the front of `tokens`; returns it with the number of tokens consumed.
    static func leadingTime(_ tokens: [String]) -> (TimeSpec, Int)? {
        let first = tokens[0].lowercased()
        let second = tokens.count > 1 ? tokens[1].lowercased() : nil

        if let number = bareNumber(first) {
            // "4 pm"
            if let second, let meridiem = meridiem(second),
               let hour = Int(exactly: number), (1...12).contains(hour) {
                return (.clock(hour: hour, minute: 0, meridiem: meridiem), 2)
            }
            // "5 min", "1 hour 30 min"
            if let second, let unit = unitSeconds(second) {
                let (extra, used) = moreDuration(tokens, from: 2)
                return (.duration(number * unit + extra), 2 + used)
            }
            // "25" means minutes
            return (.duration(number * 60), 1)
        }

        if let clock = clockToken(first) {
            // "4:32 pm"
            if case .clock(let hour, let minute, nil) = clock,
               let second, let meridiem = meridiem(second), (1...12).contains(hour) {
                return (.clock(hour: hour, minute: minute, meridiem: meridiem), 2)
            }
            return (clock, 1)
        }

        if let seconds = durationToken(first) {
            // "1h 30m"
            let (extra, used) = moreDuration(tokens, from: 1)
            return (.duration(seconds + extra), 1 + used)
        }
        return nil
    }

    /// Reads a time from the last one or two tokens, leaving at least one for the name.
    static func trailingTime(_ tokens: [String]) -> (TimeSpec, Int)? {
        if tokens.count >= 3, let (spec, used) = leadingTime(Array(tokens.suffix(2))), used == 2 {
            return (spec, 2)
        }
        if tokens.count >= 2, let (spec, used) = leadingTime([tokens[tokens.count - 1]]), used == 1 {
            return (spec, 1)
        }
        return nil
    }

    /// Greedily consumes further duration parts ("30m", or "30" "min") starting at `index`.
    private static func moreDuration(_ tokens: [String], from index: Int) -> (TimeInterval, Int) {
        var total: TimeInterval = 0
        var i = index
        while i < tokens.count {
            let token = tokens[i].lowercased()
            if let seconds = durationToken(token) {
                total += seconds
                i += 1
            } else if let number = bareNumber(token), i + 1 < tokens.count,
                      let unit = unitSeconds(tokens[i + 1].lowercased()) {
                total += number * unit
                i += 2
            } else {
                break
            }
        }
        return (total, i - index)
    }

    private static func bareNumber(_ token: String) -> Double? {
        guard !token.isEmpty,
              token.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              token.first != ".", token.last != "." else { return nil }
        return Double(token)
    }

    private static func meridiem(_ token: String) -> Meridiem? {
        switch token {
        case "am", "a", "a.m.": return .am
        case "pm", "p", "p.m.": return .pm
        default: return nil
        }
    }

    private static func unitSeconds(_ token: String) -> TimeInterval? {
        switch token {
        case "d", "day", "days": return 86_400
        case "h", "hr", "hrs", "hour", "hours": return 3600
        case "m", "min", "mins", "minute", "minutes": return 60
        case "s", "sec", "secs", "second", "seconds": return 1
        default: return nil
        }
    }

    /// `3h`, `90m`, `1h30m`, `1.5h`, and `1h30` (a trailing number takes the next smaller unit).
    static func durationToken(_ token: String) -> TimeInterval? {
        let chars = Array(token)
        var i = 0
        var total: TimeInterval = 0
        var lastUnit: TimeInterval?

        while i < chars.count {
            let numberStart = i
            while i < chars.count, chars[i].isASCII, chars[i].isNumber || chars[i] == "." { i += 1 }
            guard let number = bareNumber(String(chars[numberStart..<i])) else { return nil }

            let unitStart = i
            while i < chars.count, chars[i].isLetter { i += 1 }
            let unitText = String(chars[unitStart..<i])

            if unitText.isEmpty {
                // Only valid as the final part, after hours or minutes.
                guard i == chars.count, let previous = lastUnit,
                      previous == 3600 || previous == 60 else { return nil }
                total += number * (previous / 60)
            } else {
                guard let unit = unitSeconds(unitText) else { return nil }
                total += number * unit
                lastUnit = unit
            }
        }
        return lastUnit == nil ? nil : total
    }

    /// `4:32pm`, `4pm`, `16:32`, `4:32`. Needs a colon or am/pm so a bare `25` stays a duration.
    static func clockToken(_ token: String) -> TimeSpec? {
        var body = Substring(token)
        var parsedMeridiem: Meridiem?
        for suffix in ["am", "pm", "a", "p"] where body.hasSuffix(suffix) {
            parsedMeridiem = suffix.hasPrefix("a") ? .am : .pm
            body = body.dropLast(suffix.count)
            break
        }

        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2,
              parts.count == 2 || parsedMeridiem != nil,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              (1...2).contains(parts[0].count),
              let hour = Int(parts[0]) else { return nil }

        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, let value = Int(parts[1]), value < 60 else { return nil }
            minute = value
        }

        let validHours = parsedMeridiem == nil ? 0...23 : 1...12
        guard validHours.contains(hour) else { return nil }
        return .clock(hour: hour, minute: minute, meridiem: parsedMeridiem)
    }

    // MARK: - Resolution

    private static func resolve(_ spec: TimeSpec, now: Date, calendar: Calendar) -> Date? {
        switch spec {
        case .duration(let seconds):
            guard seconds.isFinite else { return nil }
            return now.addingTimeInterval(seconds)

        case .clock(let hour, let minute, let meridiem):
            let hours: [Int]
            switch meridiem {
            case .am: hours = [hour % 12]
            case .pm: hours = [hour % 12 + 12]
            case nil:
                // "4:32" could be morning or afternoon: take whichever comes next.
                hours = (1...12).contains(hour) ? [hour % 12, hour % 12 + 12] : [hour]
            }
            return hours.compactMap { candidate in
                calendar.nextDate(
                    after: now,
                    matching: DateComponents(hour: candidate, minute: minute, second: 0),
                    matchingPolicy: .nextTime
                )
            }.min()
        }
    }
}
