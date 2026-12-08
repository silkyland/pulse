import SwiftUI

struct InspectorPanel: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Details"))
                    .font(.system(size: 11, weight: .bold))
                    .tracking(Theme.track(1.2))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.text3)
                Spacer()
                Button { state.closeInspector() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .heavy))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(state.confirm == nil ? .cancelAction : nil)
                .help(tr("Close (Esc)"))
            }
            .padding(.horizontal, 20)
            .padding(.top, 40)
            .padding(.bottom, 6)

            ScrollView {
                switch state.inspector {
                case .process(let pid): ProcessInspector(pid: pid)
                case .group(let id): GroupInspector(groupID: id)
                case nil: EmptyView()
                }
            }
            .scrollIndicators(.hidden)
        }
        .frame(width: 340)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.28))
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1)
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
                Image(systemName: "checkmark.circle").font(.system(size: 38, weight: .light)).foregroundStyle(Theme.good)
                Text(tr("This process has ended")).font(Theme.rounded(16, .semibold))
                Text(tr("PID {1} is no longer running.", pid)).font(.system(size: 12)).foregroundStyle(Theme.text3)
                Button(tr("Close")) { state.closeInspector() }.buttonStyle(.pill(.secondary, compact: true)).padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
    }

    private func content(_ p: ProcInfo) -> some View {
        let accent = state.module.accent
        let history = monitor.pidCPU[p.pid] ?? []
        let padded = Array(repeating: 0.0, count: max(0, Monitor.historyLength - history.count)) + history
        let parent = monitor.byPID[p.ppid]

        return VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 10) {
                ProcessIcon(p, size: 76).shadow(color: .black.opacity(0.4), radius: 14, y: 6)
                Text(p.name).font(Theme.rounded(20, .bold)).multilineTextAlignment(.center).lineLimit(2)
                if let path = p.path {
                    Text(path)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.text3)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                }
                HStack(spacing: 6) {
                    if p.isRegularApp { Badge(text: "App", color: accent[0]) }
                    Badge(text: p.user)
                    if p.isSuspended { Badge(text: "Paused", color: Theme.warn) }
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("CPU")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Fmt.percent(p.cpu))
                        .font(Theme.rounded(24, .bold))
                        .monospacedDigit()
                }
                Sparkline(values: padded, maxValue: max(100, padded.max() ?? 0), colors: accent)
                    .frame(height: 54)
                HStack {
                    Text(p.memoryIsFootprint ? tr("Memory") : tr("Memory (resident)"))
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text2)
                    Spacer()
                    Text(Fmt.bytes(p.memory)).font(Theme.rounded(17, .semibold)).monospacedDigit()
                }
                .padding(.top, 4)
            }
            .card(padding: 16)

            VStack(spacing: 0) {
                InfoRow(label: "PID", value: "\(p.pid)")
                if let parent {
                    InfoRow(label: "Started by", value: "\(parent.name) (\(parent.ppid == 0 && parent.pid == 1 ? "1" : "\(parent.pid)"))",
                            tint: accent[0]) { state.select(parent.pid) }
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
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.07)))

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

            VStack(spacing: 10) {
                Button { state.quit(p, force: false) } label: {
                    Label(p.isRegularApp ? tr("Quit App") : tr("Quit"), systemImage: "xmark.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill(.primary(accent)))
                Button { state.quit(p, force: true) } label: {
                    Label(tr("Force Quit"), systemImage: "bolt.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill(.destructive))
                HStack(spacing: 10) {
                    Button { state.toggleSuspend(p) } label: {
                        Label(p.isSuspended ? tr("Resume") : tr("Pause"), systemImage: p.isSuspended ? "play.fill" : "pause.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill(.secondary))
                    Button { ProcessControl.reveal(p.path) } label: {
                        Label(tr("Reveal"), systemImage: "folder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill(.secondary))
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
                Image(systemName: "checkmark.circle").font(.system(size: 38, weight: .light)).foregroundStyle(Theme.good)
                Text(tr("This app has quit")).font(Theme.rounded(16, .semibold))
                Button(tr("Close")) { state.closeInspector() }.buttonStyle(.pill(.secondary, compact: true)).padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
    }

    private func content(_ g: AppGroup) -> some View {
        let accent = state.module.accent
        let members = g.pids.compactMap { monitor.byPID[$0] }.sorted { $0.memory > $1.memory }

        return VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 10) {
                ProcessIcon(group: g, size: 80).shadow(color: .black.opacity(0.4), radius: 14, y: 6)
                Text(g.name).font(Theme.rounded(21, .bold))
                if let b = g.bundleID {
                    Text(b).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text3).textSelection(.enabled)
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
            .card(padding: 14)

            VStack(alignment: .leading, spacing: 6) {
                Text(tr("WHAT IT'S RUNNING"))
                    .font(.system(size: 10.5, weight: .bold)).tracking(Theme.track(1)).foregroundStyle(Theme.text3)
                    .padding(.leading, 4)
                VStack(spacing: 0) {
                    ForEach(members) { p in
                        Button { state.select(p.pid) } label: {
                            HStack(spacing: 10) {
                                Text(p.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 8)
                                Text(Fmt.percent(p.cpu)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(Theme.text3)
                                Text(Fmt.bytes(p.memory)).font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                                    .frame(width: 66, alignment: .trailing)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1).padding(.leading, 12)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.07)))
            }

            VStack(spacing: 10) {
                Button { state.quitGroup(g, force: false) } label: {
                    Label(g.isRegular ? tr("Quit {1}", g.name) : tr("Stop {1}", g.name), systemImage: "xmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill(.primary(accent)))
                HStack(spacing: 10) {
                    Button { state.quitGroup(g, force: true) } label: {
                        Label(tr("Force Quit"), systemImage: "bolt.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill(.destructive))
                    Button { ProcessControl.reveal(g.id) } label: {
                        Label(tr("Reveal"), systemImage: "folder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill(.secondary))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(Theme.rounded(16, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Text(tr(label).uppercased()).font(.system(size: 9.5, weight: .bold)).tracking(Theme.track(0.8)).foregroundStyle(Theme.text3)
        }
        .frame(maxWidth: .infinity)
    }
}
