import Foundation

/// One running process, as the user sees it.
struct ProcInfo: Identifiable, Sendable, Equatable {
    let pid: Int32
    var id: Int32 { pid }
    let ppid: Int32
    let uid: UInt32
    let user: String
    let name: String
    let path: String?
    /// Outermost .app bundle this process lives in (helpers are grouped with their app).
    let appPath: String?
    let bundleID: String?
    let isRegularApp: Bool
    /// Percent of one core, like Activity Monitor (can exceed 100).
    let cpu: Double
    /// Bytes. Physical footprint when macOS lets us read it, resident size otherwise.
    let memory: UInt64
    let memoryIsFootprint: Bool
    let threads: Int?
    let state: String
    let startDate: Date?
    let diskReadTotal: UInt64?
    let diskWriteTotal: UInt64?
    let diskReadRate: Double?
    let diskWriteRate: Double?
    /// Watts, from the kernel's per-process energy counter.
    let power: Double?
    /// True when macOS only lets us see the basics (process owned by root or another user).
    let restricted: Bool

    var isSuspended: Bool { state.hasPrefix("T") }
    var isZombie: Bool { state.hasPrefix("Z") }
}

/// Every process that belongs to one .app bundle, rolled up.
struct AppGroup: Identifiable, Sendable, Equatable {
    let id: String          // bundle path
    let name: String
    let bundleID: String?
    let pids: [Int32]
    let cpu: Double
    let memory: UInt64
    let mainPID: Int32
    let isRegular: Bool
    let restricted: Bool
    var count: Int { pids.count }
}

struct AppMeta: Sendable {
    let name: String
    let bundleID: String?
    let bundlePath: String?
    let regular: Bool
}

enum Pressure: Int, Sendable {
    case normal = 1, warning = 2, critical = 4
}

struct SystemSnapshot: Sendable {
    var cpuUser = 0.0
    var cpuSystem = 0.0
    var cpuTotal: Double { cpuUser + cpuSystem }
    var cores: [Double] = []
    var pCores = 0
    var eCores = 0
    var chip = ""
    var model = ""

    var memTotal: UInt64 = 0
    var memApp: UInt64 = 0
    var memWired: UInt64 = 0
    var memCompressed: UInt64 = 0
    var memCached: UInt64 = 0
    var memUsed: UInt64 { memApp + memWired + memCompressed }
    var memFree: UInt64 {
        let taken = memUsed + memCached
        return memTotal > taken ? memTotal - taken : 0
    }
    var memFraction: Double { memTotal == 0 ? 0 : Double(memUsed) / Double(memTotal) }

    var pressure: Pressure = .normal
    var swapUsed: UInt64 = 0
    var swapTotal: UInt64 = 0
    var netIn = 0.0
    var netOut = 0.0
    var netTotalIn: UInt64 = 0
    var netTotalOut: UInt64 = 0
    var load: [Double] = [0, 0, 0]
    var uptime: TimeInterval = 0
    var thermal: ProcessInfo.ThermalState = .nominal
    var processCount = 0
}
