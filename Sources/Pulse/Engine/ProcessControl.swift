import AppKit
import Darwin

enum KillResult {
    case success
    case needsAdmin
    case failed(String)
}

enum ProcessControl {
    /// A normal quit asks a real app to quit the polite way (it can still ask to save);
    /// anything else gets SIGTERM. Force quit is SIGKILL: no saving, no cleanup.
    static func terminate(pid: Int32, force: Bool) -> KillResult {
        if !force, let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
            return app.terminate() ? .success : .failed(tr("{1} didn't accept the request to quit", app.localizedName ?? tr("The app")))
        }
        return send(force ? SIGKILL : SIGTERM, to: pid)
    }

    static func send(_ sig: Int32, to pid: Int32) -> KillResult {
        if kill(pid, sig) == 0 { return .success }
        switch errno {
        case EPERM: return .needsAdmin
        case ESRCH: return .failed(tr("That process has already ended."))
        default: return .failed(String(cString: strerror(errno)))
        }
    }

    /// Asks macOS for an administrator password (system dialog) and sends the signal as root.
    static func adminSend(_ sig: Int32, to pids: [Int32]) -> KillResult {
        let list = pids.map(String.init).joined(separator: " ")
        let source = "do shell script \"/bin/kill -\(sig) \(list)\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return .success }
        if (error[NSAppleScript.errorNumber] as? Int) == -128 { return .failed(tr("Cancelled — nothing was stopped.")) }
        return .failed((error[NSAppleScript.errorMessage] as? String) ?? tr("macOS refused the request."))
    }

    static func reveal(_ path: String?) {
        guard let path else { return }
        let target = ProcessSampler.outerApp(path) ?? path
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: target)])
    }
}
