import SwiftUI
import Charts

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

    var body: some View {
        let sys = monitor.system
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HealthHeader(health: Health.evaluate(monitor))

                HStack(spacing: 20) {
                    GaugesCard(sys: sys).frame(maxWidth: .infinity, maxHeight: .infinity)
                    FactsCard(sys: sys).frame(width: 310).frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 20) {
                    CPUHistoryCard().frame(maxWidth: .infinity, maxHeight: .infinity)
                    NetworkCard().frame(width: 310).frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 20) {
                    TopConsumersCard().frame(maxWidth: .infinity, maxHeight: .infinity)
                    CoresCard(sys: sys).frame(width: 310).frame(maxHeight: .infinity)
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
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: health.level.symbol)
                    Text(health.level.label.uppercased()).tracking(Theme.track(1))
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(health.level.color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(health.level.color.opacity(0.14)))

                Text(health.title)
                    .font(Theme.rounded(32, .bold))
                    .contentTransition(.interpolate)
                Text(health.detail)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.text2)
                    .contentTransition(.numericText())
            }
            .animation(.easeInOut(duration: 0.4), value: health.title)
            Spacer()
            LiveControl()
        }
    }
}

private struct GaugesCard: View {
    let sys: SystemSnapshot

    var body: some View {
        HStack(spacing: 0) {
            gauge(value: sys.cpuTotal,
                  colors: [Color(hex: 0xFF6FD8), Color(hex: 0x8F5BFF), Color(hex: 0xFF6FD8)],
                  label: "Processor",
                  primary: Fmt.percent(sys.cpuTotal * 100),
                  detail: tr("User {1} · System {2}", Fmt.percent(sys.cpuUser * 100), Fmt.percent(sys.cpuSystem * 100)))
            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 170)
            gauge(value: sys.memFraction,
                  colors: [Color(hex: 0x45E3FF), Color(hex: 0x3B7BFF), Color(hex: 0x45E3FF)],
                  label: "Memory",
                  primary: Fmt.percent(sys.memFraction * 100),
                  detail: tr("{1} of {2}", Fmt.bytes(sys.memUsed), Fmt.bytes(sys.memTotal)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(padding: 26)
    }

    private func gauge(value: Double, colors: [Color], label: String, primary: String, detail: String) -> some View {
        VStack(spacing: 16) {
            RingGauge(value: value, colors: colors, lineWidth: 17) {
                VStack(spacing: 2) {
                    Text(primary)
                        .font(Theme.rounded(36, .bold))
                        .monospacedDigit()
                    Text(tr(label).uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(Theme.track(1.4))
                        .foregroundStyle(Theme.text3)
                }
            }
            .frame(width: 176, height: 176)
            Text(detail)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text2)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct FactsCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title: "This Mac", symbol: "laptopcomputer")
                .padding(.bottom, 10)
            fact("Chip", sys.chip.isEmpty ? "—" : sys.chip)
            fact("Cores", sys.pCores > 0
                 ? tr("{1} performance · {2} efficiency", sys.pCores, sys.eCores)
                 : "\(sys.cores.count)")
            fact("Up for", Fmt.duration(sys.uptime))
            fact("Load average", sys.load.map { String(format: "%.2f", $0) }.joined(separator: "  "))
            fact("Swap used", Fmt.bytes(sys.swapUsed))
            HStack {
                Text(tr("Temperature")).font(.system(size: 12.5)).foregroundStyle(Theme.text2)
                Spacer()
                Circle().fill(thermalColor).frame(width: 7, height: 7)
                Text(thermalLabel).font(.system(size: 12.5, weight: .medium))
            }
            .padding(.vertical, 9)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 20)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tr(label)).font(.system(size: 12.5)).foregroundStyle(Theme.text2)
            Spacer(minLength: 10)
            Text(value).font(.system(size: 12.5, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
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

private struct CPUHistoryCard: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let sys = monitor.system
        let userGrad = LinearGradient(colors: [Color(hex: 0xFF6FD8).opacity(0.85), Color(hex: 0xFF6FD8).opacity(0.1)],
                                      startPoint: .top, endPoint: .bottom)
        let sysGrad = LinearGradient(colors: [Color(hex: 0x8F5BFF).opacity(0.95), Color(hex: 0x8F5BFF).opacity(0.2)],
                                     startPoint: .top, endPoint: .bottom)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardTitle(title: "Processor load", symbol: "waveform.path.ecg")
                legend(Color(hex: 0xFF6FD8), "User", sys.cpuUser)
                legend(Color(hex: 0x8F5BFF), "System", sys.cpuSystem)
            }
            Chart {
                ForEach(monitor.cpuPoints) { p in
                    AreaMark(x: .value("Time", p.id), y: .value("Load", p.system * 100))
                        .foregroundStyle(by: .value("Kind", "System"))
                        .interpolationMethod(.monotone)
                    AreaMark(x: .value("Time", p.id), y: .value("Load", p.user * 100))
                        .foregroundStyle(by: .value("Kind", "User"))
                        .interpolationMethod(.monotone)
                }
            }
            .chartForegroundStyleScale(["System": sysGrad, "User": userGrad])
            .chartLegend(.hidden)
            .chartXScale(domain: 0...(Monitor.historyLength - 1))
            .chartXAxis(.hidden)
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, 50, 100]) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4]))
                        .foregroundStyle(Color.white.opacity(0.14))
                    AxisValueLabel {
                        if let n = v.as(Int.self) { Text("\(n)%").foregroundStyle(Theme.text3) }
                    }
                }
            }
            .frame(height: 150)
            Text(tr("{1} · all cores combined", windowLabel))
                .font(.system(size: 11))
                .foregroundStyle(Theme.text3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private var windowLabel: String {
        let secs = Int(Double(Monitor.historyLength) * monitor.interval)
        return secs >= 60 ? tr("Last {1} min", secs / 60) : tr("Last {1}s", secs)
    }

    private func legend(_ c: Color, _ label: String, _ v: Double) -> some View {
        HStack(spacing: 5) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text(tr(label)).foregroundStyle(Theme.text2)
            Text(Fmt.percent(v * 100)).monospacedDigit()
        }
        .font(.system(size: 11.5, weight: .medium))
        .padding(.leading, 10)
    }
}

private struct NetworkCard: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let s = monitor.system
        let peak = max((monitor.netInHistory + monitor.netOutHistory).max() ?? 0, 50_000)
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Network", symbol: "arrow.up.arrow.down", trailing: "Wi-Fi & Ethernet")
            row("Download", symbol: "arrow.down", rate: s.netIn, history: monitor.netInHistory, peak: peak,
                colors: [Color(hex: 0x45E3FF), Color(hex: 0x3B7BFF)])
            row("Upload", symbol: "arrow.up", rate: s.netOut, history: monitor.netOutHistory, peak: peak,
                colors: [Color(hex: 0xFF6FD8), Color(hex: 0x8F5BFF)])
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func row(_ label: String, symbol: String, rate: Double, history: [Double], peak: Double, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(colors[0])
                Text(tr(label)).font(.system(size: 12.5)).foregroundStyle(Theme.text2)
                Spacer()
                Text(Fmt.rate(rate)).font(Theme.rounded(17, .semibold)).monospacedDigit()
            }
            Sparkline(values: history, maxValue: peak, colors: colors).frame(height: 40)
        }
    }
}

private struct TopConsumersCard: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        let top = monitor.top(by: state.topMetric, limit: 6)
        let maxMem = Double(top.first?.memory ?? 1)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CardTitle(title: "Busiest right now", symbol: "flame.fill")
                Picker("", selection: $state.topMetric) {
                    ForEach(TopMetric.allCases) { Text(tr($0.rawValue)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }
            VStack(spacing: 2) {
                ForEach(top) { p in
                    TopRow(p: p,
                           value: state.topMetric == .cpu ? Fmt.percent(p.cpu) : Fmt.bytes(p.memory),
                           fraction: state.topMetric == .cpu ? p.cpu / 100 : Double(p.memory) / max(maxMem, 1))
                }
            }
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
            ProcessIcon(p, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.name).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                Text(p.isRegularApp ? tr("App") : p.user).font(.system(size: 11)).foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 10)
            MiniBar(value: fraction, colors: Theme.load(fraction), width: 90, height: 5)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .frame(width: 70, alignment: .trailing)
            Button(tr("Quit")) { state.quit(p, force: false) }
                .buttonStyle(.pill(.secondary, compact: true))
                .opacity(hover ? 1 : 0.55)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { state.reveal(pid: p.pid) }
        .help(tr("Show {1} in Processes", p.name))
    }
}

private struct CoresCard: View {
    let sys: SystemSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(title: "Cores", symbol: "cpu", trailing: tr("{1} cores", sys.cores.count))
            HStack(alignment: .bottom, spacing: sys.cores.count > 16 ? 3 : 5) {
                ForEach(Array(sys.cores.enumerated()), id: \.offset) { _, v in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(LinearGradient(colors: Theme.load(v).reversed(), startPoint: .bottom, endPoint: .top))
                        .offset(y: 150 * (1 - max(v, 0.03)))
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 150)
            Text(tr("Each bar is one core. Short bursts are normal; bars pinned at the top mean something is busy."))
                .font(.system(size: 11))
                .foregroundStyle(Theme.text3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}
