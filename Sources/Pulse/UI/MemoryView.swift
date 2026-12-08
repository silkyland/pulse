import SwiftUI
import Charts

private struct Segment: Identifiable {
    let id: String
    let bytes: UInt64
    let color: Color
    let explain: String
}

private enum Hog: Identifiable {
    case group(AppGroup)
    case process(ProcInfo)
    var id: String {
        switch self {
        case .group(let g): "g:" + g.id
        case .process(let p): "p:\(p.pid)"
        }
    }
    var memory: UInt64 {
        switch self {
        case .group(let g): g.memory
        case .process(let p): p.memory
        }
    }
}

struct MemoryView: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let s = monitor.system
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Memory",
                             subtitle: tr("{1} used of {2} · {3} cached", Fmt.bytes(s.memUsed), Fmt.bytes(s.memTotal), Fmt.bytes(s.memCached)))
                HStack(spacing: 20) {
                    BreakdownCard(sys: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 20) {
                        PressureCard(sys: s)
                        SwapCard(sys: s)
                    }
                    .frame(width: 330)
                    .frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
                HogsCard()
            }
            .padding(.horizontal, 28)
            .padding(.top, 40)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }
}

private struct BreakdownCard: View {
    let sys: SystemSnapshot

    private var segments: [Segment] {
        [
            Segment(id: "App Memory", bytes: sys.memApp, color: Color(hex: 0xFF6FD8), explain: "In use by your apps right now"),
            Segment(id: "Wired", bytes: sys.memWired, color: Color(hex: 0xFFC15C), explain: "Reserved by macOS — can't be freed"),
            Segment(id: "Compressed", bytes: sys.memCompressed, color: Color(hex: 0x8F5BFF), explain: "Squeezed to make room for more"),
            Segment(id: "Cached Files", bytes: sys.memCached, color: Color(hex: 0x45E3FF), explain: "Recent files, handed back instantly when needed"),
            Segment(id: "Free", bytes: sys.memFree, color: Color.white.opacity(0.16), explain: "Not in use"),
        ]
    }

    var body: some View {
        HStack(spacing: 30) {
            ZStack {
                Chart(segments) { s in
                    SectorMark(angle: .value("Bytes", Double(s.bytes)), innerRadius: .ratio(0.7), angularInset: 1.5)
                        .cornerRadius(5)
                        .foregroundStyle(s.color)
                }
                .chartLegend(.hidden)
                VStack(spacing: 2) {
                    Text(Fmt.bytes(sys.memUsed)).font(Theme.rounded(26, .bold)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(tr("used of {1}", Fmt.bytes(sys.memTotal))).font(.system(size: 12)).foregroundStyle(Theme.text2)
                }
            }
            .frame(width: 230, height: 230)
            .shadow(color: Color(hex: 0xFF4D6D).opacity(0.25), radius: 24)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(segments) { s in
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 3).fill(s.color).frame(width: 10, height: 10).padding(.top, 3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr(s.id)).font(.system(size: 13, weight: .semibold))
                            Text(tr(s.explain)).font(.system(size: 11.5)).foregroundStyle(Theme.text3)
                        }
                        Spacer(minLength: 10)
                        Text(Fmt.bytes(s.bytes)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(padding: 26)
    }
}

private struct PressureCard: View {
    let sys: SystemSnapshot

    var body: some View {
        let (label, color, text) = describe(sys.pressure)
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Memory pressure", symbol: "gauge.with.dots.needle.33percent")
            HStack(spacing: 4) {
                ForEach([Pressure.normal, .warning, .critical], id: \.rawValue) { level in
                    Capsule()
                        .fill(level.rawValue <= sys.pressure.rawValue ? describe(level).1 : Color.white.opacity(0.08))
                        .frame(height: 6)
                }
            }
            Text(tr(label)).font(Theme.rounded(20, .bold)).foregroundStyle(color)
            Text(tr(text)).font(.system(size: 12)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func describe(_ p: Pressure) -> (String, Color, String) {
        switch p {
        case .normal:
            ("Comfortable", Theme.good,
             "Your Mac has enough memory for what you're doing. A high “used” number is normal — macOS keeps memory busy on purpose so apps open faster.")
        case .warning:
            ("Getting tight", Theme.warn,
             "macOS has started squeezing memory to keep up. Everything still works, but quitting an app you don't need keeps things snappy.")
        case .critical:
            ("Out of memory", Theme.bad,
             "Your Mac is moving memory to disk. Expect freezes until you quit something heavy from the list below.")
        }
    }
}

private struct SwapCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(title: "Swap", symbol: "internaldrive", trailing: sys.swapTotal > 0 ? tr("of {1}", Fmt.bytes(sys.swapTotal)) : nil)
            Text(Fmt.bytes(sys.swapUsed)).font(Theme.rounded(22, .bold)).monospacedDigit()
            Text(tr("Memory parked on disk when RAM ran short. A little is normal; several GB that keep growing mean you need to close apps."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }
}

private struct HogsCard: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state

    var body: some View {
        let hogs = topHogs()
        let maxMem = Double(hogs.first?.memory ?? 1)
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(title: "Using the most memory", symbol: "chart.bar.fill", trailing: "apps include their helpers")
            VStack(spacing: 2) {
                ForEach(hogs) { h in
                    HogRow(hog: h, fraction: Double(h.memory) / max(maxMem, 1))
                }
            }
        }
        .card()
    }

    private func topHogs() -> [Hog] {
        var items: [Hog] = monitor.groups.map { .group($0) }
        items += monitor.processes.filter { $0.appPath == nil }.map { .process($0) }
        return Array(items.sorted { $0.memory > $1.memory }.prefix(10))
    }
}

private struct HogRow: View {
    let hog: Hog
    let fraction: Double
    @Environment(AppState.self) private var state
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.text3)
            }
            .frame(width: 220, alignment: .leading)
            MiniBar(value: fraction, colors: Module.memory.accent, height: 6)
            Text(Fmt.bytes(hog.memory))
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .frame(width: 84, alignment: .trailing)
            Button(tr("Quit")) { quit() }
                .buttonStyle(.pill(.secondary, compact: true))
                .opacity(hover ? 1 : 0.55)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { select() }
    }

    @ViewBuilder private var icon: some View {
        switch hog {
        case .group(let g): ProcessIcon(group: g, size: 30)
        case .process(let p): ProcessIcon(p, size: 30)
        }
    }

    private var name: String {
        switch hog {
        case .group(let g): g.name
        case .process(let p): p.name
        }
    }

    private var subtitle: String {
        switch hog {
        case .group(let g): g.count == 1 ? tr("App") : tr("App · {1} processes", g.count)
        case .process(let p): tr("Process · {1}", p.user)
        }
    }

    private func quit() {
        switch hog {
        case .group(let g): state.quitGroup(g, force: false)
        case .process(let p): state.quit(p, force: false)
        }
    }

    private func select() {
        switch hog {
        case .group(let g): state.selectGroup(g.id)
        case .process(let p): state.select(p.pid)
        }
    }
}
