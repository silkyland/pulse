import Foundation

struct NetConnection: Identifiable, Sendable {
    let id: String
    let proto: String
    let remoteHost: String
    let remotePort: String
    let localPort: String
    let iface: String
    let state: String
    let bytesIn: UInt64
    let bytesOut: UInt64
    let rtt: String?

    var isListener: Bool { state == "Listen" }
    var hasPeer: Bool { remoteHost != "*" && !remoteHost.isEmpty }

    /// What a person would call this connection.
    var service: String? {
        switch remotePort {
        case "443": "Secure web (HTTPS)"
        case "80", "8080": "Web (HTTP)"
        case "5223": "Apple Push"
        case "993", "143": "Mail (IMAP)"
        case "587", "465", "25": "Mail (SMTP)"
        case "22": "SSH"
        case "53": "DNS"
        case "853": "Private DNS"
        case "5353": "Bonjour"
        case "123": "Time sync"
        case "3478", "3479", "3480", "3481", "3482", "3483", "3484", "3485", "3486", "3487", "3488", "3489", "3490", "3491", "3492", "3493", "3494", "3495", "3496", "3497":
            "Calls (FaceTime / STUN)"
        default: nil
        }
    }

    var isLocal: Bool {
        let h = remoteHost
        if h.hasPrefix("10.") || h.hasPrefix("192.168.") || h.hasPrefix("127.") || h.hasPrefix("169.254.")
            || h == "::1" || h.hasPrefix("fe80") || h.hasPrefix("fd") { return true }
        if h.hasPrefix("172."), let second = Int(h.split(separator: ".").dropFirst().first ?? ""), (16...31).contains(second) {
            return true
        }
        return false
    }
}

struct NetProc: Identifiable, Sendable {
    let pid: Int32
    var id: Int32 { pid }
    let name: String
    let bytesIn: UInt64
    let bytesOut: UInt64
    let rateIn: Double
    let rateOut: Double
    let connections: [NetConnection]

    var rate: Double { rateIn + rateOut }
    var total: UInt64 { bytesIn + bytesOut }
    var peers: [NetConnection] { connections.filter(\.hasPeer) }
    var listeners: [NetConnection] { connections.filter(\.isListener) }
}

/// Per-app network use, read from /usr/bin/nettop (works without admin rights and
/// covers system processes too). Only runs while someone is looking at network data.
final class NetworkSampler: @unchecked Sendable {
    private var prev: [Int32: (inB: UInt64, outB: UInt64, at: UInt64)] = [:]

    func sample() -> [NetProc] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        task.arguments = ["-x", "-n", "-L", "1", "-J", "interface,state,bytes_in,bytes_out,rtt_avg"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        let now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)

        struct Building { var name: String; var pid: Int32; var inB: UInt64; var outB: UInt64; var conns: [NetConnection] }
        var procs: [Building] = []

        text.enumerateLines { line, _ in
            guard !line.hasPrefix(",") else { return }
            let f = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 5 else { return }
            let head = f[0]
            if head.contains(" ") {
                guard !procs.isEmpty, let c = Self.connection(head, f) else { return }
                procs[procs.count - 1].conns.append(c)
            } else if let dot = head.lastIndex(of: "."), let pid = Int32(head[head.index(after: dot)...]) {
                procs.append(Building(name: String(head[..<dot]), pid: pid,
                                      inB: UInt64(f[3]) ?? 0, outB: UInt64(f[4]) ?? 0, conns: []))
            }
        }

        var next: [Int32: (UInt64, UInt64, UInt64)] = [:]
        let result = procs.map { b -> NetProc in
            var rIn = 0.0, rOut = 0.0
            if let p = prev[b.pid], now > p.at {
                let dt = Double(now - p.at) / 1e9
                rIn = b.inB > p.inB ? Double(b.inB - p.inB) / dt : 0
                rOut = b.outB > p.outB ? Double(b.outB - p.outB) / dt : 0
            }
            next[b.pid] = (b.inB, b.outB, now)
            return NetProc(pid: b.pid, name: b.name, bytesIn: b.inB, bytesOut: b.outB,
                           rateIn: rIn, rateOut: rOut,
                           connections: b.conns.sorted { ($0.bytesIn + $0.bytesOut) > ($1.bytesIn + $1.bytesOut) })
        }
        prev = next.mapValues { (inB: $0.0, outB: $0.1, at: $0.2) }
        return result
    }

    private static func connection(_ head: String, _ f: [String]) -> NetConnection? {
        let parts = head.split(separator: " ", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let proto = String(parts[0])
        let ends = parts[1].components(separatedBy: "<->")
        guard ends.count == 2 else { return nil }
        let v6 = proto.hasSuffix("6")
        let (_, lPort) = split(ends[0], v6: v6)
        let (rHost, rPort) = split(ends[1], v6: v6)
        let rtt = f.count > 5 && !f[5].isEmpty ? f[5] : nil
        return NetConnection(id: head, proto: proto, remoteHost: rHost, remotePort: rPort, localPort: lPort,
                             iface: f[1], state: f[2],
                             bytesIn: UInt64(f[3]) ?? 0, bytesOut: UInt64(f[4]) ?? 0, rtt: rtt)
    }

    private static func split(_ s: String, v6: Bool) -> (String, String) {
        guard let i = s.lastIndex(of: v6 ? "." : ":") else { return (s, "") }
        return (String(s[..<i]), String(s[s.index(after: i)...]))
    }
}
