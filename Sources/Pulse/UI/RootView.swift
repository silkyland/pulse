import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var state
    @Environment(Monitor.self) private var monitor

    private var showInspector: Bool { state.inspector != nil && state.module != .overview }

    var body: some View {
        ZStack {
            Theme.page
            AmbientBackdrop(module: state.module).accessibilityHidden(true)

            HStack(spacing: 0) {
                Sidebar().frame(width: 240)

                Group {
                    switch state.module {
                    case .overview: OverviewView()
                    case .processes: ProcessesView()
                    case .applications: ApplicationsView()
                    case .memory: MemoryView()
                    case .network: NetworkView()
                    }
                }
                .id(state.module)
                .transition(.opacity.combined(with: .offset(y: 8)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if showInspector {
                    InspectorPanel()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }

            ToastOverlay()
            ConfirmOverlay()
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .tint(Theme.ink)
        .foregroundStyle(Theme.text)
        .onChange(of: wantsNetwork, initial: true) { _, on in monitor.wantsNetwork = on }
    }

    private var wantsNetwork: Bool { state.module == .network || state.inspector != nil }
}

struct Sidebar: View {
    @Environment(AppState.self) private var state
    @Environment(Monitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                AppLogo()
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Pulse")).font(.system(size: 16, weight: .medium))
                    Text(monitor.system.chip.isEmpty ? tr("Process Manager") : monitor.system.chip)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text3)
                        .lineLimit(1)
                }
            }
            .padding(.top, 52)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)

            ForEach(Module.allCases) { m in
                SidebarItem(module: m, selected: state.module == m, badge: badge(for: m)) {
                    state.go(m)
                }
            }

            Spacer()

            LanguageSwitch().padding(.horizontal, 12).padding(.bottom, 16)
            SidebarMeters().padding(.horizontal, 20).padding(.bottom, 20)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.sidebar)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.hairline).frame(width: 1)
        }
    }

    private func badge(for m: Module) -> String? {
        switch m {
        case .processes: monitor.processes.isEmpty ? nil : "\(monitor.processes.count)"
        case .applications:
            monitor.groups.isEmpty ? nil : "\(monitor.groups.filter(\.isRegular).count)"
        case .network:
            monitor.netReady ? "\(monitor.netProcs.filter { !$0.peers.isEmpty }.count)" : nil
        default: nil
        }
    }
}

private struct SidebarItem: View {
    let module: Module
    let selected: Bool
    let badge: String?
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: module.symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(selected ? Theme.text : Theme.text3)
                    .frame(width: 20)
                Text(module.title)
                    .font(.system(size: 14, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? Theme.text : Theme.text2)
                Spacer()
                if let badge {
                    Text(badge).font(.system(size: 12)).monospacedDigit().foregroundStyle(Theme.text3)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 36)
            .background {
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .fill(selected ? Theme.raised : Theme.text.opacity(hover ? 0.04 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .padding(.horizontal, 12)
        .onHover { hover = $0 }
        .animation(Theme.ease, value: hover)
    }
}

private struct SidebarMeters: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let s = monitor.system
        VStack(alignment: .leading, spacing: 12) {
            meter("CPU", value: s.cpuTotal, text: Fmt.percent(s.cpuTotal * 100), color: Theme.ink)
            meter("Memory", value: s.memFraction, text: Fmt.bytes(s.memUsed), color: Theme.bar)
            HStack(spacing: 4) {
                Image(systemName: "arrow.down").foregroundStyle(Theme.text3)
                Text(Fmt.rate(s.netIn))
                Spacer()
                Image(systemName: "arrow.up").foregroundStyle(Theme.text3)
                Text(Fmt.rate(s.netOut))
            }
            .font(.system(size: 12))
            .monospacedDigit()
            .foregroundStyle(Theme.text2)
        }
    }

    private func meter(_ label: String, value: Double, text: String, color: Color) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(tr(label)).foregroundStyle(Theme.text2)
                Spacer()
                Text(text).monospacedDigit()
            }
            .font(.system(size: 12))
            MiniBar(value: value, color: color)
        }
    }
}

// MARK: Overlays

struct ToastOverlay: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack {
            Spacer()
            if let t = state.toast {
                HStack(spacing: 10) {
                    Image(systemName: t.symbol)
                        .font(.system(size: 14))
                        .foregroundStyle(color(t.tone))
                    Text(t.text).font(.system(size: 13, weight: .medium))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .surface(Theme.raised, radius: 10)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
                .padding(.bottom, 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(t.id)
            }
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }

    private func color(_ tone: Toast.Tone) -> Color {
        switch tone {
        case .success: Theme.good
        case .error: Theme.bad
        case .info: Theme.warn
        }
    }
}

struct ConfirmOverlay: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ZStack {
            if let req = state.confirm {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture { dismiss() }
                    .transition(.opacity)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Image(systemName: req.symbol)
                            .font(.system(size: 16))
                            .foregroundStyle(req.destructive ? Theme.bad : Theme.text2)
                        Text(req.title).font(.system(size: 16, weight: .medium))
                    }
                    Text(req.message)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Spacer()
                        Button(tr("Cancel")) { dismiss() }
                            .buttonStyle(.control(.secondary))
                            .keyboardShortcut(.cancelAction)
                        Button(req.confirmTitle) {
                            let action = req.action
                            dismiss()
                            action()
                        }
                        .buttonStyle(.control(req.destructive ? .destructiveFilled : .primary))
                        .keyboardShortcut(.defaultAction)
                    }
                    .padding(.top, 16)
                }
                .padding(24)
                .frame(width: 420)
                .surface(radius: 16)
                .shadow(color: .black.opacity(0.4), radius: 24, y: 8)
                .transition(.opacity.combined(with: .offset(y: 8)))
                .id(req.id)
            }
        }
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.2)) { state.confirm = nil }
    }
}

/// Text changes instantly because every label reads Localizer.shared.lang, which is observable.
private struct LanguageSwitch: View {
    @Bindable private var loc = Localizer.shared

    var body: some View {
        Segmented(options: AppLanguage.allCases.map { .init(value: $0, title: $0.label) },
                  selection: $loc.lang, stretch: true)
            .help(tr("Language"))
    }
}
