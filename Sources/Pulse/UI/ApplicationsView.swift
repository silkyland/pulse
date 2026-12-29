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

            HStack(spacing: 12) {
                Segmented(options: AppFilter.allCases.map { f in
                    .init(value: f, title: tr(f.rawValue), count: monitor.groups.filter { matches($0, f) }.count)
                }, selection: $state.appFilter)
                Spacer()
                Text(tr("Sort by")).font(.system(size: 12)).foregroundStyle(Theme.text3)
                Segmented(options: AppSort.allCases.map { .init(value: $0, title: tr($0.rawValue)) },
                          selection: $state.appSort)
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
        .padding(.horizontal, 32)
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                ProcessIcon(group: group, size: 40)
                Spacer()
                if !group.isRegular { Badge(text: "Background") }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.system(size: 15, weight: .medium)).lineLimit(1)
                Text(group.count == 1 ? tr("1 process") : tr("{1} processes", group.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text3)
            }
            HStack(spacing: 24) {
                stat("CPU", Fmt.percent(group.cpu))
                stat("Memory", Fmt.bytes(group.memory))
            }
            MiniBar(value: Double(group.memory) / Double(max(maxMemory, 1)))
            HStack(spacing: 8) {
                Button(group.isRegular ? tr("Quit") : tr("Stop")) { state.quitGroup(group, force: false) }
                    .buttonStyle(.control(.secondary, compact: true))
                if hover {
                    Button(tr("Force Quit")) { state.quitGroup(group, force: true) }
                        .buttonStyle(.control(.destructive, compact: true))
                        .transition(.opacity)
                }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 20)
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(selected ? Theme.ink : Theme.text.opacity(hover ? 0.1 : 0))
        }
        .animation(Theme.ease, value: hover)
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
            Text(tr(label)).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
            Text(value).font(.system(size: 14, weight: .medium)).monospacedDigit()
        }
    }
}
