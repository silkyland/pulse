import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
    // Pulse keeps living in the menu bar after the window closes.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct PulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var monitor: Monitor
    @State private var state: AppState

    init() {
        let m = Monitor()
        _monitor = State(initialValue: m)
        _state = State(initialValue: AppState(monitor: m))
        m.start()
    }

    var body: some Scene {
        Window("Pulse", id: "main") {
            RootView()
                .environment(monitor)
                .environment(state)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1360, height: 880)
        .commands { PulseCommands(state: state, monitor: monitor) }

        MenuBarExtra {
            MenuBarPanel()
                .environment(monitor)
                .environment(state)
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

struct PulseCommands: Commands {
    let state: AppState
    let monitor: Monitor

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            ForEach(Array(Module.allCases.enumerated()), id: \.element) { i, m in
                Button(m.title) { state.go(m) }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
            }
            Divider()
            Picker(tr("Language"), selection: Binding(get: { Localizer.shared.lang },
                                                       set: { Localizer.shared.lang = $0 })) {
                Text("English").tag(AppLanguage.english)
                Text("ไทย").tag(AppLanguage.thai)
            }
            Divider()
        }
        CommandMenu(tr("Process")) {
            Button(tr("Find Process")) { state.requestSearch() }
                .keyboardShortcut("f", modifiers: .command)
            Divider()
            Button(tr("Quit Process")) { state.quitSelected(force: false) }
                .keyboardShortcut(.delete, modifiers: .command)
            Button(tr("Force Quit Process…")) { state.quitSelected(force: true) }
                .keyboardShortcut(.delete, modifiers: [.command, .option])
            Divider()
            Button(monitor.isPaused ? tr("Resume Live Updates") : tr("Pause Live Updates")) { monitor.isPaused.toggle() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }
    }
}
