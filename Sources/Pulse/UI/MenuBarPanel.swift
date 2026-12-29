import SwiftUI

struct MenuBarLabel: View {
    let monitor: Monitor
    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: PulseMark.menuBarImage)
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
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                AppLogo()
                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("Pulse")).font(.system(size: 15, weight: .medium))
                    Text(health.title).font(.system(size: 12)).foregroundStyle(health.level.color).lineLimit(1)
                }
                Spacer()
            }

            VStack(spacing: 12) {
                meter("CPU", s.cpuTotal, Theme.ink)
                meter("Memory", s.memFraction, Theme.bar)
                HStack(spacing: 16) {
                    net("arrow.down", s.netIn)
                    net("arrow.up", s.netOut)
                    Spacer()
                }
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            Text(tr("Busiest right now")).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
            VStack(spacing: 8) {
                ForEach(monitor.top(by: .cpu, limit: 5)) { p in
                    HStack(spacing: 10) {
                        ProcessIcon(p, size: 20)
                        Text(p.name).font(.system(size: 13)).lineLimit(1)
                        Spacer()
                        Text(Fmt.percent(p.cpu)).font(.system(size: 12, weight: .medium)).monospacedDigit()
                    }
                }
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            HStack {
                Button(tr("Open Pulse")) {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                .buttonStyle(.control(.primary, compact: true))
                Spacer()
                Button(tr("Quit Pulse")) { NSApp.terminate(nil) }
                    .buttonStyle(.control(.secondary, compact: true))
            }
        }
        .padding(16)
        .frame(width: 320)
        .background(Theme.page)
        .foregroundStyle(Theme.text)
        .preferredColorScheme(.dark)
    }

    private func meter(_ label: String, _ v: Double, _ color: Color) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(tr(label)).foregroundStyle(Theme.text2)
                Spacer()
                Text(Fmt.percent(v * 100)).monospacedDigit()
            }
            .font(.system(size: 13))
            MiniBar(value: v, color: color)
        }
    }

    private func net(_ symbol: String, _ rate: Double) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(Theme.text3)
            Text(Fmt.rate(rate)).monospacedDigit()
        }
        .font(.system(size: 12))
    }
}
