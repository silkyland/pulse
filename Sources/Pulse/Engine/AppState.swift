import SwiftUI
import AppKit

enum ProcFilter: String, CaseIterable, Identifiable {
    case all = "All", mine = "Mine", apps = "In Apps", system = "System"
    var id: Self { self }
}
enum SortKey { case name, pid, user, cpu, memory, threads }
enum AppFilter: String, CaseIterable, Identifiable {
    case open = "Open Apps", background = "Background", all = "All"
    var id: Self { self }
}
enum AppSort: String, CaseIterable, Identifiable {
    case memory = "Memory", cpu = "CPU", name = "Name"
    var id: Self { self }
}
enum TopMetric: String, CaseIterable, Identifiable {
    case cpu = "CPU", memory = "Memory"
    var id: Self { self }
}
enum InspectorTarget: Equatable {
    case process(Int32)
    case group(String)
}

struct Toast: Identifiable, Equatable {
    enum Tone { case success, error, info }
    let id = UUID()
    let symbol: String
    let text: String
    let tone: Tone
}

struct ConfirmRequest: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let message: String
    let confirmTitle: String
    let destructive: Bool
    let action: () -> Void
}

/// What the user sees and does. All process-stopping decisions are made here, in plain words.
@MainActor @Observable
final class AppState {
    let monitor: Monitor
    var module: Module = .overview
    var inspector: InspectorTarget?
    var search = ""
    var filter: ProcFilter = .all
    var sortKey: SortKey = .cpu
    var ascending = false
    var appFilter: AppFilter = .open
    var appSort: AppSort = .memory
    var topMetric: TopMetric = .cpu
    var toast: Toast?
    var confirm: ConfirmRequest?
    var searchFocusRequest = 0
    var pendingSearchFocus = false

    init(monitor: Monitor) { self.monitor = monitor }

    // MARK: Navigation

    func go(_ m: Module) {
        withAnimation(.easeInOut(duration: 0.28)) {
            module = m
            inspector = nil
        }
    }

    func select(_ pid: Int32) {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) { inspector = .process(pid) }
    }

    func selectGroup(_ id: String) {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) { inspector = .group(id) }
    }

    func reveal(pid: Int32) {
        withAnimation(.easeInOut(duration: 0.28)) {
            module = .processes
            inspector = .process(pid)
        }
    }

    func closeInspector() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) { inspector = nil }
    }

    func requestSearch() {
        if module != .processes { go(.processes) }
        pendingSearchFocus = true
        searchFocusRequest += 1
    }

    func show(_ text: String, symbol: String, tone: Toast.Tone = .success) {
        let t = Toast(symbol: symbol, text: text, tone: tone)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { toast = t }
        Task {
            try? await Task.sleep(for: .seconds(2.8))
            if toast?.id == t.id {
                withAnimation(.easeOut(duration: 0.25)) { toast = nil }
            }
        }
    }

    func ask(_ request: ConfirmRequest) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { confirm = request }
    }

    // MARK: Quitting single processes

    func quitSelected(force: Bool) {
        switch inspector {
        case .process(let pid): if let p = monitor.byPID[pid] { quit(p, force: force) }
        case .group(let id): if let g = monitor.group(id) { quitGroup(g, force: force) }
        case nil: break
        }
    }

    func quit(_ p: ProcInfo, force: Bool) {
        if p.pid == 0 {
            show(tr("kernel_task is macOS itself — it can't be stopped."), symbol: "lock.fill", tone: .info)
            return
        }
        if p.pid == getpid() {
            NSApp.terminate(nil)
            return
        }
        if let warning = Critical.warning(for: p) {
            ask(ConfirmRequest(symbol: "exclamationmark.triangle.fill", title: tr("Quit {1}?", p.name), message: tr(warning),
                               confirmTitle: force ? tr("Force Quit Anyway") : tr("Quit Anyway"), destructive: true) { [weak self] in
                self?.perform(p, force: force)
            })
            return
        }
        if force {
            ask(ConfirmRequest(symbol: "bolt.fill", title: tr("Force quit {1}?", p.name),
                               message: tr("It closes instantly, with no chance to save. Anything unsaved in {1} will be lost.", p.name),
                               confirmTitle: tr("Force Quit"), destructive: true) { [weak self] in
                self?.perform(p, force: true)
            })
            return
        }
        perform(p, force: false)
    }

    private func perform(_ p: ProcInfo, force: Bool) {
        switch ProcessControl.terminate(pid: p.pid, force: force) {
        case .success:
            show(force ? tr("{1} was force quit", p.name) : tr("Asked {1} to quit", p.name), symbol: "checkmark.circle.fill")
            monitor.refreshSoon()
        case .needsAdmin:
            askAdmin(name: p.name, owner: p.user, pids: [p.pid], signal: force ? SIGKILL : SIGTERM)
        case .failed(let msg):
            show(msg, symbol: "exclamationmark.circle.fill", tone: .error)
        }
    }

    func toggleSuspend(_ p: ProcInfo) {
        if p.isSuspended {
            signal(p, SIGCONT, done: tr("{1} is running again", p.name), symbol: "play.circle.fill")
            return
        }
        ask(ConfirmRequest(symbol: "pause.circle.fill", title: tr("Pause {1}?", p.name),
                           message: tr("{1} freezes until you resume it — its windows stop responding and network connections may drop. Nothing is lost.", p.name),
                           confirmTitle: tr("Pause"), destructive: false) { [weak self] in
            self?.signal(p, SIGSTOP, done: tr("{1} is paused", p.name), symbol: "pause.circle.fill")
        })
    }

    private func signal(_ p: ProcInfo, _ sig: Int32, done: String, symbol: String) {
        switch ProcessControl.send(sig, to: p.pid) {
        case .success:
            show(done, symbol: symbol)
            monitor.refreshSoon()
        case .needsAdmin:
            askAdmin(name: p.name, owner: p.user, pids: [p.pid], signal: sig)
        case .failed(let msg):
            show(msg, symbol: "exclamationmark.circle.fill", tone: .error)
        }
    }

    private func askAdmin(name: String, owner: String, pids: [Int32], signal sig: Int32) {
        ask(ConfirmRequest(symbol: "lock.shield.fill", title: tr("{1} belongs to {2}", name, owner),
                           message: tr("macOS only lets an administrator stop processes owned by {1}. You'll be asked for your Mac password next.", owner),
                           confirmTitle: tr("Continue"), destructive: false) { [weak self] in
            guard let self else { return }
            switch ProcessControl.adminSend(sig, to: pids) {
            case .success:
                self.show(tr("Done — {1} was signalled", name), symbol: "checkmark.circle.fill")
                self.monitor.refreshSoon()
            case .failed(let msg):
                self.show(msg, symbol: "exclamationmark.circle.fill", tone: .error)
            case .needsAdmin:
                break
            }
        })
    }

    // MARK: Quitting whole apps

    func quitGroup(_ g: AppGroup, force: Bool) {
        if force {
            ask(ConfirmRequest(symbol: "bolt.fill", title: tr("Force quit {1}?", g.name),
                               message: tr("All {1} of its processes close instantly, with no chance to save.", g.count),
                               confirmTitle: tr("Force Quit"), destructive: true) { [weak self] in
                self?.performGroup(g, force: true)
            })
            return
        }
        performGroup(g, force: false)
    }

    private func performGroup(_ g: AppGroup, force: Bool) {
        if !force, let app = NSRunningApplication(processIdentifier: g.mainPID), app.activationPolicy == .regular {
            // Helpers exit on their own once the app quits.
            if app.terminate() {
                show(tr("Asked {1} to quit", g.name), symbol: "checkmark.circle.fill")
                monitor.refreshSoon()
            } else {
                show(tr("{1} didn't accept the request to quit", g.name), symbol: "exclamationmark.circle.fill", tone: .error)
            }
            return
        }
        let sig = force ? SIGKILL : SIGTERM
        var blocked: [Int32] = []
        for pid in g.pids {
            if case .needsAdmin = ProcessControl.send(sig, to: pid) { blocked.append(pid) }
        }
        if blocked.isEmpty {
            show(force ? tr("{1} was force quit", g.name) : tr("{1} was stopped", g.name), symbol: "checkmark.circle.fill")
            monitor.refreshSoon()
        } else {
            let owner = monitor.byPID[blocked[0]]?.user ?? tr("the system")
            askAdmin(name: g.name, owner: owner, pids: blocked, signal: sig)
        }
    }
}

/// Processes whose loss the user would feel immediately.
enum Critical {
    static func warning(for p: ProcInfo) -> String? {
        switch p.name {
        case "launchd" where p.pid == 1:
            "launchd starts everything on your Mac. Stopping it restarts the Mac at once — unsaved work in every app is lost."
        case "WindowServer":
            "WindowServer draws everything on screen. Quitting it logs you out immediately and closes every app without saving."
        case "loginwindow":
            "loginwindow holds your login session. Quitting it logs you out immediately, without saving."
        case "kernel_task":
            "This is macOS itself."
        default:
            nil
        }
    }
}
