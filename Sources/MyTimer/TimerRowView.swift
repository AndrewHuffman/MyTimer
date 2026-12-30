import MyTimerCore
import SwiftUI

/// One timer in the popover list: color, editable name, live time, and actions.
struct TimerRowView: View {
    let store: TimerStore
    let timer: TimerItem

    @State private var name: String
    @State private var showColors = false
    @FocusState private var nameFocused: Bool

    init(store: TimerStore, timer: TimerItem) {
        self.store = store
        self.timer = timer
        _name = State(initialValue: timer.name)
    }

    var body: some View {
        HStack(spacing: 8) {
            colorButton

            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                .focused($nameFocused)
                .onSubmit(commitName)
                .onChange(of: nameFocused) { _, focused in
                    if !focused { commitName() }
                }

            // Ticks on this timer's own second boundaries, and only while the popover is open.
            TimelineView(.periodic(from: timer.endDate, by: 1)) { context in
                let finished = timer.isFinished(at: context.date)
                Text(timer.displayText(at: context.date))
                    .monospacedDigit()
                    .foregroundStyle(finished ? Color.red : timer.isPaused ? Color.secondary : Color.primary)
            }

            HStack(spacing: 6) {
                iconButton(timer.isPaused ? "play.fill" : "pause.fill",
                           help: timer.isPaused ? "Resume" : "Pause") {
                    store.togglePause(timer.id)
                }
                // The store changes when a timer finishes, so this is re-evaluated then.
                .disabled(timer.isFinished(at: Date()))
                if !timer.isStopwatch {
                    textButton("+1", help: "Add 1 minute") { store.extend(timer.id, by: 60) }
                    textButton("+5", help: "Add 5 minutes") { store.extend(timer.id, by: 300) }
                }
                iconButton("arrow.counterclockwise", help: "Restart") { store.restart(timer.id) }
                iconButton("xmark", help: "Delete") { store.remove(timer.id) }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
    }

    private var colorButton: some View {
        Button {
            showColors.toggle()
        } label: {
            Circle()
                .fill(Palette.color(id: timer.colorID).color)
                .frame(width: 12, height: 12)
        }
        .buttonStyle(.plain)
        .help("Change color")
        .popover(isPresented: $showColors, arrowEdge: .leading) {
            HStack(spacing: 8) {
                ForEach(Palette.all) { option in
                    Button {
                        store.setColor(timer.id, colorID: option.id)
                        showColors = false
                    } label: {
                        Circle()
                            .fill(option.color)
                            .frame(width: 18, height: 18)
                            .overlay {
                                if option.id == timer.colorID {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .help(option.name)
                }
            }
            .padding(10)
        }
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 14)
        }
        .help(help)
    }

    private func textButton(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 11, weight: .medium))
            .help(help)
    }

    private func commitName() {
        store.rename(timer.id, to: name)
        // An empty name is rejected; show what is actually stored.
        name = store.timers.first { $0.id == timer.id }?.name ?? name
    }
}
