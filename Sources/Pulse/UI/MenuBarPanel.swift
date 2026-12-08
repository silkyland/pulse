import SwiftUI

struct MenuBarLabel: View {
    let monitor: Monitor
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "waveform.path.ecg")
            Text(Fmt.percent(monitor.system.cpuTotal * 100)).monospacedDigit()
        }
    }
}

struct MenuBarPanel: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let s = monitor.system
        let health = Health.evaluate(monitor)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                AppLogo(size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("Pulse")).font(Theme.rounded(15, .bold))
                    Text(health.title).font(.system(size: 11)).foregroundStyle(health.level.color).lineLimit(1)
                }
                Spacer()
            }

            HStack(spacing: 14) {
                ring(s.cpuTotal, Module.overview.accent, Fmt.percent(s.cpuTotal * 100), "CPU")
                ring(s.memFraction, Module.processes.accent, Fmt.percent(s.memFraction * 100), "Memory")
                VStack(alignment: .leading, spacing: 8) {
                    net("arrow.down", s.netIn, Color(hex: 0x45E3FF))
                    net("arrow.up", s.netOut, Color(hex: 0xFF6FD8))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            Text(tr("BUSIEST")).font(.system(size: 10, weight: .bold)).tracking(Theme.track(1)).foregroundStyle(Theme.text3)
            VStack(spacing: 6) {
                ForEach(monitor.top(by: .cpu, limit: 5)) { p in
                    HStack(spacing: 10) {
                        ProcessIcon(p, size: 20)
                        Text(p.name).font(.system(size: 12.5)).lineLimit(1)
                        Spacer()
                        Text(Fmt.percent(p.cpu)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    }
                }
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            HStack {
                Button(tr("Open Pulse")) {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                .buttonStyle(.pill(.primary(Module.overview.accent), compact: true))
                Spacer()
                Button(tr("Quit Pulse")) { NSApp.terminate(nil) }
                    .buttonStyle(.pill(.secondary, compact: true))
            }
        }
        .padding(16)
        .frame(width: 310)
        .background(ModuleBackground(module: .overview))
        .preferredColorScheme(.dark)
    }

    private func ring(_ v: Double, _ colors: [Color], _ text: String, _ label: String) -> some View {
        VStack(spacing: 5) {
            RingGauge(value: v, colors: colors + [colors[0]], lineWidth: 6) {
                Text(text).font(Theme.rounded(12, .bold)).monospacedDigit()
            }
            .frame(width: 62, height: 62)
            Text(tr(label)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.text2)
        }
    }

    private func net(_ symbol: String, _ rate: Double, _ c: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(c)
            Text(Fmt.rate(rate)).font(.system(size: 12, weight: .medium)).monospacedDigit()
        }
    }
}
