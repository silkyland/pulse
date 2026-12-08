import SwiftUI
import AppKit

struct CPUPoint: Identifiable {
    let id: Int
    let user: Double
    let system: Double
}

/// The live store. Samples on a background task, publishes on the main actor.
@MainActor @Observable
final class Monitor {
    static let historyLength = 60

    private(set) var processes: [ProcInfo] = []
    private(set) var byPID: [Int32: ProcInfo] = [:]
    private(set) var groups: [AppGroup] = []
    private(set) var system = SystemSnapshot()
    private(set) var userHistory = Array(repeating: 0.0, count: historyLength)
    private(set) var systemHistory = Array(repeating: 0.0, count: historyLength)
    private(set) var memHistory = Array(repeating: 0.0, count: historyLength)
    private(set) var netInHistory = Array(repeating: 0.0, count: historyLength)
    private(set) var netOutHistory = Array(repeating: 0.0, count: historyLength)
    private(set) var pidCPU: [Int32: [Double]] = [:]
    private(set) var netProcs: [NetProc] = []
    private(set) var netByPID: [Int32: NetProc] = [:]
    private(set) var netReady = false
    /// Network detail costs a nettop run per reading, so it is only collected while shown.
    var wantsNetwork = false {
        didSet { if wantsNetwork && !oldValue { refreshSoon() } }
    }
    private(set) var tick = 0

    var isPaused = false
    var interval: Double = 2

    @ObservationIgnored private let procSampler = ProcessSampler()
    @ObservationIgnored private let sysSampler = SystemSampler()
    @ObservationIgnored private let netSampler = NetworkSampler()
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var sampling = false

    var cpuPoints: [CPUPoint] {
        zip(userHistory, systemHistory).enumerated().map { CPUPoint(id: $0.offset, user: $0.element.0, system: $0.element.1) }
    }

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            await self?.sampleNow()
            try? await Task.sleep(for: .milliseconds(700))
            while !Task.isCancelled {
                guard let self else { return }
                if !self.isPaused { await self.sampleNow() }
                try? await Task.sleep(for: .seconds(self.interval))
            }
        }
    }

    func refreshSoon() {
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            await sampleNow()
        }
    }

    func sampleNow() async {
        guard !sampling else { return }
        sampling = true
        defer { sampling = false }
        let apps = Self.runningApps()
        let ps = procSampler, ss = sysSampler, ns = netSampler
        let withNet = wantsNetwork
        async let netResult: [NetProc]? = withNet
            ? Task.detached(priority: .utility) { ns.sample() }.value
            : nil
        let snap = await Task.detached(priority: .utility) { () -> ([ProcInfo], [AppGroup], SystemSnapshot) in
            let (p, g) = ps.sample(apps: apps)
            return (p, g, ss.sample())
        }.value
        let net = await netResult
        apply(snap.0, snap.1, snap.2)
        if let net {
            netProcs = net
            netByPID = Dictionary(net.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
            netReady = true
        }
    }

    func top(by metric: TopMetric, limit: Int) -> [ProcInfo] {
        switch metric {
        case .cpu: Array(processes.sorted { $0.cpu > $1.cpu }.prefix(limit))
        case .memory: Array(processes.sorted { $0.memory > $1.memory }.prefix(limit))
        }
    }

    func group(_ id: String) -> AppGroup? { groups.first { $0.id == id } }

    private func apply(_ procs: [ProcInfo], _ groups: [AppGroup], _ snapshot: SystemSnapshot) {
        var sys = snapshot
        sys.processCount = procs.count
        processes = procs
        byPID = Dictionary(procs.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        self.groups = groups
        system = sys

        Self.push(&userHistory, sys.cpuUser)
        Self.push(&systemHistory, sys.cpuSystem)
        Self.push(&memHistory, sys.memFraction)
        Self.push(&netInHistory, sys.netIn)
        Self.push(&netOutHistory, sys.netOut)

        var next: [Int32: [Double]] = [:]
        next.reserveCapacity(procs.count)
        for p in procs {
            var h = pidCPU[p.pid] ?? []
            h.append(p.cpu)
            if h.count > Self.historyLength { h.removeFirst(h.count - Self.historyLength) }
            next[p.pid] = h
        }
        pidCPU = next
        tick &+= 1
    }

    private static func push(_ a: inout [Double], _ v: Double) {
        a.append(v)
        if a.count > historyLength { a.removeFirst(a.count - historyLength) }
    }

    private static func runningApps() -> [Int32: AppMeta] {
        var d: [Int32: AppMeta] = [:]
        for a in NSWorkspace.shared.runningApplications {
            let path = a.bundleURL?.path
            d[a.processIdentifier] = AppMeta(
                name: a.localizedName ?? "",
                bundleID: a.bundleIdentifier,
                bundlePath: (path?.hasSuffix(".app") ?? false) ? path : nil,
                regular: a.activationPolicy == .regular
            )
        }
        return d
    }
}
