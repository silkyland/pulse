import SwiftUI
import Charts

private enum NetFilter: String, CaseIterable, Identifiable {
    case active = "Active Now", connected = "Connected", all = "All"
    var id: Self { self }
}

struct NetworkView: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state
    @State private var filter: NetFilter = .connected

    var body: some View {
        let s = monitor.system
        let rows = visible()
        let talking = monitor.netProcs.filter { !$0.peers.isEmpty }.count

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: "Network",
                             subtitle: monitor.netReady
                                ? tr("{1} apps and services have open connections", talking)
                                : tr("Listening for network activity…"))

                HStack(spacing: 16) {
                    ThroughputCard(sys: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    TotalsCard(sys: s, procs: monitor.netProcs).frame(width: 320).frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        CardTitle(title: "Who's using the network")
                        Segmented(options: NetFilter.allCases.map {
                            .init(value: $0, title: tr($0.rawValue), count: monitor.netReady ? count($0) : nil)
                        }, selection: $filter)
                    }
                    if !monitor.netReady {
                        loading
                    } else if rows.isEmpty {
                        Text(filter == .active ? tr("Nothing is sending or receiving right now.") : tr("No connections."))
                            .font(.system(size: 13)).foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        NetHeader().padding(.top, 4)
                        let peak = max(rows.map(\.rate).max() ?? 0, 1)
                        VStack(spacing: 0) {
                            ForEach(rows) { n in NetRow(n: n, peak: peak) }
                        }
                        .padding(.horizontal, -8)
                    }
                }
                .card()
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }

    private var loading: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(tr("Reading connections…")).font(.system(size: 13)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func matches(_ n: NetProc, _ f: NetFilter) -> Bool {
        switch f {
        case .active: n.rate > 0
        case .connected: !n.peers.isEmpty || n.rate > 0
        case .all: true
        }
    }

    private func count(_ f: NetFilter) -> Int { monitor.netProcs.filter { matches($0, f) }.count }

    private func visible() -> [NetProc] {
        monitor.netProcs
            .filter { matches($0, filter) }
            .sorted { $0.rate == $1.rate ? $0.total > $1.total : $0.rate > $1.rate }
    }
}

private struct ThroughputCard: View {
    let sys: SystemSnapshot
    @Environment(Monitor.self) private var monitor

    private struct Pt: Identifiable { let id: Int; let kind: String; let v: Double }

    var body: some View {
        let pts = monitor.netInHistory.enumerated().map { Pt(id: $0.offset, kind: "Download", v: $0.element) }
            + monitor.netOutHistory.enumerated().map { Pt(id: $0.offset, kind: "Upload", v: $0.element) }
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 32) {
                big("Download", "arrow.down", sys.netIn, Theme.ink)
                big("Upload", "arrow.up", sys.netOut, Theme.bar)
                Spacer()
            }
            Chart(pts) { p in
                AreaMark(x: .value("t", p.id), y: .value("rate", p.v), series: .value("k", p.kind), stacking: .unstacked)
                    .foregroundStyle(by: .value("k", p.kind))
                    .interpolationMethod(.monotone)
                    .opacity(0.12)
                LineMark(x: .value("t", p.id), y: .value("rate", p.v), series: .value("k", p.kind))
                    .foregroundStyle(by: .value("k", p.kind))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
            .chartForegroundStyleScale([
                "Download": Theme.ink,
                "Upload": Theme.bar,
            ])
            .chartLegend(.hidden)
            .chartXAxis(.hidden)
            .chartXScale(domain: 0...(Monitor.historyLength - 1))
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Theme.hairline)
                    AxisValueLabel {
                        if let d = v.as(Double.self) { Text(Fmt.rate(d)).foregroundStyle(Theme.text3) }
                    }
                }
            }
            .frame(height: 150)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func big(_ label: String, _ symbol: String, _ rate: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(c)
                Text(tr(label)).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
            }
            Text(Fmt.rate(rate)).font(.system(size: 28, weight: .medium)).monospacedDigit()
        }
    }
}

private struct TotalsCard: View {
    let sys: SystemSnapshot
    let procs: [NetProc]

    var body: some View {
        let conns = procs.flatMap(\.peers)
        let established = conns.filter { $0.state == "Established" }.count
        let local = conns.filter(\.isLocal).count
        let listening = procs.flatMap(\.listeners).count
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title: "Since the last restart").padding(.bottom, 10)
            row("Downloaded", Fmt.bytes(sys.netTotalIn))
            row("Uploaded", Fmt.bytes(sys.netTotalOut))
            CardTitle(title: "Right now").padding(.top, 16).padding(.bottom, 10)
            row("Open connections", "\(established)")
            row("To your local network", "\(local)")
            row("Waiting for connections", "\(listening)")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(tr(label)).font(.system(size: 13)).foregroundStyle(Theme.text2)
            Spacer()
            Text(value).font(.system(size: 13, weight: .medium)).monospacedDigit()
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }
}

private enum NetCol {
    static let conns: CGFloat = 96
    static let rate: CGFloat = 92
    static let total: CGFloat = 92
}

private struct NetHeader: View {
    var body: some View {
        HStack(spacing: 12) {
            Text(tr("App or service")).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 40)
            Text(tr("Connections")).frame(width: NetCol.conns, alignment: .trailing)
            Text(tr("Down")).frame(width: NetCol.rate, alignment: .trailing)
            Text(tr("Up")).frame(width: NetCol.rate, alignment: .trailing)
            Text(tr("Total")).frame(width: NetCol.total, alignment: .trailing)
            Color.clear.frame(width: 60)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Theme.text3)
    }
}

private struct NetRow: View {
    let n: NetProc
    let peak: Double
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state
    @State private var hover = false

    var body: some View {
        let p = monitor.byPID[n.pid]
        let peers = n.peers
        HStack(spacing: 12) {
            Group {
                if let p { ProcessIcon(p, size: 28) } else { GlyphIcon(symbol: "network", size: 24).frame(width: 28) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(p?.name ?? n.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                MiniBar(value: n.rate / peak, color: Theme.ink, width: 120, height: 3)
                    .opacity(n.rate > 0 ? 1 : 0.35)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(peers.isEmpty ? "—" : "\(peers.count)")
                .frame(width: NetCol.conns, alignment: .trailing)
                .foregroundStyle(Theme.text2)
            Text(n.rateIn > 0 ? Fmt.rate(n.rateIn) : "—")
                .frame(width: NetCol.rate, alignment: .trailing)
                .foregroundStyle(n.rateIn > 0 ? Theme.text : Theme.text3)
            Text(n.rateOut > 0 ? Fmt.rate(n.rateOut) : "—")
                .frame(width: NetCol.rate, alignment: .trailing)
                .foregroundStyle(n.rateOut > 0 ? Theme.text : Theme.text3)
            Text(Fmt.bytes(n.total))
                .frame(width: NetCol.total, alignment: .trailing)
                .foregroundStyle(Theme.text2)
            Group {
                if let p {
                    Button(tr("Quit")) { state.quit(p, force: false) }
                        .buttonStyle(.control(.secondary, compact: true))
                        .opacity(hover ? 1 : 0)
                } else {
                    Color.clear
                }
            }
            .frame(width: 60)
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .padding(.horizontal, 8)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.text.opacity(hover ? 0.04 : 0)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { if p != nil { state.select(n.pid) } }
    }
}

/// The connection list shown in a process's details.
struct ConnectionsSection: View {
    let net: NetProc

    var body: some View {
        let peers = net.peers
        let listening = net.listeners
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("Network")).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
                Spacer()
                Text("↓ \(Fmt.rate(net.rateIn))   ↑ \(Fmt.rate(net.rateOut))")
                    .font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Theme.text2)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 0) {
                if peers.isEmpty {
                    Text(tr("No open connections right now."))
                        .font(.system(size: 12)).foregroundStyle(Theme.text3)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                ForEach(peers.prefix(12)) { c in row(c) }
                if peers.count > 12 {
                    Text(tr("+ {1} more", peers.count - 12)).font(.system(size: 12)).foregroundStyle(Theme.text3).padding(10)
                }
            }
            .surface()
            if !listening.isEmpty {
                Text(tr("Waiting for connections on port {1}", listening.map(\.localPort).uniqued().prefix(4).joined(separator: ", ")))
                    .font(.system(size: 12)).foregroundStyle(Theme.text3).padding(.horizontal, 4)
            }
        }
    }

    private func row(_ c: NetConnection) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(stateColor(c.state)).frame(width: 6, height: 6).padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(c.remoteHost):\(c.remotePort)")
                    .font(.system(size: 12, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
                Text([c.service.map { tr($0) }, c.isLocal ? tr("Local network") : nil, c.state.isEmpty ? c.proto.uppercased() : tr(c.state),
                      c.rtt.map { tr("{1} away", $0) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 12)).foregroundStyle(Theme.text3).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(Fmt.bytes(c.bytesIn + c.bytesOut)).font(.system(size: 12, weight: .medium)).monospacedDigit()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private func stateColor(_ s: String) -> Color {
        switch s {
        case "Established": Theme.good
        case "", "Listen": Theme.text3
        default: Theme.warn
        }
    }
}

private extension Sequence where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
