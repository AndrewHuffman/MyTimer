import MyTimerCore
import SwiftUI

/// The popover: a quick-add field on top, every timer below it.
struct PopoverView: View {
    let store: TimerStore
    let close: () -> Void

    @State private var input = ""
    @State private var showSettings = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    TextField("3h tea, 4:32pm standup, 16:32", text: $input)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 14))
                        .focused($inputFocused)
                        .onSubmit(add)
                    Button {
                        // Whatever is typed becomes the name.
                        addStopwatch(name: TimerInputParser.parseStopwatch(input) ?? input)
                    } label: {
                        Image(systemName: "stopwatch").font(.system(size: 15))
                    }
                    .buttonStyle(.borderless)
                    .help("Start a stopwatch")
                    .accessibilityLabel("Start a stopwatch")
                }
                hint
            }

            if !store.timers.isEmpty {
                Divider()
                VStack(spacing: 6) {
                    ForEach(store.timers) { timer in
                        TimerRowView(store: store, timer: timer)
                    }
                }
            }

            Divider()
            footer

            if showSettings {
                SettingsView(store: store)
            }
        }
        .padding(12)
        .frame(width: 340)
        .onAppear { inputFocused = true }
    }

    @ViewBuilder
    private var hint: some View {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Text("Type a length or a time, then an optional name. Return adds it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let name = TimerInputParser.parseStopwatch(trimmed) {
            Text(name.isEmpty ? "Stopwatch, starts now" : "\(name) · stopwatch, starts now")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let parsed = TimerInputParser.parse(trimmed) {
            Text(preview(parsed))
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("Can't read a time from that. Try 25m, 1h30m, 4:32pm or stopwatch.")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if store.timers.count > TimerSelection.menuBarLimit {
                Text("Menu bar shows \(TimerSelection.menuBarLimit) of \(store.timers.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
            }
            .help("Settings")
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
        .buttonStyle(.borderless)
    }

    private func preview(_ parsed: ParsedTimer) -> String {
        let sameDay = Calendar.current.isDate(parsed.endDate, inSameDayAs: Date())
        let ends = sameDay
            ? parsed.endDate.formatted(date: .omitted, time: .shortened)
            : parsed.endDate.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        let length = TimeDisplay.text(remaining: parsed.duration)
        let name = parsed.name.isEmpty ? "" : "\(parsed.name) · "
        return "\(name)ends \(ends) · in \(length)"
    }

    private func add() {
        if let name = TimerInputParser.parseStopwatch(input) {
            addStopwatch(name: name)
            return
        }
        guard let parsed = TimerInputParser.parse(input) else { return }
        store.add(parsed)
        input = ""
        close()
    }

    private func addStopwatch(name: String) {
        store.addStopwatch(name: name)
        input = ""
        close()
    }
}
