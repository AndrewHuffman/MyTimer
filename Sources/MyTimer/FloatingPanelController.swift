import AppKit
import MyTimerCore
import SwiftUI

/// Everything the floating window shows. Equatable so unchanged updates are skipped.
struct FloatingContent: Equatable {
    var timers: [TimerSnapshot]
    var layout: FloatingLayout
    /// The timer shown in single view.
    var selectedID: UUID?
    /// Size multiplier applied to every dimension.
    var scale: CGFloat
}

/// The always-on-top timer window. It shows up to four timers as a grid of
/// tiles, or one of them large in single view, and can be dragged anywhere.
/// It hides itself when there are no timers.
@MainActor
final class FloatingPanelController {
    private static let autosaveName = "FloatingTimerPanel"

    private let store: TimerStore
    private let coordinator: DisplayCoordinator
    private let newTimer: () -> Void
    private var panel: OverlayPanel<FloatingTimersView>?
    private var shown: FloatingContent?
    /// Which timer single view shows; falls back to the first when it is gone.
    private var selectedID: UUID?
    /// The scale while the corner is being dragged; saved to settings on release.
    private var liveScale: Double?
    private var dragStartScale: Double?
    /// The multi-timer layout to return to when leaving single view.
    private var lastMultiLayout: FloatingLayout = .grid
    /// The one-timer layout used when a timer is double-clicked.
    private var lastSingleLayout: FloatingLayout = .single

    init(coordinator: DisplayCoordinator, newTimer: @escaping () -> Void) {
        self.coordinator = coordinator
        self.newTimer = newTimer
        store = coordinator.store
    }

    func update() {
        let timers = store.settings.showFloatingPanel ? coordinator.visible : []
        guard !timers.isEmpty else {
            panel?.orderOut(nil)
            shown = nil
            return
        }

        if !timers.contains(where: { $0.id == selectedID }) {
            selectedID = timers[0].id
        }
        let layout = store.settings.floatingLayout
        if layout.showsOneTimer { lastSingleLayout = layout } else { lastMultiLayout = layout }
        let content = FloatingContent(
            timers: timers,
            layout: layout,
            selectedID: selectedID,
            scale: liveScale ?? store.settings.floatingScale
        )

        let panel = self.panel ?? makePanel(content)
        if content != shown {
            panel.setContent(view(for: content))
            shown = content
        }
        // On the window rather than the content, so tiles, text and shadow fade together.
        let opacity = store.settings.floatingOpacity
        if panel.alphaValue != opacity { panel.alphaValue = opacity }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func view(for content: FloatingContent) -> FloatingTimersView {
        FloatingTimersView(
            content: content,
            actions: FloatingActions(
                store: store,
                newTimer: newTimer,
                select: { [weak self] id in
                    self?.selectedID = id
                    self?.update()
                },
                show: { [weak self] layout, id in
                    if let id { self?.selectedID = id }
                    // Changing the setting triggers a refresh, which calls update().
                    self?.store.updateSettings { $0.floatingLayout = layout }
                    self?.update()
                },
                focus: { [weak self] id in
                    guard let self else { return }
                    self.selectedID = id
                    self.store.updateSettings { $0.floatingLayout = self.lastSingleLayout }
                    self.update()
                },
                showAll: { [weak self] in
                    guard let self else { return }
                    self.store.updateSettings { $0.floatingLayout = self.lastMultiLayout }
                }
            )
        )
    }

    /// Scales the window while its corner is dragged. The setting is only
    /// written when the drag ends, so dragging does not hit the disk.
    private func resize(by widthFactor: Double, ended: Bool) {
        let start = dragStartScale ?? store.settings.floatingScale
        dragStartScale = start
        let scale = (start * widthFactor).clamped(to: AppSettings.floatingScaleRange)
        liveScale = scale
        update()
        if ended {
            dragStartScale = nil
            liveScale = nil
            store.updateSettings { $0.floatingScale = scale }
        }
    }

    private func makePanel(_ content: FloatingContent) -> OverlayPanel<FloatingTimersView> {
        let panel = OverlayPanel(rootView: view(for: content))
        panel.setContent(view(for: content))
        // Restore where it was last dragged to; otherwise start at the top right.
        if !panel.setFrameUsingName(Self.autosaveName), let screen = NSScreen.main {
            let area = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x: area.maxX - panel.frame.width - 16, y: area.maxY - 12))
        }
        // The saved frame has the size of whatever was showing last time.
        panel.fitToContent()
        panel.setFrameAutosaveName(Self.autosaveName)
        panel.onCornerDrag = { [weak self] factor, ended in
            self?.resize(by: factor, ended: ended)
        }
        self.panel = panel
        return panel
    }
}

/// What the floating window's controls can do.
struct FloatingActions {
    let store: TimerStore
    let newTimer: () -> Void
    /// Picks the timer shown in single view.
    let select: (UUID) -> Void
    /// Switches layout, optionally focusing a timer.
    let show: (FloatingLayout, UUID?) -> Void
    /// Shows only this timer, in whichever one-timer layout was used last.
    let focus: (UUID) -> Void
    /// Leaves single view for whichever multi-timer layout was used last.
    let showAll: () -> Void
}

struct FloatingTimersView: View {
    let content: FloatingContent
    let actions: FloatingActions

    var body: some View {
        Group {
            switch content.layout {
            case .grid: grid
            case .rows: rows
            case .single: single
            case .singleRow: singleRow
            }
        }
        .padding(6 * content.scale)
        .modifier(OverlayBackground())
        .overlay(alignment: .bottomTrailing) { ResizeGrip() }
    }

    // MARK: Grid

    private var grid: some View {
        let columns = min(content.timers.count, 2)
        return VStack(alignment: .leading, spacing: 4 * content.scale) {
            ForEach(Array(stride(from: 0, to: content.timers.count, by: columns)), id: \.self) { start in
                HStack(spacing: 4 * content.scale) {
                    ForEach(content.timers[start..<min(start + columns, content.timers.count)]) { timer in
                        TimerTile(timer: timer, large: false, scale: content.scale, actions: actions)
                            .onTapGesture(count: 2) { actions.focus(timer.id) }
                            .help("Double-click to show only this timer")
                    }
                }
            }
        }
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 4 * content.scale) {
            ForEach(content.timers) { timer in
                TimerRow(timer: timer, scale: content.scale, actions: actions)
                    .onTapGesture(count: 2) { actions.focus(timer.id) }
                    .help("Double-click to show only this timer")
            }
        }
    }

    // MARK: Single

    private var selectedIndex: Int {
        content.timers.firstIndex { $0.id == content.selectedID } ?? 0
    }

    /// One timer as a single line. The buttons sit on the left because the
    /// bottom-right corner is the resize grip.
    private var singleRow: some View {
        let index = selectedIndex
        let count = content.timers.count
        let scale = content.scale
        return HStack(spacing: 5 * scale) {
            Button {
                actions.showAll()
            } label: {
                Image(systemName: "square.grid.2x2")
            }
            .help("Show all timers")
            if count > 1 {
                Button {
                    actions.select(content.timers[(index + 1) % count].id)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .help("Next timer (\(index + 1) of \(count))")
            }
            TimerRow(timer: content.timers[index], scale: scale, actions: actions)
                .onTapGesture(count: 2) { actions.showAll() }
                .help("Double-click to show all timers")
        }
        .buttonStyle(.plain)
        .font(.system(size: 11 * scale, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.leading, 3 * scale)
    }

    @ViewBuilder
    private var single: some View {
        let index = selectedIndex
        let count = content.timers.count
        let scale = content.scale
        VStack(spacing: 4 * scale) {
            TimerTile(timer: content.timers[index], large: true, scale: content.scale, actions: actions)
                .onTapGesture(count: 2) { actions.showAll() }
                .help("Double-click to show all timers")

            HStack(spacing: 8 * scale) {
                if count > 1 {
                    Button {
                        actions.select(content.timers[(index + count - 1) % count].id)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .help("Previous timer")
                    Text("\(index + 1) of \(count)")
                        .monospacedDigit()
                    Button {
                        actions.select(content.timers[(index + 1) % count].id)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .help("Next timer")
                }
                Button {
                    actions.showAll()
                } label: {
                    Image(systemName: "square.grid.2x2")
                }
                .help("Show all timers")
                // The bottom-right corner is the resize grip, so nothing sits there.
                Spacer()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11 * scale, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4 * scale)
            .frame(height: 16 * scale)
        }
        .frame(width: TimerTile.largeWidth * scale)
    }
}

/// One timer as a colored tile: name on top, time below. Right-click for
/// actions; dragging moves the window.
private struct TimerTile: View {
    static let largeWidth: CGFloat = 216
    static let smallWidth: CGFloat = 124

    let timer: TimerSnapshot
    let large: Bool
    let scale: CGFloat
    let actions: FloatingActions

    var body: some View {
        let store = actions.store
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4 * scale) {
                StateIcon(timer: timer, size: (large ? 10 : 8) * scale)
                Text(timer.name)
                    .font(.system(size: (large ? 13 : 11) * scale, weight: .medium))
                    .lineLimit(1)
                    .opacity(0.9)
                Spacer(minLength: 4 * scale)
                if timer.finished {
                    Button {
                        store.remove(timer.id)
                    } label: {
                        Image(systemName: "xmark").font(.system(size: (large ? 11 : 9) * scale, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .help("Dismiss")
                }
            }
            Text(timer.time)
                .font(.system(size: (large ? 38 : 20) * scale, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(timer.inverted ? timer.color.color : Color.white)
        .padding(.horizontal, (large ? 12 : 9) * scale)
        .padding(.vertical, (large ? 9 : 6) * scale)
        .frame(width: (large ? Self.largeWidth : Self.smallWidth) * scale, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8 * min(scale, 1.5), style: .continuous)
                .fill(timer.inverted ? Color.white : timer.color.color.opacity(timer.paused ? 0.5 : 1))
        )
        .contentShape(Rectangle())
        .contextMenu { TimerMenu(timer: timer, actions: actions) }
    }
}

/// One timer as a compact single line: name on the left, time on the right.
private struct TimerRow: View {
    let timer: TimerSnapshot
    let scale: CGFloat
    let actions: FloatingActions

    var body: some View {
        HStack(spacing: 6 * scale) {
            StateIcon(timer: timer, size: 9 * scale)
            Text(timer.name)
                .font(.system(size: 12 * scale, weight: .medium))
                .lineLimit(1)
                .opacity(0.9)
            Spacer(minLength: 8 * scale)
            Text(timer.time)
                .font(.system(size: 13 * scale, weight: .semibold))
                .monospacedDigit()
            if timer.finished {
                Button {
                    actions.store.remove(timer.id)
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9 * scale, weight: .bold))
                }
                .buttonStyle(.plain)
                .help("Dismiss")
            }
        }
        .foregroundStyle(timer.inverted ? timer.color.color : Color.white)
        .padding(.horizontal, 9 * scale)
        .frame(width: 210 * scale, height: 28 * scale)
        .background(
            RoundedRectangle(cornerRadius: 7 * min(scale, 1.5), style: .continuous)
                .fill(timer.inverted ? Color.white : timer.color.color.opacity(timer.paused ? 0.5 : 1))
        )
        .contentShape(Rectangle())
        .contextMenu { TimerMenu(timer: timer, actions: actions) }
    }
}

/// The mark before a timer's name: paused, or a running stopwatch. Nothing for a running countdown.
private struct StateIcon: View {
    let timer: TimerSnapshot
    let size: CGFloat

    var body: some View {
        if timer.paused {
            Image(systemName: "pause.fill").font(.system(size: size))
        } else if timer.isStopwatch {
            Image(systemName: "stopwatch").font(.system(size: size, weight: .semibold))
        }
    }
}

/// The right-click menu shared by every timer in the floating window.
private struct TimerMenu: View {
    let timer: TimerSnapshot
    let actions: FloatingActions

    var body: some View {
        let store = actions.store
        if timer.finished {
            Button("Dismiss") { store.remove(timer.id) }
        } else {
            Button(timer.paused ? "Resume" : "Pause") { store.togglePause(timer.id) }
        }
        if !timer.isStopwatch {
            Button("Add 1 Minute") { store.extend(timer.id, by: 60) }
            Button("Add 5 Minutes") { store.extend(timer.id, by: 300) }
        }
        Button("Restart") { store.restart(timer.id) }
        Button("Delete") { store.remove(timer.id) }
        Divider()
        Picker("View", selection: Binding(
            get: { store.settings.floatingLayout },
            set: { layout in actions.show(layout, timer.id) }
        )) {
            Text("Grid").tag(FloatingLayout.grid)
            Text("Rows").tag(FloatingLayout.rows)
            Text("Only This Timer (Large)").tag(FloatingLayout.single)
            Text("Only This Timer (Row)").tag(FloatingLayout.singleRow)
        }
        .pickerStyle(.inline)
        Divider()
        Button("New Timer…", action: actions.newTimer)
        Button("New Stopwatch") { store.addStopwatch() }
        if store.settings.floatingScale != 1 {
            Button("Reset Size") { store.updateSettings { $0.floatingScale = 1 } }
        }
        Button("Hide Floating Window") {
            store.updateSettings { $0.showFloatingPanel = false }
        }
    }
}

/// The mark in the bottom-right corner showing where to drag to resize.
/// The drag itself is handled by `OverlayPanel`.
private struct ResizeGrip: View {
    var body: some View {
        Path { path in
            for inset in [4.0, 8.0] {
                path.move(to: CGPoint(x: 12, y: inset))
                path.addLine(to: CGPoint(x: inset, y: 12))
            }
        }
        .stroke(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        .frame(width: 14, height: 14)
        .padding(2)
        .help("Drag to resize")
        .allowsHitTesting(false)
    }
}
