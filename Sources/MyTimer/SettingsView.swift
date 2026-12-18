import MyTimerCore
import ServiceManagement
import SwiftUI

/// Settings, shown inline at the bottom of the popover.
struct SettingsView: View {
    let store: TimerStore

    @ViewState private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ViewState private var loginError: String?
    private let preview = AlertPlayer()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Finish sound", selection: sound) {
                Text("None").tag("")
                ForEach(AlertPlayer.availableSounds, id: \.self) { name in
                    Text(name).tag(name)
                }
            }

            Toggle("Floating window (always on top)", isOn: setting(\.showFloatingPanel))
            Picker("Floating window shows", selection: Binding(
                get: { store.settings.floatingLayout },
                set: { layout in store.updateSettings { $0.floatingLayout = layout } }
            )) {
                Text("All timers (grid)").tag(FloatingLayout.grid)
                Text("All timers (rows)").tag(FloatingLayout.rows)
                Text("One timer (large)").tag(FloatingLayout.single)
                Text("One timer (row)").tag(FloatingLayout.singleRow)
            }
            .disabled(!store.settings.showFloatingPanel)
            Toggle("Alert window when a timer finishes", isOn: setting(\.showFinishAlert))
            Toggle("Timers in the menu bar", isOn: setting(\.showInMenuBar))
            Toggle("Names in the menu bar", isOn: setting(\.showNames))
                .disabled(!store.settings.showInMenuBar)

            Toggle("Open at login", isOn: Binding(
                get: { launchAtLogin },
                // A closure, not a method reference: the latter crashes Swift 6.3's IRGen.
                set: { enabled in setLaunchAtLogin(enabled) }
            ))

            if let loginError {
                Text(loginError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
    }

    private var sound: Binding<String> {
        Binding(
            get: { store.settings.soundName },
            set: { name in
                store.updateSettings { $0.soundName = name }
                preview.play(name)
            }
        )
    }

    private func setting(_ keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { value in store.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Couldn't change the login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
