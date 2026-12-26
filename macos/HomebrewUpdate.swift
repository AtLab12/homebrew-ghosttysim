import AppKit

/// Compiled only into the Homebrew build. No login item or background daemon.
@MainActor
final class HomebrewUpdate: NSObject {
    private let helper: URL
    private let version: String
    private var offered: String?
    private var restarting = false

    init(prefix: URL, version: String) {
        helper = prefix.appendingPathComponent("libexec")
        self.version = version
    }

    static func start() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let expected = home.appendingPathComponent("Applications/GhosttySim.app")
        let app = Bundle.main
        guard app.bundleURL.resolvingSymlinksInPath().path == expected.resolvingSymlinksInPath().path,
              (try? FileManager.default.destinationOfSymbolicLink(atPath: expected.path)) == nil,
              let prefix = app.infoDictionary?["GhosttySimBrewPrefix"] as? String,
              let current = app.infoDictionary?["GhosttySimBrewVersion"] as? String else { return }
        let monitor = HomebrewUpdate(prefix: URL(fileURLWithPath: prefix), version: current)
        // The scheduled timer retains the monitor for the lifetime of the app.
        NotificationCenter.default.addObserver(monitor, selector: #selector(quitting(_:)),
                                                name: NSApplication.willTerminateNotification, object: NSApp)
        let timer = Timer.scheduledTimer(timeInterval: 15, target: monitor, selector: #selector(check(_:)),
                                         userInfo: nil, repeats: true)
        timer.tolerance = 2
        monitor.check(timer)
    }

    private var available: String? {
        guard let next = try? String(contentsOf: helper.appendingPathComponent("ready"), encoding: .utf8),
              next.compare(version, options: .numeric) == .orderedDescending else { return nil }
        return next
    }

    @objc private func check(_ timer: Timer) {
        guard NSApp.isActive, let window = NSApp.keyWindow, window.attachedSheet == nil,
              let next = available, next != offered else { return }
        offered = next
        let alert = NSAlert()
        alert.messageText = "GhosttySim \(next) is ready"
        alert.informativeText = "Restart to use the Homebrew update, or install it when you next quit."
        // Return while typing a terminal command must never trigger a restart.
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "Restart")
        alert.beginSheetModal(for: window) { response in
            guard response == .alertSecondButtonReturn else { return }
            // Leave the sheet callback first. Ghostty may need to run an
            // asynchronous confirmation inside AppKit's termination loop.
            self.perform(#selector(self.restart), with: nil, afterDelay: 0)
        }
    }

    @objc private func restart() {
        guard available != nil else { return }
        restarting = true
        NSApp.terminate(nil)
        restarting = false // A cancelled quit must not relaunch the app later.
    }

    @objc private func quitting(_ notification: Notification) {
        guard available != nil else { return }
        let task = Process()
        task.executableURL = helper.appendingPathComponent("ghosttysim-launch")
        task.arguments = [helper.deletingLastPathComponent().path, restarting ? "--restart" : "--sync",
                          String(ProcessInfo.processInfo.processIdentifier)]
        task.standardInput = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            NSLog("Could not start the GhosttySim updater: %@", error.localizedDescription)
        }
    }
}
