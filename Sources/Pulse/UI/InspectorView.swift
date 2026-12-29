import SwiftUI

struct InspectorPanel: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Details"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.text3)
                Spacer()
                Button { state.closeInspector() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.raised))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(state.confirm == nil ? .cancelAction : nil)
                .help(tr("Close (Esc)"))
            }
            .padding(.horizontal, 20)
            .padding(.top, 40)
            .padding(.bottom, 8)

            ScrollView {
                switch state.inspector {
                case .process(let pid): ProcessInspector(pid: pid)
                case .group(let id): GroupInspector(groupID: id)
                case nil: EmptyView()
                }
            }
            .scrollIndicators(.hidden)
            // A fresh view per target: switching from a process to an app in place left the panel blank.
            .id(state.inspector)
        }
        .frame(width: 340)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.hairline).frame(width: 1)
        }
    }
}

private struct ProcessInspector: View {
    let pid: Int32
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state

    var body: some View {
        if let p = monitor.byPID[pid] {
            content(p)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle").font(.system(size: 32)).foregroundStyle(Theme.good)
                Text(tr("This process has ended")).font(.system(size: 16, weight: .medium))
                Text(tr("PID {1} is no longer running.", pid)).font(.system(size: 12)).foregroundStyle(Theme.text3)
                Button(tr("Close")) { state.closeInspector() }.buttonStyle(.control(.secondary, compact: true)).padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
    }

    private func content(_ p: ProcInfo) -> some View {
        let history = monitor.pidCPU[p.pid] ?? []
        let padded = Array(repeating: 0.0, count: max(0, Monitor.historyLength - history.count)) + history
        let parent = monitor.byPID[p.ppid]

        return VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                ProcessIcon(p, size: 64)
                Text(p.name).font(.system(size: 20, weight: .medium)).multilineTextAlignment(.center).lineLimit(2)
                if let path = p.path {
                    Text(path)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.text3)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                }
                HStack(spacing: 6) {
                    if p.isRegularApp { Badge(text: "App") }
                    Badge(text: p.user)
                    if p.isSuspended { Badge(text: "Paused", color: Theme.warn) }
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("CPU")).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Fmt.percent(p.cpu))
                        .font(.system(size: 28, weight: .medium))
                        .monospacedDigit()
                }
                Sparkline(values: padded, maxValue: max(100, padded.max() ?? 0))
                    .frame(height: 54)
                HStack {
                    Text(p.memoryIsFootprint ? tr("Memory") : tr("Memory (resident)"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Fmt.bytes(p.memory)).font(.system(size: 16, weight: .medium)).monospacedDigit()
                }
                .padding(.top, 4)
            }
            .card(padding: 16)

            VStack(spacing: 0) {
                InfoRow(label: "PID", value: "\(p.pid)")
                if let parent {
                    InfoRow(label: "Started by", value: "\(parent.name) (\(parent.ppid == 0 && parent.pid == 1 ? "1" : "\(parent.pid)"))",
                            tint: Theme.ink) { state.select(parent.pid) }
                } else {
                    InfoRow(label: "Started by", value: "PID \(p.ppid)")
                }
                InfoRow(label: "Running since", value: Fmt.relative(p.startDate))
                InfoRow(label: "Threads", value: p.threads.map(String.init) ?? "—")
                if let r = p.diskReadTotal, let w = p.diskWriteTotal {
                    InfoRow(label: "Disk read", value: "\(Fmt.bytes(r)) · \(Fmt.rate(p.diskReadRate ?? 0))")
                    InfoRow(label: "Disk written", value: "\(Fmt.bytes(w)) · \(Fmt.rate(p.diskWriteRate ?? 0))")
                }
                if let power = p.power {
                    InfoRow(label: "Power draw", value: String(format: "%.2f W", power))
                }
                if let b = p.bundleID { InfoRow(label: "Bundle ID", value: b) }
            }
            .surface()

            if let net = monitor.netByPID[p.pid] {
                ConnectionsSection(net: net)
            }

            if p.restricted && p.pid != 0 {
                Notice(symbol: "lock.fill",
                       text: tr("{1} runs as {2}. macOS shows only basic details for it, and stopping it will ask for your Mac password.", p.name, p.user))
            }
            if let w = Critical.warning(for: p), p.pid != 0 {
                Notice(symbol: "exclamationmark.triangle.fill", text: tr(w))
            }

            VStack(spacing: 8) {
                Button { state.quit(p, force: false) } label: {
                    Label(p.isRegularApp ? tr("Quit App") : tr("Quit"), systemImage: "xmark.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.control(.primary))
                Button { state.quit(p, force: true) } label: {
                    Label(tr("Force Quit"), systemImage: "bolt").frame(maxWidth: .infinity)
                }
                .buttonStyle(.control(.destructive))
                HStack(spacing: 8) {
                    Button { state.toggleSuspend(p) } label: {
                        Label(p.isSuspended ? tr("Resume") : tr("Pause"), systemImage: p.isSuspended ? "play" : "pause")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.control(.secondary))
                    Button { ProcessControl.reveal(p.path) } label: {
                        Label(tr("Reveal"), systemImage: "folder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.control(.secondary))
                    .disabled(p.path == nil)
                }
            }
            .disabled(p.pid == 0)
            .opacity(p.pid == 0 ? 0.4 : 1)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }
}

private struct GroupInspector: View {
    let groupID: String
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state

    var body: some View {
        if let g = monitor.group(groupID) {
            content(g)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle").font(.system(size: 32)).foregroundStyle(Theme.good)
                Text(tr("This app has quit")).font(.system(size: 16, weight: .medium))
                Button(tr("Close")) { state.closeInspector() }.buttonStyle(.control(.secondary, compact: true)).padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
    }

    private func content(_ g: AppGroup) -> some View {
        let members = g.pids.compactMap { monitor.byPID[$0] }.sorted { $0.memory > $1.memory }

        return VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                ProcessIcon(group: g, size: 64)
                Text(g.name).font(.system(size: 20, weight: .medium))
                if let b = g.bundleID {
                    Text(b).font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.text3).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                stat("CPU", Fmt.percent(g.cpu))
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 34)
                stat("Memory", Fmt.bytes(g.memory))
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 34)
                stat("Processes", "\(g.count)")
            }
            .card(padding: 16)

            VStack(alignment: .leading, spacing: 6) {
                Text(tr("What it's running"))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
                    .padding(.leading, 4)
                VStack(spacing: 0) {
                    ForEach(members) { p in
                        Button { state.select(p.pid) } label: {
                            HStack(spacing: 8) {
                                Text(p.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 8)
                                Text(Fmt.percent(p.cpu)).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.text3)
                                Text(Fmt.bytes(p.memory)).font(.system(size: 12, weight: .medium)).monospacedDigit()
                                    .frame(width: 66, alignment: .trailing)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                        }
                    }
                }
                .surface()
            }

            VStack(spacing: 8) {
                Button { state.quitGroup(g, force: false) } label: {
                    Label(g.isRegular ? tr("Quit {1}", g.name) : tr("Stop {1}", g.name), systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.control(.primary))
                HStack(spacing: 8) {
                    Button { state.quitGroup(g, force: true) } label: {
                        Label(tr("Force Quit"), systemImage: "bolt").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.control(.destructive))
                    Button { ProcessControl.reveal(g.id) } label: {
                        Label(tr("Reveal"), systemImage: "folder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.control(.secondary))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 16, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Text(tr(label)).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
        }
        .frame(maxWidth: .infinity)
    }
}
