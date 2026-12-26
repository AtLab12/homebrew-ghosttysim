class Ghosttysim < Formula
  desc "Build GhosttySim with an embedded iOS simulator and Herdr workspace tools"
  homepage "https://github.com/AtLab12/ghosttySim"
  url "https://github.com/AtLab12/ghosttySim/archive/refs/tags/gsim-v0.2.1.tar.gz"
  version "0.2.1"
  sha256 "1d9eea7baf613d5398a41af4a02c62673b56590af5616b8bc8b55e4e8eb36c39"
  license "MIT"

  depends_on "gettext" => :build
  depends_on arch: :arm64
  depends_on :macos
  depends_on xcode: ["27.0", :build]

  # Zig and SwiftPM fetch the dependencies pinned in the tagged source.
  allow_network_access! :build

  resource "zig" do
    url "https://ziglang.org/download/0.17.1/zig-aarch64-macos-0.17.1.tar.xz"
    mirror "https://pkg.machengine.org/zig/zig-aarch64-macos-0.17.1.tar.xz"
    sha256 "75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d"
  end

  resource "nushell" do
    url "https://github.com/nushell/nushell/releases/download/0.118.0/nu-0.118.0-aarch64-apple-darwin.tar.gz"
    sha256 "c5068c9eb4f4d78504ac8acf5899655964db42ee6aa443256970bf02e89a046c"
  end

  def install
    unless quiet_system("/usr/bin/xcrun", "metal", "--version")
      odie "Install the Metal toolchain with xcodebuild -downloadComponent MetalToolchain"
    end

    resource("zig").stage buildpath/"tools/zig"
    resource("nushell").stage buildpath/"tools/nu"
    ENV["ZIG_GLOBAL_CACHE_DIR"] = buildpath/".zig-global"
    system buildpath/"tools/zig/zig", "build", "-Demit-macos-app=false", "-Dxcframework-target=native",
           "-Doptimize=ReleaseFast", "-Dversion-string=#{version}"
    system buildpath/"tools/nu/nu", "macos/build.nu", "--configuration", "ReleaseLocal"
    app = prefix/"GhosttySim.app"
    system "/usr/bin/ditto", "macos/build/ReleaseLocal/Ghostty.app", app
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", app
    bin.install_symlink app/"Contents/MacOS/gsim"
    (bin/"ghosttysim").write <<~SH
      #!/bin/sh
      exec /usr/bin/open "#{opt_prefix}/GhosttySim.app" --args "$@"
    SH
  end

  skip_clean "GhosttySim.app"

  def caveats
    <<~EOS
      Run ghosttysim to open the app. To add it to Finder once:
        mkdir -p ~/Applications
        ln -s "#{opt_prefix}/GhosttySim.app" ~/Applications/GhosttySim.app
      Quit and reopen GhosttySim after upgrades.
    EOS
  end

  test do
    app = prefix/"GhosttySim.app"
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", app
    assert_match version.to_s, shell_output("#{app}/Contents/MacOS/ghostty +version")
    assert_predicate bin/"gsim", :executable?
    assert_path_exists app/"Contents/Resources/skills/gsim-setup/SKILL.md"
  end
end
