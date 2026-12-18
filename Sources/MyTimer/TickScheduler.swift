import Foundation

/// The app's only timer: a one-shot wake-up that is re-armed after each
/// refresh for the moment the display next needs to change. With nothing
/// running it is not armed at all, so the app makes no wake-ups.
@MainActor
final class TickScheduler: NSObject {
    var onFire: (() -> Void)?
    private var timer: Timer?

    /// Arms the wake-up `interval` seconds from now; nil cancels it.
    func schedule(after interval: TimeInterval?) {
        timer?.invalidate()
        timer = nil
        guard let interval else { return }

        // Land just past the boundary so the new text is already due.
        let delay = max(interval, 0) + 0.005
        let timer = Timer(timeInterval: delay, target: self, selector: #selector(fire),
                          userInfo: nil, repeats: false)
        // Tolerance lets the system batch this with other wake-ups.
        timer.tolerance = min(max(delay * 0.1, 0.02), 1)
        // .common keeps it ticking while a menu or popover is tracking.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func fire() {
        timer = nil
        onFire?()
    }
}
