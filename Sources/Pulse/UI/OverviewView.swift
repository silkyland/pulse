import SwiftUI

struct Health {
    enum Level {
        case good, fair, poor
        var color: Color {
            switch self {
            case .good: Theme.good
            case .fair: Theme.warn
            case .poor: Theme.bad
            }
        }
        var label: String {
            switch self {
            case .good: tr("Healthy")
            case .fair: tr("Busy")
            case .poor: tr("Struggling")
            }
        }
        var symbol: String {
            switch self {
            case .good: "checkmark.seal.fill"
            case .fair: "exclamationmark.circle.fill"
            case .poor: "exclamationmark.triangle.fill"
            }
        }
    }

    let level: Level
    let title: String
    let detail: String

    /// The one sentence a person needs: is my Mac OK, and if not, what do I do.
    @MainActor static func evaluate(_ m: Monitor) -> Health {
        let s = m.system
        if m.tick == 0 {
            return Health(level: .good, title: tr("Taking the first reading…"), detail: tr("Looking at every process on your Mac."))
        }
        let top = m.processes.max { $0.cpu < $1.cpu }
        let heaviest = m.groups.max { $0.memory < $1.memory }
        if s.pressure == .critical {
            let tip = heaviest.map { tr("Quitting {1} would free about {2}.", $0.name, Fmt.bytes($0.memory)) } ?? tr("Quit an app you aren't using.")
            return Health(level: .poor, title: tr("Your Mac is running out of memory"),
                          detail: tr("Apps may freeze or show the spinning wheel. {1}", tip))
        }
        if s.thermal == .serious || s.thermal == .critical {
            return Health(level: .fair, title: tr("Your Mac is running hot"),
                          detail: tr("macOS is slowing the processor down to cool off, so things may feel sluggish."))
        }
        if s.pressure == .warning {
            return Health(level: .fair, title: tr("Memory is getting tight"),
                          detail: tr("macOS is compressing memory to keep up. You may notice short pauses when switching apps."))
        }
        if s.cpuTotal > 0.85, let top {
            return Health(level: .fair, title: tr("Your processor is working hard"),
                          detail: tr("{1} is the busiest right now, at {2} of one core.", top.name, Fmt.percent(top.cpu)))
        }
        return Health(level: .good, title: tr("Your Mac is running smoothly"),
                      detail: tr("{1} processes · up {2} since the last restart", s.processCount, Fmt.duration(s.uptime)))
    }
}

struct OverviewView: View {
    @Environment(Monitor.self) private var monitor
    private let side: CGFloat = 320

    var body: some View {
        let sys = monitor.system
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HealthHeader(health: Health.evaluate(monitor)).padding(.bottom, 8)

                HStack(spacing: 16) {
                    ProcessorCard().frame(maxWidth: .infinity, maxHeight: .infinity)
                    FactsCard(sys: sys).frame(width: side).frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 16) {
                    TopConsumersCard().frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 16) {
                        MemoryCard(sys: sys)
                        NetworkCard()
                        CoresCard(sys: sys)
                    }
                    .frame(width: side)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }
}

private struct HealthHeader: View {
    let health: Health

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(health.title).font(.system(size: 28, weight: .medium))
                HStack(spacing: 8) {
                    Image(systemName: health.level.symbol).foregroundStyle(health.level.color)
                    Text(health.level.label).foregroundStyle(health.level.color)
                    Text(health.detail).foregroundStyle(Theme.text2).monospacedDigit()
                }
                .font(.system(size: 13))
            }
            Spacer(minLength: 16)
            LiveControl()
        }
    }
}

/// The one rich element on the screen: everything around it stays quiet.
private struct ProcessorCard: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let sys = monitor.system
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Processor load", trailing: tr("{1} · all cores combined", windowLabel))
            HStack(alignment: .firstTextBaseline, spacing: 20) {
                Text(Fmt.percent(sys.cpuTotal * 100))
                    .font(.system(size: 48, weight: .regular)).monospacedDigit().tracking(-1)
                Spacer()
                reading("User", sys.cpuUser)
                reading("System", sys.cpuSystem, swatch: Theme.bar)
            }
            StripRecorder(total: zip(monitor.userHistory, monitor.systemHistory).map(+),
                          system: monitor.systemHistory, tick: monitor.tick)
                .frame(height: 232)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private var windowLabel: String {
        let secs = Int(Double(Monitor.historyLength) * monitor.interval)
        return secs >= 60 ? tr("Last {1} min", secs / 60) : tr("Last {1}s", secs)
    }

    private func reading(_ label: String, _ v: Double, swatch: Color? = nil) -> some View {
        HStack(spacing: 8) {
            if let swatch { Rectangle().fill(swatch).frame(width: 12, height: 2) }
            Text(tr(label)).foregroundStyle(Theme.text2)
            Text(Fmt.percent(v * 100)).monospacedDigit()
        }
        .font(.system(size: 13))
    }
}

private struct MemoryCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Memory", trailing: tr("{1} of {2}", Fmt.bytes(sys.memUsed), Fmt.bytes(sys.memTotal)))
            Text(Fmt.percent(sys.memFraction * 100)).font(.system(size: 28)).monospacedDigit()
            MemoryBar(sys: sys)
        }
        .card()
    }
}

private struct FactsCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title: "This Mac").padding(.bottom, 8)
            fact("Chip", sys.chip.isEmpty ? "—" : sys.chip)
            fact("Cores", sys.pCores > 0
                 ? tr("{1} performance · {2} efficiency", sys.pCores, sys.eCores)
                 : "\(sys.cores.count)")
            fact("Up for", Fmt.duration(sys.uptime))
            fact("Load average", sys.load.map { String(format: "%.2f", $0) }.joined(separator: "  "))
            fact("Swap used", Fmt.bytes(sys.swapUsed))
            HStack {
                Text(tr("Temperature")).font(.system(size: 13)).foregroundStyle(Theme.text2)
                Spacer()
                Circle().fill(thermalColor).frame(width: 8, height: 8)
                Text(thermalLabel).font(.system(size: 13, weight: .medium))
            }
            .frame(minHeight: 40, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tr(label)).font(.system(size: 13)).foregroundStyle(Theme.text2)
            Spacer(minLength: 10)
            Text(value).font(.system(size: 13, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        .frame(minHeight: 40, maxHeight: .infinity)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private var thermalLabel: String {
        switch sys.thermal {
        case .nominal: tr("Normal")
        case .fair: tr("Warm")
        case .serious: tr("Hot — slowing down")
        case .critical: tr("Very hot")
        @unknown default: "—"
        }
    }

    private var thermalColor: Color {
        switch sys.thermal {
        case .nominal: Theme.good
        case .fair: Theme.warn
        default: Theme.bad
        }
    }
}

private struct NetworkCard: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let s = monitor.system
        let peak = max((monitor.netInHistory + monitor.netOutHistory).max() ?? 0, 50_000)
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Network", trailing: "Wi-Fi & Ethernet")
            HStack(spacing: 16) {
                rate("Download", s.netIn, Theme.ink)
                rate("Upload", s.netOut, Theme.bar)
            }
            ZStack {
                Sparkline(values: monitor.netOutHistory, maxValue: peak, color: Theme.bar, filled: false)
                Sparkline(values: monitor.netInHistory, maxValue: peak)
            }
            .frame(height: 32)
        }
        .card()
    }

    private func rate(_ label: String, _ v: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Rectangle().fill(color).frame(width: 12, height: 2)
                Text(tr(label)).font(.system(size: 12)).foregroundStyle(Theme.text2)
            }
            Text(Fmt.rate(v)).font(.system(size: 20)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TopConsumersCard: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        let top = monitor.top(by: state.topMetric, limit: 9)
        let maxMem = Double(top.first?.memory ?? 1)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                CardTitle(title: "Busiest right now")
                Segmented(options: TopMetric.allCases.map { .init(value: $0, title: tr($0.rawValue)) },
                          selection: $state.topMetric)
            }
            VStack(spacing: 0) {
                ForEach(top) { p in
                    TopRow(p: p,
                           value: state.topMetric == .cpu ? Fmt.percent(p.cpu) : Fmt.bytes(p.memory),
                           fraction: state.topMetric == .cpu ? p.cpu / 100 : Double(p.memory) / max(maxMem, 1))
                }
            }
            .padding(.horizontal, -8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

private struct TopRow: View {
    let p: ProcInfo
    let value: String
    let fraction: Double
    @Environment(AppState.self) private var state
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            ProcessIcon(p, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(p.isRegularApp ? tr("App") : p.user).font(.system(size: 12)).foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 10)
            MiniBar(value: fraction, color: Theme.load(fraction), width: 120)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .frame(width: 70, alignment: .trailing)
            Button(tr("Quit")) { state.quit(p, force: false) }
                .buttonStyle(.control(.secondary, compact: true))
                .opacity(hover ? 1 : 0.75)
        }
        .padding(.horizontal, 8)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.text.opacity(hover ? 0.04 : 0)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { state.reveal(pid: p.pid) }
        .help(tr("Show {1} in Processes", p.name))
    }
}

private struct CoresCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Cores", trailing: tr("{1} cores", sys.cores.count))
            GeometryReader { g in
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(sys.cores.enumerated()), id: \.offset) { _, v in
                        Rectangle()
                            .fill(Theme.track)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(Theme.load(v)).frame(height: g.size.height * min(max(v, 0.03), 1))
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                }
            }
            .frame(minHeight: 56)
            Text(tr("Each bar is one core. Short bursts are normal; bars pinned at the top mean something is busy."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
    }
}
