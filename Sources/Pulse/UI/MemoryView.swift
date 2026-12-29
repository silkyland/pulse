import SwiftUI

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
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: "Memory",
                             subtitle: tr("{1} used of {2} · {3} cached", Fmt.bytes(s.memUsed), Fmt.bytes(s.memTotal), Fmt.bytes(s.memCached)))
                HStack(spacing: 16) {
                    BreakdownCard(sys: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 16) {
                        PressureCard(sys: s)
                        SwapCard(sys: s)
                    }
                    .frame(width: 320)
                    .frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
                HogsCard()
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }
}

private struct BreakdownCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(Fmt.bytes(sys.memUsed)).font(.system(size: 48)).monospacedDigit().tracking(-1)
                Text(tr("used of {1}", Fmt.bytes(sys.memTotal))).font(.system(size: 13)).foregroundStyle(Theme.text2)
            }
            MemoryBar(sys: sys, height: 48, radius: 6).padding(.top, 16).padding(.bottom, 12)
            ForEach(MemorySegment.all(sys)) { s in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 2).fill(s.color).frame(width: 12, height: 12)
                    Text(tr(s.id)).frame(width: 128, alignment: .leading)
                    Text(tr(s.explain)).font(.system(size: 12)).foregroundStyle(Theme.text3).lineLimit(1)
                    Spacer(minLength: 12)
                    Text(Fmt.bytes(s.bytes)).monospacedDigit()
                }
                .font(.system(size: 13))
                .frame(minHeight: 40)
                .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

private struct PressureCard: View {
    let sys: SystemSnapshot

    var body: some View {
        let (label, color, text) = describe(sys.pressure)
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Memory pressure")
            HStack(spacing: 4) {
                ForEach([Pressure.normal, .warning, .critical], id: \.rawValue) { level in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(level.rawValue <= sys.pressure.rawValue ? describe(level).1 : Theme.track)
                        .frame(height: 4)
                }
            }
            Text(tr(label)).font(.system(size: 20, weight: .medium)).foregroundStyle(color)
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
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Swap", trailing: sys.swapTotal > 0 ? tr("of {1}", Fmt.bytes(sys.swapTotal)) : nil)
            Text(Fmt.bytes(sys.swapUsed)).font(.system(size: 20, weight: .medium)).monospacedDigit()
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
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Using the most memory", trailing: "apps include their helpers")
            VStack(spacing: 0) {
                ForEach(hogs) { h in
                    HogRow(hog: h, fraction: Double(h.memory) / max(maxMem, 1))
                }
            }
            .padding(.horizontal, -8)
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
                Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(subtitle).font(.system(size: 12)).foregroundStyle(Theme.text3)
            }
            .frame(width: 220, alignment: .leading)
            MiniBar(value: fraction, height: 4)
            Text(Fmt.bytes(hog.memory))
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .frame(width: 84, alignment: .trailing)
            Button(tr("Quit")) { quit() }
                .buttonStyle(.control(.secondary, compact: true))
                .opacity(hover ? 1 : 0.75)
        }
        .padding(.horizontal, 8)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.text.opacity(hover ? 0.04 : 0)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { select() }
    }

    @ViewBuilder private var icon: some View {
        switch hog {
        case .group(let g): ProcessIcon(group: g, size: 28)
        case .process(let p): ProcessIcon(p, size: 28)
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
