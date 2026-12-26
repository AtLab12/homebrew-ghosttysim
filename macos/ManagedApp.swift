import Foundation
import Darwin

struct InstallError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Only the Homebrew launcher writes the user's managed bundle. Keep the
/// outer directory intact so that Finder and the Dock retain their bookmarks.
struct ManagedApp {
    static let identifier = "dev.atlab12.ghosttysim"
    let prefix: URL
    let applications: URL
    var source: URL { prefix.appendingPathComponent("GhosttySim.app") }
    var destination: URL { applications.appendingPathComponent("GhosttySim.app") }
    private let files = FileManager.default

    private func version(of app: URL) throws -> String {
        let contents = app.appendingPathComponent("Contents")
        let info = contents.appendingPathComponent("Info.plist")
        guard !isLink(contents), !isLink(info),
              let data = try? Data(contentsOf: info),
              let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == Self.identifier,
              plist["GhosttySimBrewPrefix"] as? String == prefix.path,
              let version = plist["GhosttySimBrewVersion"] as? String, !version.isEmpty else {
            throw InstallError("Unmanaged app at \(app.path). Move it aside manually before retrying.")
        }
        return version
    }

    private func isLink(_ url: URL) -> Bool {
        (try? files.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private func verify(_ app: URL) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        task.arguments = ["--verify", "--deep", "--strict", app.path]
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            throw InstallError("Signature verification failed for \(app.path).")
        }
    }

    private func rename(_ from: URL, _ to: URL, swap: Bool) throws {
        let flags = UInt32(swap ? RENAME_SWAP : RENAME_EXCL)
        guard renamex_np(from.path, to.path, flags) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    func sync(isRunning: () -> Bool) throws {
        try files.createDirectory(at: applications, withIntermediateDirectories: true)
        let lock = open(applications.path, O_RDONLY | O_CLOEXEC)
        guard lock >= 0 else { throw InstallError("Cannot open \(applications.path).") }
        defer { close(lock) }
        guard flock(lock, LOCK_EX) == 0 else { throw InstallError("Cannot lock \(applications.path).") }

        let next = try version(of: source)
        let marker = prefix.appendingPathComponent("libexec/ready")
        guard (try? String(contentsOf: marker, encoding: .utf8)) == next else {
            throw InstallError("The Homebrew build is not ready. Check brew upgrade or run brew postinstall ghosttysim.")
        }

        let linked = isLink(destination)
        let installed = !linked && files.fileExists(atPath: destination.path)
        if linked {
            guard try files.destinationOfSymbolicLink(atPath: destination.path) == source.path else {
                throw InstallError("Leaving unrelated shortcut at \(destination.path) untouched.")
            }
        } else if installed {
            let current = try version(of: destination)
            if current == next { return }
            guard current.compare(next, options: .numeric) == .orderedAscending else {
                throw InstallError("A newer GhosttySim is already installed in \(applications.path).")
            }
        }

        guard !isRunning() else { throw InstallError("Quit GhosttySim and run ghosttysim again.") }
        let staging = applications.appendingPathComponent(".gsim-\(UUID().uuidString)")
        try files.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: staging) }
        let staged = staging.appendingPathComponent("GhosttySim.app")
        try files.copyItem(at: source, to: staged)
        guard try version(of: staged) == next else { throw InstallError("Homebrew changed during staging. Retry.") }
        try verify(staged)
        guard !isRunning() else { throw InstallError("GhosttySim opened during the update. Quit it and retry.") }

        // On migration the swap moves only the symlink, never its target.
        let incoming = installed ? staged.appendingPathComponent("Contents") : staged
        let live = installed ? destination.appendingPathComponent("Contents") : destination
        try rename(incoming, live, swap: installed || linked)
        do {
            try verify(destination)
        } catch {
            try rename(live, incoming, swap: installed || linked)
            throw error
        }
    }
}
