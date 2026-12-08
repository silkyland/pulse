import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var state
    @Environment(Monitor.self) private var monitor

    private var showInspector: Bool { state.inspector != nil && state.module != .overview }

    var body: some View {
        ZStack {
            ModuleBackground(module: state.module, ambient: true)

            HStack(spacing: 0) {
                Sidebar().frame(width: 236)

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
                .transition(.opacity.combined(with: .offset(y: 6)))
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
        .tint(state.module.accent[0])
        .onChange(of: wantsNetwork, initial: true) { _, on in monitor.wantsNetwork = on }
    }

    private var wantsNetwork: Bool { state.module == .network || state.inspector != nil }
}

struct Sidebar: View {
    @Environment(AppState.self) private var state
    @Environment(Monitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 11) {
                AppLogo(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Pulse")).font(Theme.rounded(18, .bold))
                    Text(monitor.system.chip.isEmpty ? tr("Process Manager") : monitor.system.chip)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.text3)
                        .lineLimit(1)
                }
            }
            .padding(.top, 54)
            .padding(.horizontal, 20)
            .padding(.bottom, 26)

            ForEach(Module.allCases) { m in
                SidebarItem(module: m, selected: state.module == m, badge: badge(for: m)) {
                    state.go(m)
                }
            }

            Spacer()

            LanguageSwitch().padding(.horizontal, 12).padding(.bottom, 10)
            SidebarMeters().padding(.horizontal, 12).padding(.bottom, 16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.22))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1)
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
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: module.accent, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        Image(systemName: module.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 28, height: 28)
                    .shadow(color: module.accent[1].opacity(selected ? 0.7 : 0), radius: 8)
                Text(module.title)
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .white : Theme.text2)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(Theme.rounded(11, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text3)
                        .contentTransition(.numericText())
                }
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.12 : (hover ? 0.05 : 0)))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .padding(.horizontal, 12)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

private struct SidebarMeters: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let s = monitor.system
        VStack(alignment: .leading, spacing: 13) {
            meter("CPU", value: s.cpuTotal, text: Fmt.percent(s.cpuTotal * 100), colors: Module.overview.accent)
            meter("Memory", value: s.memFraction, text: Fmt.bytes(s.memUsed), colors: Module.processes.accent)
            HStack(spacing: 4) {
                Image(systemName: "arrow.down").foregroundStyle(Color(hex: 0x45E3FF))
                Text(Fmt.rate(s.netIn))
                Spacer()
                Image(systemName: "arrow.up").foregroundStyle(Color(hex: 0xFF6FD8))
                Text(Fmt.rate(s.netOut))
            }
            .font(.system(size: 10.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.text2)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.07)))
    }

    private func meter(_ label: String, value: Double, text: String, colors: [Color]) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(tr(label)).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text2)
                Spacer()
                Text(text).font(.system(size: 11, weight: .medium)).monospacedDigit()
            }
            MiniBar(value: value, colors: colors, height: 5)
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
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(color(t.tone))
                    Text(t.text).font(.system(size: 13, weight: .medium))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(Theme.panel.opacity(0.94)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12)))
                .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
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

                VStack(spacing: 16) {
                    Circle()
                        .fill(LinearGradient(colors: req.destructive
                                             ? [Color(hex: 0xFF8A65), Color(hex: 0xE0245E)]
                                             : state.module.accent,
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 58, height: 58)
                        .overlay {
                            Image(systemName: req.symbol)
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .shadow(color: (req.destructive ? Color(hex: 0xE0245E) : state.module.accent[1]).opacity(0.6), radius: 16)

                    Text(req.title)
                        .font(Theme.rounded(19, .bold))
                        .multilineTextAlignment(.center)
                    Text(req.message)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.text2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button(tr("Cancel")) { dismiss() }
                            .buttonStyle(.pill(.secondary))
                            .keyboardShortcut(.cancelAction)
                        Button(req.confirmTitle) {
                            let action = req.action
                            dismiss()
                            action()
                        }
                        .buttonStyle(.pill(req.destructive ? .destructiveFilled : .primary(state.module.accent)))
                        .keyboardShortcut(.defaultAction)
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 26)
                .frame(width: 400)
                .background {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Theme.panel.opacity(0.96))
                        .overlay {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)],
                                                             startPoint: .top, endPoint: .bottom))
                        }
                }
                .shadow(color: .black.opacity(0.55), radius: 40, y: 18)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
                .id(req.id)
            }
        }
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.2)) { state.confirm = nil }
    }
}

/// Two-segment EN | ไทย switch. Text changes instantly because every label reads
/// Localizer.shared.lang, which is observable.
private struct LanguageSwitch: View {
    @Bindable private var loc = Localizer.shared
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppLanguage.allCases) { l in
                let on = loc.lang == l
                Button { loc.lang = l } label: {
                    Text(l.label)
                        .font(.system(size: 11, weight: on ? .bold : .medium))
                        .foregroundStyle(on ? .white : Theme.text3)
                        .frame(maxWidth: .infinity).frame(height: 22)
                        .background {
                            if on {
                                Capsule().fill(.white.opacity(0.14))
                                    .matchedGeometryEffect(id: "lang", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(2)
        .background(Capsule().fill(.black.opacity(0.25)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.07)))
        .animation(.easeOut(duration: 0.2), value: loc.lang)
        .help(tr("Language"))
    }
}
