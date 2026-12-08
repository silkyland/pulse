import SwiftUI

struct ApplicationsView: View {
    @Environment(Monitor.self) private var monitor
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        let groups = visible()
        let maxMem = groups.map(\.memory).max() ?? 1
        let selectedID: String? = { if case .group(let id) = state.inspector { return id }; return nil }()

        VStack(alignment: .leading, spacing: 16) {
            ScreenHeader(title: "Applications",
                         subtitle: tr("{1} apps · helper processes are counted with the app they belong to", groups.count))

            HStack(spacing: 8) {
                ForEach(AppFilter.allCases) { f in
                    Chip(title: f.rawValue, count: monitor.groups.filter { matches($0, f) }.count,
                         selected: state.appFilter == f, accent: Module.applications.accent) {
                        state.appFilter = f
                    }
                }
                Spacer()
                Text(tr("Sort by")).font(.system(size: 12)).foregroundStyle(Theme.text3)
                Picker("", selection: $state.appSort) {
                    ForEach(AppSort.allCases) { Text(tr($0.rawValue)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 214, maximum: 320), spacing: 16)], spacing: 16) {
                    ForEach(groups) { g in
                        AppCard(group: g, maxMemory: maxMem, selected: selectedID == g.id)
                    }
                }
                .padding(.vertical, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 28)
        .padding(.top, 40)
    }

    private func matches(_ g: AppGroup, _ f: AppFilter) -> Bool {
        switch f {
        case .open: g.isRegular
        case .background: !g.isRegular
        case .all: true
        }
    }

    private func visible() -> [AppGroup] {
        let list = monitor.groups.filter { matches($0, state.appFilter) }
        switch state.appSort {
        case .memory: return list.sorted { $0.memory > $1.memory }
        case .cpu: return list.sorted { $0.cpu == $1.cpu ? $0.memory > $1.memory : $0.cpu > $1.cpu }
        case .name: return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }
}

private struct AppCard: View {
    let group: AppGroup
    let maxMemory: UInt64
    let selected: Bool
    @Environment(AppState.self) private var state
    @State private var hover = false

    var body: some View {
        let accent = Module.applications.accent
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top) {
                ProcessIcon(group: group, size: 54)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                Spacer()
                if !group.isRegular { Badge(text: "Background") }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(Theme.rounded(15.5, .semibold)).lineLimit(1)
                Text(group.count == 1 ? tr("1 process") : tr("{1} processes", group.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text3)
            }
            HStack(spacing: 18) {
                stat("CPU", Fmt.percent(group.cpu))
                stat("Memory", Fmt.bytes(group.memory))
            }
            MiniBar(value: Double(group.memory) / Double(max(maxMemory, 1)), colors: accent, height: 5)
            HStack(spacing: 8) {
                Button(group.isRegular ? tr("Quit") : tr("Stop")) { state.quitGroup(group, force: false) }
                    .buttonStyle(.pill(.secondary, compact: true))
                if hover {
                    Button(tr("Force Quit")) { state.quitGroup(group, force: true) }
                        .buttonStyle(.pill(.destructive, compact: true))
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 18)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(LinearGradient(colors: accent, startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: selected ? 1.5 : 0)
        }
        .scaleEffect(hover ? 1.015 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hover)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { state.selectGroup(group.id) }
        .contextMenu {
            Button(tr("Quit {1}", group.name)) { state.quitGroup(group, force: false) }
            Button(tr("Force Quit {1}…", group.name)) { state.quitGroup(group, force: true) }
            Divider()
            Button(tr("Reveal in Finder")) { ProcessControl.reveal(group.id) }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tr(label).uppercased()).font(.system(size: 9.5, weight: .bold)).tracking(Theme.track(0.8)).foregroundStyle(Theme.text3)
            Text(value).font(Theme.rounded(14, .semibold)).monospacedDigit()
        }
    }
}
