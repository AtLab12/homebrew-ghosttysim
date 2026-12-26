import AppKit

@main
struct Launcher {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 3 else { exit(64) }
        let app = ManagedApp(prefix: URL(fileURLWithPath: args[1]),
                             applications: FileManager.default.homeDirectoryForCurrentUser
                                 .appendingPathComponent("Applications"))
        let launch = args[2] == "--launch"
        do {
            if !launch {
                guard ["--restart", "--sync"].contains(args[2]), args.count == 4,
                      let pid = pid_t(args[3]), pid > 1 else { exit(64) }
                // NSApplicationWillTerminateNotification precedes the actual process exit.
                let deadline = Date().addingTimeInterval(60)
                while kill(pid, 0) == 0 && deadline.timeIntervalSinceNow > 0 {
                    Thread.sleep(forTimeInterval: 0.1)
                }
                guard kill(pid, 0) != 0 && errno == ESRCH else {
                    throw InstallError("GhosttySim is still running. Update deferred.")
                }
            }
            try app.sync {
                NSRunningApplication.runningApplications(withBundleIdentifier: ManagedApp.identifier)
                    .contains { !$0.isTerminated }
            }
            if args[2] != "--sync" {
                let open = Process()
                open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                open.arguments = [app.destination.path, "--args"] + (launch ? Array(args.dropFirst(3)) : [])
                try open.run()
                open.waitUntilExit()
                exit(open.terminationStatus)
            }
        } catch {
            FileHandle.standardError.write(Data("ghosttysim: \(error.localizedDescription)\n".utf8))
            if !launch {
                let alert = NSAlert()
                alert.messageText = "GhosttySim update failed"
                alert.informativeText = error.localizedDescription + "\nRun ghosttysim in Terminal to retry."
                alert.runModal()
            }
            exit(1)
        }
    }
}
