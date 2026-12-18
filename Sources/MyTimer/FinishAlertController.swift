import AppKit
import MyTimerCore
import SwiftUI

/// The window that appears over everything when a timer finishes. It lists
/// every finished timer and stays up until each has been dismissed,
/// extended or restarted. It never takes keyboard focus, so a stray Return
/// or Space while you are typing cannot dismiss it.
@MainActor
final class FinishAlertController {
    private let store: TimerStore
    private let coordinator: DisplayCoordinator
    private var panel: OverlayPanel<FinishAlertView>?
    private var shown: [FinishedTimer] = []

    init(coordinator: DisplayCoordinator) {
        self.coordinator = coordinator
        store = coordinator.store
    }

    func update() {
        let timers = store.settings.showFinishAlert ? coordinator.finished : []
        guard !timers.isEmpty else {
            panel?.orderOut(nil)
            shown = []
            return
        }

        let panel = self.panel ?? OverlayPanel(rootView: FinishAlertView(timers: timers, store: store))
        self.panel = panel
        if timers != shown {
            panel.setContent(FinishAlertView(timers: timers, store: store))
            shown = timers
        }
        if !panel.isVisible {
            // Each time it appears: top center of the screen you are working on.
            if let screen = NSScreen.main {
                let area = screen.visibleFrame
                panel.setFrameTopLeftPoint(NSPoint(x: area.midX - panel.frame.width / 2, y: area.maxY - 24))
            }
            panel.orderFrontRegardless()
        }
    }
}

struct FinishAlertView: View {
    let timers: [FinishedTimer]
    let store: TimerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(timers) { timer in
                if timer.id != timers.first?.id { Divider() }
                row(timer)
            }
        }
        .padding(14)
        .frame(width: 340, alignment: .leading)
        .modifier(OverlayBackground())
    }

    private func row(_ timer: FinishedTimer) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(timer.color.color)
                    .frame(width: 5, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(timer.name)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(2)
                    Text("Finished at \(timer.endDate.formatted(date: .omitted, time: .shortened))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Button("Dismiss") { store.remove(timer.id) }
                    .buttonStyle(.borderedProminent)
                    .tint(timer.color.color)
                Button("+5 min") { store.extend(timer.id, by: 300) }
                Button("Restart") { store.restart(timer.id) }
            }
        }
    }
}
