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

## Use from Finder

Homebrew keeps its own app in the Cellar. To create a shortcut that follows upgrades, run once:

```sh
mkdir -p ~/Applications
ln -s "$(brew --prefix ghosttysim)/GhosttySim.app" ~/Applications/GhosttySim.app
```

If a copy already exists at that path, check it first. This command won't replace it. Quit the old DMG version before launching the Homebrew version. The two builds share the same app identity and local data. Check `type -a gsim` if you previously installed the DMG. Use `"$(brew --prefix ghosttysim)/bin/gsim" run` to explicitly use this build.

## Upgrade

Quit GhosttySim, then run:

```sh
brew update
brew upgrade ghosttysim
ghosttysim
```

The tap checks GitHub's Latest release hourly. Only a newer public `gsim-vX.Y.Z` release with matching app and Dock versions updates the formula. Drafts and prereleases are excluded. Your Mac builds the update when you run Homebrew. Notes, tasks and runner settings live outside the Cellar.

Maintainers can run [Update GhosttySim](https://github.com/AtLab12/homebrew-ghosttysim/actions/workflows/update.yml) manually after publishing. The workflow uses the tap's built-in GitHub token. If the Xcode project patch or Sparkle version changes, the update stops for review before pushing. Run `python3 -B scripts/test_update.py` to check the update logic offline and `brew test ghosttysim` to verify an installed app.
