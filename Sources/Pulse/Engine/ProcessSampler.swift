import Foundation
import Darwin

/// Reads every process on the Mac. Runs on a background task; not thread-safe on its own,
/// the Monitor guarantees only one sample runs at a time.
final class ProcessSampler: @unchecked Sendable {
    private struct Prev {
        let cpuNs: UInt64
        let rich: Bool
        let wall: UInt64
        let diskR: UInt64
        let diskW: UInt64
        let energy: UInt64
    }

    private var prev: [Int32: Prev] = [:]
    private var identity: [Int32: String] = [:]   // pid -> start time, detects pid reuse
    private var paths: [Int32: String] = [:]
    private var starts: [Int32: Date] = [:]
    private var users: [UInt32: String] = [:]
    private var bundleNames: [String: String] = [:]
    private let numer: UInt64
    private let denom: UInt64
    private let dateFormatter: DateFormatter

    init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        numer = UInt64(tb.numer)
        denom = UInt64(max(tb.denom, 1))
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        dateFormatter = f
    }

    func sample(apps: [Int32: AppMeta]) -> ([ProcInfo], [AppGroup]) {
        let rows = PS.run()
        let now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        var result: [ProcInfo] = []
        result.reserveCapacity(rows.count)
        var nextPrev: [Int32: Prev] = [:]
        nextPrev.reserveCapacity(rows.count)

        for r in rows {
            if identity[r.pid] != r.lstart {
                identity[r.pid] = r.lstart
                paths[r.pid] = nil
                starts[r.pid] = dateFormatter.date(from: r.lstart)
                prev[r.pid] = nil
            }

            var path = paths[r.pid]
            if path == nil {
                path = Self.pidPath(r.pid) ?? (r.comm.hasPrefix("/") ? r.comm : nil)
                if let found = path { paths[r.pid] = found }
            }

            var cpuNs: UInt64
            var memory: UInt64
            var footprint = false
            var rich = false
            var threads: Int?
            var diskR: UInt64 = 0, diskW: UInt64 = 0, energy: UInt64 = 0

            if let ru = Self.rusage(r.pid) {
                rich = true
                cpuNs = (ru.ri_user_time &+ ru.ri_system_time) &* numer / denom
                memory = ru.ri_phys_footprint
                footprint = true
                diskR = ru.ri_diskio_bytesread
                diskW = ru.ri_diskio_byteswritten
                energy = ru.ri_energy_nj
                threads = Self.threadCount(r.pid)
            } else {
                cpuNs = UInt64(r.cpuSeconds * 1e9)
                memory = r.rssKB * 1024
            }

            var cpu = 0.0
            var rRate: Double?, wRate: Double?, power: Double?
            if let p = prev[r.pid], p.rich == rich, now > p.wall {
                let dt = Double(now - p.wall)
                cpu = cpuNs >= p.cpuNs ? Double(cpuNs - p.cpuNs) / dt * 100 : 0
                if rich {
                    rRate = diskR >= p.diskR ? Double(diskR - p.diskR) * 1e9 / dt : 0
                    wRate = diskW >= p.diskW ? Double(diskW - p.diskW) * 1e9 / dt : 0
                    power = energy >= p.energy ? Double(energy - p.energy) / dt : 0   // nJ/ns == W
                }
            }
            nextPrev[r.pid] = Prev(cpuNs: cpuNs, rich: rich, wall: now, diskR: diskR, diskW: diskW, energy: energy)

            let meta = apps[r.pid]
            let execName = path.map { ($0 as NSString).lastPathComponent } ?? (r.comm as NSString).lastPathComponent
            let metaName = meta?.name ?? ""
            let name = metaName.isEmpty ? execName : metaName
            let appPath = meta?.bundlePath ?? path.flatMap(Self.outerApp)

            result.append(ProcInfo(
                pid: r.pid, ppid: r.ppid, uid: r.uid,
                user: userName(r.uid),
                name: name,
                path: path,
                appPath: appPath,
                bundleID: meta?.bundleID,
                isRegularApp: meta?.regular ?? false,
                cpu: cpu,
                memory: memory,
                memoryIsFootprint: footprint,
                threads: threads,
                state: r.state,
                startDate: starts[r.pid],
                diskReadTotal: rich ? diskR : nil,
                diskWriteTotal: rich ? diskW : nil,
                diskReadRate: rRate,
                diskWriteRate: wRate,
                power: power,
                restricted: !rich
            ))
        }

        prev = nextPrev
        identity = identity.filter { nextPrev[$0.key] != nil }
        paths = paths.filter { nextPrev[$0.key] != nil }
        starts = starts.filter { nextPrev[$0.key] != nil }

        return (result, buildGroups(result, apps: apps))
    }

    private func buildGroups(_ procs: [ProcInfo], apps: [Int32: AppMeta]) -> [AppGroup] {
        var buckets: [String: [ProcInfo]] = [:]
        for p in procs { if let a = p.appPath { buckets[a, default: []].append(p) } }
        return buckets.map { path, members in
            let main = members.first(where: { $0.isRegularApp })
                ?? members.first(where: { apps[$0.pid] != nil })
                ?? members.min(by: { $0.pid < $1.pid })!
            let metaName = apps[main.pid]?.name ?? ""
            return AppGroup(
                id: path,
                name: metaName.isEmpty ? bundleName(path) : metaName,
                bundleID: main.bundleID,
                pids: members.map(\.pid).sorted(),
                cpu: members.reduce(0) { $0 + $1.cpu },
                memory: members.reduce(0) { $0 + $1.memory },
                mainPID: main.pid,
                isRegular: members.contains(where: { $0.isRegularApp }),
                restricted: members.allSatisfy(\.restricted)
            )
        }
    }

    private func bundleName(_ path: String) -> String {
        if let n = bundleNames[path] { return n }
        var n = FileManager.default.displayName(atPath: path)
        if n.hasSuffix(".app") { n = String(n.dropLast(4)) }
        bundleNames[path] = n
        return n
    }

    private func userName(_ uid: UInt32) -> String {
        if let u = users[uid] { return u }
        let name = getpwuid(uid).map { String(cString: $0.pointee.pw_name) } ?? "\(uid)"
        users[uid] = name
        return name
    }

    static func outerApp(_ path: String) -> String? {
        guard let r = path.range(of: ".app/") else { return nil }
        return String(path[..<r.lowerBound]) + ".app"
    }

    private static func rusage(_ pid: Int32) -> rusage_info_v6? {
        var ru = rusage_info_v6()
        let rc = withUnsafeMutablePointer(to: &ru) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
            }
        }
        return rc == 0 ? ru : nil
    }

    private static func threadCount(_ pid: Int32) -> Int? {
        var ti = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &ti, size) == size ? Int(ti.pti_threadnum) : nil
    }

    private static func pidPath(_ pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return nil }
        return buf.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    }
}
