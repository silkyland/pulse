import SwiftUI
import AppKit

struct ProcessesView: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state
    @FocusState private var searchFocused: Bool

    var body: some View {
        @Bindable var state = state
        let rows = visibleRows()
        let accent = Module.processes.accent
        let selectedPID: Int32? = { if case .process(let pid) = state.inspector { return pid }; return nil }()

        VStack(alignment: .leading, spacing: 16) {
            ScreenHeader(title: "Processes", subtitle: summary(rows)) {
                SearchField(text: $state.search, prompt: "Name, PID or bundle", focus: $searchFocused)
            }

            HStack(spacing: 8) {
                ForEach(ProcFilter.allCases) { f in
                    Chip(title: f.rawValue, count: count(f), selected: state.filter == f, accent: accent) {
                        state.filter = f
                    }
                }
                Spacer()
            }

            VStack(spacing: 0) {
                ColumnHeader()
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                Rectangle().fill(Theme.hairline).frame(height: 1)
                if rows.isEmpty {
                    emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 1) {
                            ForEach(rows) { p in
                                ProcessRow(p: p, selected: selectedPID == p.pid, accent: accent)
                            }
                        }
                        .padding(8)
                    }
                    .scrollIndicators(.automatic)
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.22)))
            }
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .padding(.horizontal, 28)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .onChange(of: state.searchFocusRequest) { focusSearch() }
        .onAppear { if state.pendingSearchFocus { focusSearch() } }
    }

    private func focusSearch() {
        state.pendingSearchFocus = false
        DispatchQueue.main.async { searchFocused = true }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 30, weight: .light)).foregroundStyle(Theme.text3)
            Text(monitor.tick == 0 ? tr("Reading processes…") : tr("Nothing matches “{1}”", state.search))
                .font(Theme.rounded(15, .semibold))
            if monitor.tick > 0 {
                Text(tr("Try a shorter name, or switch the filter to All.")).font(.system(size: 12)).foregroundStyle(Theme.text3)
            }
        }
    }

    private func summary(_ rows: [ProcInfo]) -> String {
        let cpu = rows.reduce(0) { $0 + $1.cpu }
        let mem = rows.reduce(UInt64(0)) { $0 + $1.memory }
        return tr("{1} shown · CPU {2} · {3}", rows.count, Fmt.percent(cpu), Fmt.bytes(mem))
    }

    private func matches(_ p: ProcInfo, _ f: ProcFilter) -> Bool {
        switch f {
        case .all: true
        case .mine: p.uid == getuid()
        case .apps: p.appPath != nil
        case .system: p.uid != getuid()
        }
    }

    private func count(_ f: ProcFilter) -> Int {
        monitor.processes.reduce(0) { $0 + (matches($1, f) ? 1 : 0) }
    }

    private func visibleRows() -> [ProcInfo] {
        let q = state.search.trimmingCharacters(in: .whitespaces).lowercased()
        var list = monitor.processes.filter { matches($0, state.filter) }
        if !q.isEmpty {
            list = list.filter {
                $0.name.lowercased().contains(q)
                    || String($0.pid).hasPrefix(q)
                    || ($0.bundleID?.lowercased().contains(q) ?? false)
                    || ($0.path?.lowercased().contains(q) ?? false)
            }
        }
        let key = state.sortKey
        let asc = state.ascending
        list.sort { a, b in
            let o = Self.order(a, b, key)
            if o == 0 { return a.pid < b.pid }
            return asc ? o < 0 : o > 0
        }
        return list
    }

    private static func order(_ a: ProcInfo, _ b: ProcInfo, _ key: SortKey) -> Int {
        func cmp<T: Comparable>(_ x: T, _ y: T) -> Int { x < y ? -1 : (x > y ? 1 : 0) }
        switch key {
        case .name:
            switch a.name.localizedCaseInsensitiveCompare(b.name) {
            case .orderedAscending: return -1
            case .orderedDescending: return 1
            case .orderedSame: return 0
            }
        case .pid: return cmp(a.pid, b.pid)
        case .user: return cmp(a.user, b.user)
        case .cpu: return cmp(a.cpu, b.cpu)
        case .memory: return cmp(a.memory, b.memory)
        case .threads: return cmp(a.threads ?? -1, b.threads ?? -1)
        }
    }
}

enum Col {
    static let pid: CGFloat = 60
    static let user: CGFloat = 96
    static let cpu: CGFloat = 124
    static let memory: CGFloat = 86
    static let threads: CGFloat = 58
}

private struct ColumnHeader: View {
    var body: some View {
        HStack(spacing: 12) {
            SortHeader(title: "Name", key: .name, width: nil, alignment: .leading)
                .padding(.leading, 38)
            SortHeader(title: "PID", key: .pid, width: Col.pid, alignment: .trailing)
            SortHeader(title: "User", key: .user, width: Col.user, alignment: .leading)
            SortHeader(title: "CPU", key: .cpu, width: Col.cpu, alignment: .leading)
            SortHeader(title: "Memory", key: .memory, width: Col.memory, alignment: .trailing)
            SortHeader(title: "Threads", key: .threads, width: Col.threads, alignment: .trailing)
        }
    }
}

private struct SortHeader: View {
    let title: String
    let key: SortKey
    let width: CGFloat?
    let alignment: Alignment
    @Environment(AppState.self) private var state

    var body: some View {
        let active = state.sortKey == key
        Button {
            if active {
                state.ascending.toggle()
            } else {
                state.sortKey = key
                state.ascending = (key == .name || key == .user || key == .pid)
            }
        } label: {
            HStack(spacing: 4) {
                Text(tr(title))
                if active {
                    Image(systemName: state.ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .heavy))
                }
            }
            .font(.system(size: 10.5, weight: .bold))
            .tracking(Theme.track(0.7))
            .textCase(.uppercase)
            .foregroundStyle(active ? Color.white : Theme.text3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: width, alignment: alignment)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
    }
}

private struct ProcessRow: View {
    let p: ProcInfo
    let selected: Bool
    let accent: [Color]
    @Environment(AppState.self) private var state
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            ProcessIcon(p, size: 26)
            HStack(spacing: 6) {
                Text(p.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if p.isSuspended { Badge(text: "Paused", color: Theme.warn) }
                if p.isZombie { Badge(text: "Zombie", color: Theme.bad) }
                Spacer(minLength: 4)
                if hover {
                    Button { state.quit(p, force: false) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .heavy))
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help(tr("Quit {1}", p.name))
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(verbatim: "\(p.pid)")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Theme.text2)
                .frame(width: Col.pid, alignment: .trailing)
            Text(p.user)
                .font(.system(size: 12))
                .foregroundStyle(p.uid == getuid() ? Theme.text2 : Theme.text3)
                .lineLimit(1)
                .frame(width: Col.user, alignment: .leading)
            HStack(spacing: 8) {
                Text(Fmt.percent(p.cpu))
                    .font(.system(size: 12, weight: p.cpu >= 50 ? .semibold : .regular))
                    .monospacedDigit()
                    .frame(width: 46, alignment: .trailing)
                MiniBar(value: p.cpu / 100, colors: Theme.load(p.cpu / 100), width: 62, height: 4)
            }
            .frame(width: Col.cpu, alignment: .leading)
            Text(Fmt.bytes(p.memory))
                .font(.system(size: 12, weight: p.memory > 1 << 30 ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(memoryColor)
                .frame(width: Col.memory, alignment: .trailing)
            Text(p.threads.map(String.init) ?? "—")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Theme.text3)
                .frame(width: Col.threads, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected
                      ? AnyShapeStyle(LinearGradient(colors: accent.map { $0.opacity(0.3) }, startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(Color.white.opacity(hover ? 0.05 : 0)))
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(accent[0].opacity(0.35))
            }
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { state.select(p.pid) }
        .contextMenu { ProcessMenu(p: p) }
    }

    private var memoryColor: Color {
        switch p.memory {
        case (1 << 30)...: .white
        case (300 << 20)...: Color.white.opacity(0.85)
        default: Theme.text2
        }
    }
}

struct ProcessMenu: View {
    let p: ProcInfo
    @Environment(AppState.self) private var state

    var body: some View {
        Button(tr("Quit {1}", p.name)) { state.quit(p, force: false) }
        Button(tr("Force Quit {1}…", p.name)) { state.quit(p, force: true) }
        Button(p.isSuspended ? tr("Resume") : tr("Pause…")) { state.toggleSuspend(p) }
        Divider()
        Button(tr("Show Details")) { state.select(p.pid) }
        Button(tr("Reveal in Finder")) { ProcessControl.reveal(p.path) }.disabled(p.path == nil)
        Divider()
        Button(tr("Copy PID")) { copy("\(p.pid)") }
        Button(tr("Copy Path")) { copy(p.path ?? "") }.disabled(p.path == nil)
    }

    private func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }
}
