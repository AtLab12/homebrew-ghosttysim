# GhosttySim for Homebrew

This tap builds [GhosttySim](https://github.com/AtLab12/ghosttySim) locally from a published source tag. The app includes the simulator, workspace notes, Todos, resource monitor and Codex footer. The formula installs both `ghosttysim` and `gsim`.

## Install on Apple Silicon

Use a native Apple Silicon Homebrew installation and full Xcode 27 or later. Open Xcode once to complete setup. Update Command Line Tools through Software Update if Homebrew reports an outdated installation. Install an iOS runtime in Xcode for the simulator.

```sh
xcrun metal --version
```

If this reports a missing compiler, run `xcodebuild -downloadComponent MetalToolchain`. Then install and launch:

```sh
brew install atlab12/ghosttysim/ghosttysim
ghosttysim
```

The first build takes several minutes. Homebrew checks the source, Zig, Nushell and Sparkle downloads against pinned SHA-256 values. Zig fetches additional pinned dependencies during the build. Homebrew stages Sparkle directly to avoid nesting Swift Package Manager’s sandbox. The build is locally signed. Managed Macs may still restrict local builds.

If a previous install stopped at **Run SwiftLint**, run `brew update` and repeat the install command. Starting with `0.2.1_2`, the Homebrew build skips this optional developer check. You can keep your existing SwiftLint installation and configuration.

## Finder and the Dock

Starting with Homebrew revision `2.2.0_1`, the `ghosttysim` command installs and opens a managed app at `~/Applications/GhosttySim.app`. Pin that app to the Dock once. Future updates replace its signed contents in place and preserve the outer folder. The launcher leaves the system-wide `/Applications/GhosttySim.app` and unrelated apps or shortcuts alone.

### One-time migration from the old Homebrew shortcut

Quit GhosttySim completely. In **Terminal.app**, run

```sh
brew update && brew upgrade ghosttysim
ghosttysim
```

The launcher recognizes the previous link to `$(brew --prefix ghosttysim)/GhosttySim.app` and converts it to a real app. Do not repeat the old `ln -s` command. If the Dock still points to a versioned Cellar directory, replace that old icon once with the app from your home folder’s Applications directory. In Finder press **⌘⇧G** and enter `~/Applications`.

If the launcher reports an unrelated item at that path, review it and move it aside yourself before retrying. Check `type -a gsim` if you also use a DMG installation. You can run `"$(brew --prefix ghosttysim)/bin/gsim" run` to select the Homebrew CLI explicitly.

## Future upgrades

From a terminal inside the managed GhosttySim app, run

```sh
brew update && brew upgrade ghosttysim
```

Wait for Homebrew to finish. While GhosttySim is active, it checks for a locally verified update about every 15 seconds. **Restart** uses the normal quit flow and reopens the updated app. **Later** keeps the session open and installs on the next normal quit without relaunching. Finish important terminal work before quitting. If GhosttySim was closed during the upgrade, run `ghosttysim` to sync before opening, or use the Dock and accept the prompt.

If an update fails, quit and run `ghosttysim` from Terminal to retry. The launcher verifies the staged copy before swapping it in. If the formula reports a failed post-install step, run `brew postinstall ghosttysim` first. The update check does not run Homebrew or install a login item.

Homebrew owns the Cellar build. The managed copy in your home folder remains after `brew uninstall ghosttysim`. If you want to remove it too, quit and move only that copy to the Trash.

The tap checks GitHub's Latest release hourly. Only a newer public `gsim-vX.Y.Z` release with matching app and Dock versions updates the formula. Drafts and prereleases are excluded. Your Mac builds the update when you run Homebrew. Notes, tasks and runner settings live outside the Cellar.

Maintainers can run [Update GhosttySim](https://github.com/AtLab12/homebrew-ghosttysim/actions/workflows/update.yml) manually after publishing. The workflow uses the tap's built-in GitHub token. If the Xcode project patch, update monitor hook or Sparkle version changes, the update stops for review before pushing. Run `python3 -B scripts/test_update.py` to check the update logic offline and `brew test ghosttysim` to verify an installed app.

To check migration and replacement with disposable signed bundles on macOS, run

```sh
out=$(mktemp -d)
xcrun swiftc macos/ManagedApp.swift scripts/UpgradeCheck.swift -o "$out/UpgradeCheck"
"$out/UpgradeCheck"
```
