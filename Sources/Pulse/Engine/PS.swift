import Foundation

struct PSRow {
    let pid: Int32
    let ppid: Int32
    let uid: UInt32
    let rssKB: UInt64
    let cpuSeconds: Double
    let state: String
    let lstart: String
    let comm: String
}

/// /bin/ps is setuid root on macOS, so it can see CPU time and memory for
/// system processes that libproc refuses to show an ordinary app.
enum PS {
    static func run() -> [PSRow] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-axo", "pid=,ppid=,uid=,rss=,cputime=,state=,lstart=,comm="]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let own = task.processIdentifier
        guard let text = String(data: data, encoding: .utf8) else { return [] }

        var rows: [PSRow] = []
        rows.reserveCapacity(1200)
        text.enumerateLines { line, _ in
            let f = line.split(separator: " ", maxSplits: 11, omittingEmptySubsequences: true)
            guard f.count == 12,
                  let pid = Int32(f[0]), pid != own,
                  let ppid = Int32(f[1]),
                  let uid = UInt32(f[2]) else { return }
            rows.append(PSRow(
                pid: pid, ppid: ppid, uid: uid,
                rssKB: UInt64(f[3]) ?? 0,
                cpuSeconds: parseCPUTime(f[4]),
                state: String(f[5]),
                lstart: f[6...10].joined(separator: " "),
                comm: f[11].trimmingCharacters(in: .whitespaces)
            ))
        }
        return rows
    }

    static func parseCPUTime(_ s: Substring) -> Double {
        var days = 0.0
        var rest = s
        if let dash = s.firstIndex(of: "-") {
            days = Double(s[..<dash]) ?? 0
            rest = s[s.index(after: dash)...]
        }
        var total = 0.0
        for part in rest.split(separator: ":") { total = total * 60 + (Double(part) ?? 0) }
        return days * 86_400 + total
    }
}
