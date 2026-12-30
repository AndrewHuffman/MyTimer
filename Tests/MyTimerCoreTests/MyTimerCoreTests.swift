import Foundation
import Testing
@testable import MyTimerCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return calendar
}()

/// Thursday 2026-12-17, 15:00:00 local.
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 15))!

private func parse(_ input: String) -> ParsedTimer? {
    TimerInputParser.parse(input, now: now, calendar: calendar)
}

@Suite struct ParserTests {
    @Test(arguments: [
        ("3h", 10_800.0),
        ("90m", 5_400),
        ("45s", 45),
        ("1h30m", 5_400),
        ("1.5h", 5_400),
        ("1h30", 5_400),
        ("2m30", 150),
        ("25", 1_500),
        ("1d", 86_400),
        ("3H", 10_800),
    ])
    func durations(input: String, seconds: Double) throws {
        let parsed = try #require(parse(input))
        #expect(parsed.duration == seconds)
        #expect(parsed.name.isEmpty)
        #expect(!parsed.isClockTime)
    }

    @Test(arguments: [
        ("4:32pm", 5_520.0),      // today 16:32
        ("4:32PM", 5_520),
        ("4pm", 3_600),
        ("4p", 3_600),
        ("4 pm", 3_600),
        ("4:32 PM", 5_520),
        ("16:32", 5_520),
        ("4:32", 5_520),          // 16:32 comes before 04:32
        ("3:00", 43_200),         // 15:00 is now, so 03:00 tomorrow is next
        ("14:00", 82_800),        // already past: tomorrow
        ("9am", 64_800),          // tomorrow morning
        ("12am", 32_400),         // midnight
        ("12pm", 75_600),         // noon tomorrow
        ("0:15", 33_300),
    ])
    func clockTimes(input: String, seconds: Double) throws {
        let parsed = try #require(parse(input))
        #expect(parsed.duration == seconds)
        #expect(parsed.isClockTime)
    }

    @Test(arguments: [
        ("3h tea", 10_800.0, "tea"),
        ("4:32pm standup", 5_520, "standup"),
        ("4:32 pm team standup", 5_520, "team standup"),
        ("16:32 Call Mom", 5_520, "Call Mom"),
        ("1h 30m deep work", 5_400, "deep work"),
        ("5 min tea", 300, "tea"),
        ("1 hour 30 min nap", 5_400, "nap"),
        ("25 pomodoro", 1_500, "pomodoro"),
        ("tea 3h", 10_800, "tea"),
        ("standup 4 pm", 3_600, "standup"),
        ("green tea 5", 300, "green tea"),
    ])
    func names(input: String, seconds: Double, name: String) throws {
        let parsed = try #require(parse(input))
        #expect(parsed.duration == seconds)
        #expect(parsed.name == name)
    }

    @Test(arguments: ["", "   ", "hello", "0m", "0", "25:00", "13pm", "4:75", "4:5", "3x", "h", "1.2.3", "9999d"])
    func rejects(input: String) {
        #expect(parse(input) == nil)
    }
}

@Suite struct StopwatchParserTests {
    @Test(arguments: [
        ("stopwatch", ""),
        (" SW ", ""),
        ("sw morning run", "morning run"),
        ("Stopwatch lap 5", "lap 5"),   // the keyword wins over a trailing time
    ])
    func names(input: String, name: String) {
        #expect(TimerInputParser.parseStopwatch(input) == name)
    }

    @Test(arguments: ["", "3h tea", "swim 30m", "my stopwatch"])
    func rejects(input: String) {
        #expect(TimerInputParser.parseStopwatch(input) == nil)
    }
}

@Suite struct TimeDisplayTests {
    @Test(arguments: [(0.0, "0:00"), (0.9, "0:00"), (135, "2:15"), (3_599.9, "59:59"), (3_600, "1h 00m"), (3_900, "1h 05m")])
    func elapsedText(elapsed: Double, expected: String) {
        #expect(TimeDisplay.text(elapsed: elapsed) == expected)
    }

    @Test(arguments: [
        (8_040.0, "2h 14m"),
        (8_010.5, "2h 14m"),
        (3_601, "1h 01m"),
        (3_600, "60:00"),
        (599.2, "10:00"),
        (59.2, "1:00"),
        (0.5, "0:01"),
        (0, "+0:00"),
        (-0.9, "+0:00"),
        (-135, "+2:15"),
        (-3_700, "+1h 01m"),
    ])
    func text(remaining: Double, expected: String) {
        #expect(TimeDisplay.text(remaining: remaining) == expected)
    }

    @Test(arguments: [
        (8_040.0, 60.0),
        (8_010.5, 30.5),
        (3_601, 1),
        (3_600, 1),
        (59.25, 0.25),
        (-0.25, 0.75),
        (-3_630, 30),
    ])
    func secondsUntilChange(remaining: Double, expected: Double) {
        #expect(abs(TimeDisplay.secondsUntilChange(remaining: remaining) - expected) < 0.0001)
    }

    /// The text really is stable until the reported moment, and different just after it.
    @Test(arguments: [8_040.0, 8_010.5, 3_600.4, 3_599.9, 61.3, 0.4, -10.2, -3_650])
    func changeIntervalMatchesText(remaining: Double) {
        let interval = TimeDisplay.secondsUntilChange(remaining: remaining)
        let current = TimeDisplay.text(remaining: remaining)
        #expect(TimeDisplay.text(remaining: remaining - interval + 0.01) == current)
        #expect(TimeDisplay.text(remaining: remaining - interval - 0.01) != current)
    }
}

@Suite struct TimerItemTests {
    private func item(_ seconds: TimeInterval) -> TimerItem {
        TimerItem(name: "t", colorID: "red", endDate: now.addingTimeInterval(seconds),
                  originalDuration: seconds, createdAt: now)
    }

    @Test func pauseAndResumeKeepRemaining() {
        var timer = item(600)
        timer.pause(at: now.addingTimeInterval(100))
        #expect(timer.isPaused)
        #expect(timer.remaining(at: now.addingTimeInterval(5_000)) == 500)
        timer.resume(at: now.addingTimeInterval(5_000))
        #expect(!timer.isPaused)
        #expect(timer.endDate == now.addingTimeInterval(5_500))
    }

    @Test func finishedTimerCannotPause() {
        var timer = item(10)
        timer.pause(at: now.addingTimeInterval(20))
        #expect(!timer.isPaused)
        #expect(timer.isFinished(at: now.addingTimeInterval(20)))
    }

    @Test func extendRunningPausedAndFinished() {
        var running = item(600)
        running.extend(by: 60, at: now)
        #expect(running.remaining(at: now) == 660)

        var paused = item(600)
        paused.pause(at: now)
        paused.extend(by: 60, at: now)
        #expect(paused.pausedRemaining == 660)

        var finished = item(10)
        finished.alerted = true
        let later = now.addingTimeInterval(100)
        finished.extend(by: 60, at: later)
        #expect(finished.remaining(at: later) == 60)
        #expect(!finished.alerted)
    }

    @Test func restartUsesOriginalDuration() {
        var timer = item(600)
        timer.alerted = true
        timer.restart(at: now.addingTimeInterval(900))
        #expect(timer.remaining(at: now.addingTimeInterval(900)) == 600)
        #expect(!timer.alerted)
    }
}

@Suite struct StopwatchTests {
    private let stopwatch = TimerItem(
        kind: .stopwatch, name: "s", colorID: "red", endDate: now, originalDuration: 0, createdAt: now)

    @Test func countsUpAndNeverFinishes() {
        let later = now.addingTimeInterval(135.25)
        #expect(stopwatch.displayText(at: later) == "2:15")
        #expect(stopwatch.secondsUntilDisplayChange(at: later) == 0.75)
        #expect(!stopwatch.isFinished(at: now))
        #expect(!stopwatch.isFinished(at: later))
        // The clock was set back.
        #expect(stopwatch.displayText(at: now.addingTimeInterval(-60)) == "0:00")
    }

    @Test func pauseResumeAndRestart() {
        var timer = stopwatch
        timer.pause(at: now.addingTimeInterval(100))
        #expect(timer.isPaused)
        #expect(timer.elapsed(at: now.addingTimeInterval(500)) == 100)
        timer.resume(at: now.addingTimeInterval(500))
        #expect(timer.elapsed(at: now.addingTimeInterval(520)) == 120)
        timer.pause(at: now.addingTimeInterval(520))
        timer.restart(at: now.addingTimeInterval(600))
        #expect(!timer.isPaused)
        #expect(timer.elapsed(at: now.addingTimeInterval(605)) == 5)
    }

    @Test func cannotBeExtended() {
        var timer = stopwatch
        timer.extend(by: 60, at: now)
        #expect(timer == stopwatch)
    }

    @Test func timersFromOlderFilesAreCountdowns() throws {
        let old = Data(#"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"tea","colorID":"red","endDate":0,"originalDuration":60,"createdAt":0,"alerted":false}"#.utf8)
        let timer = try JSONDecoder().decode(TimerItem.self, from: old)
        #expect(timer.kind == .countdown)
        #expect(timer.name == "tea")
    }
}

@Suite struct SelectionTests {
    private func item(_ name: String, endsIn seconds: TimeInterval, created offset: TimeInterval) -> TimerItem {
        TimerItem(name: name, colorID: "red", endDate: now.addingTimeInterval(seconds),
                  originalDuration: 60, createdAt: now.addingTimeInterval(offset))
    }

    @Test func fewTimersAreAllVisibleInCreationOrder() {
        let timers = [item("b", endsIn: 10, created: 2), item("a", endsIn: 500, created: 1)]
        #expect(TimerSelection.visible(timers, at: now).map(\.name) == ["a", "b"])
    }

    @Test func capsAtFourPreferringFinishedThenSoonest() {
        var paused = item("paused", endsIn: 5, created: 6)
        paused.pause(at: now)
        let timers = [
            item("far", endsIn: 9_000, created: 1),
            item("soon", endsIn: 60, created: 2),
            item("done", endsIn: -30, created: 3),
            item("mid", endsIn: 600, created: 4),
            item("later", endsIn: 3_000, created: 5),
            paused,
        ]
        #expect(TimerSelection.visible(timers, at: now).map(\.name) == ["soon", "done", "mid", "later"])

        // A running stopwatch comes after finished timers but before countdowns.
        let stopwatch = TimerItem(kind: .stopwatch, name: "stopwatch", colorID: "red",
                                  endDate: now.addingTimeInterval(-90), originalDuration: 0,
                                  createdAt: now.addingTimeInterval(7))
        #expect(TimerSelection.visible(timers + [stopwatch], at: now).map(\.name)
            == ["soon", "done", "mid", "stopwatch"])
    }
}

@MainActor
@Suite struct StoreTests {
    private func parsed(_ input: String) -> ParsedTimer {
        TimerInputParser.parse(input, now: now, calendar: calendar)!
    }

    @Test func assignsDefaultNamesAndDistinctColors() {
        let store = TimerStore()
        let first = store.add(parsed("3h"), now: now)
        let second = store.add(parsed("5m tea"), now: now)
        let third = store.add(parsed("10m"), now: now)
        #expect(first.name == "Timer 1")
        #expect(second.name == "tea")
        #expect(third.name == "Timer 2")
        #expect(Set(store.timers.map(\.colorID)).count == 3)

        store.remove(first.id)
        #expect(store.add(parsed("1m"), now: now).name == "Timer 1")
    }

    @Test func mutationsNotifyOnlyOnRealChanges() {
        let store = TimerStore()
        let timer = store.add(parsed("3h"), now: now)
        var changes = 0
        store.onChange = { changes += 1 }

        store.rename(timer.id, to: "  Tea  ")
        #expect(store.timers[0].name == "Tea")
        store.rename(timer.id, to: "Tea")
        store.rename(timer.id, to: "   ")
        store.setColor(timer.id, colorID: store.timers[0].colorID)
        #expect(changes == 1)

        store.updateSettings { $0.showFinishAlert = false }
        store.updateSettings { $0.showFinishAlert = false }
        #expect(changes == 2)
    }

    @Test func persistsAcrossInstances() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MyTimerTests-\(UUID().uuidString)")
            .appendingPathComponent("state.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = TimerStore(fileURL: url)
        let timer = store.add(parsed("3h tea"), now: now)
        store.togglePause(timer.id, now: now.addingTimeInterval(60))
        let stopwatch = store.addStopwatch(now: now)
        #expect(stopwatch.name == "Stopwatch 1")
        store.updateSettings { $0.soundName = "" }

        let reloaded = TimerStore(fileURL: url)
        #expect(reloaded.timers == store.timers)
        #expect(reloaded.timers[0].pausedRemaining == 10_740)
        #expect(reloaded.settings.soundName == "")
    }

    @Test func settingsFromOlderFilesGetDefaults() throws {
        // showNames was removed; files that still have it must load.
        let old = Data(#"{"soundName":"","showNames":false}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: old)
        #expect(settings.soundName == "")
        #expect(settings.showInMenuBar && settings.showFloatingPanel && settings.showFinishAlert)
        #expect(settings.floatingLayout == .grid)
        #expect(settings.floatingScale == 1)
        #expect(settings.floatingOpacity == 1)
    }

    @Test func floatingOpacityIsSavedAndKeptVisible() throws {
        let saved = try JSONEncoder().encode(AppSettings(floatingOpacity: 0.5))
        #expect(try JSONDecoder().decode(AppSettings.self, from: saved).floatingOpacity == 0.5)
        let invisible = Data(#"{"floatingOpacity":0}"#.utf8)
        #expect(try JSONDecoder().decode(AppSettings.self, from: invisible).floatingOpacity == 0.2)
    }
}
