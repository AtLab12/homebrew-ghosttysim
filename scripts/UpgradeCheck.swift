import Foundation

// Compile with macos/ManagedApp.swift. No changes to the real home or Dock.
@main
struct UpgradeCheck {
    static let files = FileManager.default
    static let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    static let prefix = root.appendingPathComponent("opt/ghosttysim")

    static func install(_ version: String) throws -> URL {
        let keg = root.appendingPathComponent("Cellar/ghosttysim/\(version)")
        let app = keg.appendingPathComponent("GhosttySim.app")
        let contents = app.appendingPathComponent("Contents")
        try files.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        try files.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[0]),
                           to: contents.appendingPathComponent("MacOS/ghostty"))
        let plist = [
            "CFBundleIdentifier": ManagedApp.identifier,
            "CFBundleExecutable": "ghostty",
            "CFBundlePackageType": "APPL",
            "GhosttySimBrewPrefix": prefix.path,
            "GhosttySimBrewVersion": version
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--force", "--sign", "-", app.path]
        try sign.run()
        sign.waitUntilExit()
        precondition(sign.terminationStatus == 0)
        try files.createDirectory(at: keg.appendingPathComponent("libexec"), withIntermediateDirectories: true)
        try version.write(to: keg.appendingPathComponent("libexec/ready"), atomically: true, encoding: .utf8)
        if files.fileExists(atPath: prefix.path) { try files.removeItem(at: prefix) }
        try files.createSymbolicLink(at: prefix, withDestinationURL: keg)
        return app
    }

    static func inode(_ url: URL) throws -> NSNumber {
        let attrs = try files.attributesOfItem(atPath: url.path)
        guard let number = attrs[.systemFileNumber] as? NSNumber else {
            throw InstallError("Missing file number")
        }
        return number
    }

    static func reject(_ app: ManagedApp, running: Bool = false) {
        do {
            try app.sync { running }
            fatalError("Unsafe update was accepted")
        } catch { print("Expected refusal:", error.localizedDescription) }
    }

    static func main() throws {
        defer { try? files.removeItem(at: root) }
        try files.createDirectory(at: prefix.deletingLastPathComponent(), withIntermediateDirectories: true)
        let first = try install("2.2.0_1")
        let app = ManagedApp(prefix: prefix, applications: root.appendingPathComponent("Applications"))
        try app.sync { false }
        let fresh = try inode(app.destination)
        try app.sync { false }
        let same = try inode(app.destination)
        precondition(fresh == same)
        try files.removeItem(at: app.destination)
        try files.createSymbolicLink(at: app.destination, withDestinationURL: app.source)
        reject(app, running: true)
        try app.sync { false }
        precondition((try? files.destinationOfSymbolicLink(atPath: app.destination.path)) == nil)
        precondition(files.fileExists(atPath: first.path))
        let original = try inode(app.destination)
        let contents = app.destination.appendingPathComponent("Contents")
        let old = try inode(contents)
        let next = try install("2.2.0_2")
        try files.removeItem(at: first)
        reject(app, running: true)
        let ready = prefix.appendingPathComponent("libexec/ready")
        try files.removeItem(at: ready)
        reject(app)
        try "2.2.0_2".write(to: ready, atomically: true, encoding: .utf8)
        let before = try inode(contents)
        precondition(before == old)
        try app.sync { false }
        let upgraded = try inode(app.destination)
        let new = try inode(contents)
        precondition(upgraded == original && new != old)
        let broken = try install("2.3.0")
        try Data().write(to: broken.appendingPathComponent("Contents/MacOS/ghostty"))
        reject(app)
        let unchanged = try inode(contents)
        precondition(unchanged == new)
        _ = try install("2.1.0")
        reject(app)
        try files.removeItem(at: app.destination)
        try files.createSymbolicLink(at: app.destination, withDestinationURL: next)
        reject(app)
        precondition(files.fileExists(atPath: next.path))
        try files.removeItem(at: app.destination)
        try files.createDirectory(at: app.destination, withIntermediateDirectories: false)
        reject(app)
        precondition(files.fileExists(atPath: app.destination.path))
        print("PASS first install, shortcut migration, stable directory, busy, pending, corrupt and foreign bundles")
    }
}
