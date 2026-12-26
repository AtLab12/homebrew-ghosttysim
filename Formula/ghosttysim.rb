class Ghosttysim < Formula
  desc "Build GhosttySim with an embedded iOS simulator and Herdr workspace tools"
  homepage "https://github.com/AtLab12/ghosttySim"
  url "https://github.com/AtLab12/ghosttySim/archive/refs/tags/gsim-v2.2.0.tar.gz"
  version "2.2.0"
  sha256 "a5f688dd3cd671422e25a3779a7c33893d301a6a11925a8d6a0bc099277b1cd2"
  license "MIT"
  revision 1

  depends_on "gettext" => :build
  depends_on arch: :arm64
  depends_on :macos
  depends_on xcode: ["27.0", :build]

  # Zig fetches the dependencies pinned in the tagged source.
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

  # Use the same binary as Package.resolved without running SwiftPM's nested sandbox.
  resource "sparkle" do
    url "https://github.com/sparkle-project/Sparkle/releases/download/2.9.6/Sparkle-for-Swift-Package-Manager.zip"
    sha256 "8d5fb41d960b43f4a68aa14126bf62b098544ec8d191cdcc73eb14e63a8e7606"
  end

  # Embed the pinned Sparkle framework and omit the host's optional SwiftLint phase.
  patch :DATA

  def install
    unless quiet_system("/usr/bin/xcrun", "metal", "--version")
      odie "Install the Metal toolchain with xcodebuild -downloadComponent MetalToolchain"
    end

    resource("zig").stage buildpath/"tools/zig"
    resource("nushell").stage buildpath/"tools/nu"
    resource("sparkle").stage do
      (buildpath/"macos").install "Sparkle.xcframework"
      (pkgshare/"Sparkle").install "LICENSE"
    end
    ENV["ZIG_GLOBAL_CACHE_DIR"] = buildpath/".zig-global"
    system buildpath/"tools/zig/zig", "build", "-Demit-macos-app=false", "-Dxcframework-target=native",
           "-Doptimize=ReleaseFast", "-Dversion-string=#{version}"
    # Homebrew already sandboxes the build. macOS rejects a second sandbox for
    # Xcode's SwiftUI macro host and the gsim bundling script.
    inreplace "macos/build.nu", '["ENABLE_CODE_COVERAGE=NO"]',
              %q(["ENABLE_CODE_COVERAGE=NO" "ENABLE_USER_SCRIPT_SANDBOXING=NO" "OTHER_SWIFT_FLAGS=-Xfrontend -disable-sandbox"])
    # Keep Homebrew-specific integration out of the DMG. Post-install runs
    # inside Homebrew's sandbox, so the user launcher owns ~/Applications.
    integration = tap!.path/"macos"
    libexec.mkpath
    system "/usr/bin/xcrun", "swiftc", "-O", integration/"ManagedApp.swift", integration/"Launcher.swift",
           "-o", libexec/"ghosttysim-launch"
    cp integration/"HomebrewUpdate.swift", "macos/Sources/App"
    inreplace "macos/Sources/App/AppDelegate.swift", "applicationLaunchTime = ProcessInfo.processInfo.systemUptime",
              "applicationLaunchTime = ProcessInfo.processInfo.systemUptime\n        Task { @MainActor in HomebrewUpdate.start() }"
    system "/usr/bin/plutil", "-insert", "GhosttySimBrewPrefix", "-string", opt_prefix, "macos/Ghostty-Info.plist"
    system "/usr/bin/plutil", "-insert", "GhosttySimBrewVersion", "-string", pkg_version.to_s, "macos/Ghostty-Info.plist"
    system buildpath/"tools/nu/nu", "macos/build.nu", "--configuration", "ReleaseLocal"
    app = prefix/"GhosttySim.app"
    system "/usr/bin/ditto", "macos/build/ReleaseLocal/Ghostty.app", app
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", app
    # Homebrew rewrites Sparkle's @rpath install name after the build.
    # Preserve the signed binary for restoration after relocation.
    system "/usr/bin/tar", "-czf", pkgshare/"sparkle-signed.tar.gz", "-C", sparkle_dir, "Sparkle"
    bin.install_symlink app/"Contents/MacOS/gsim"
    (bin/"ghosttysim").write <<~SH
      #!/bin/sh
      exec "#{opt_libexec}/ghosttysim-launch" "#{opt_prefix}" --launch "$@"
    SH
  end

  skip_clean "GhosttySim.app"

  def sparkle_dir
    prefix/"GhosttySim.app/Contents/Frameworks/Sparkle.framework/Versions/B"
  end

  def post_install
    system "/usr/bin/tar", "-xzf", pkgshare/"sparkle-signed.tar.gz", "-C", sparkle_dir, "Sparkle"
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", prefix/"GhosttySim.app"
    # Publish only after Sparkle relocation and signature verification.
    (libexec/"ready").atomic_write(pkg_version.to_s)
  end

  def caveats
    <<~EOS
      First launch or migration from a previous Homebrew shortcut:
        Quit GhosttySim and run ghosttysim from Terminal.
        Keep ~/Applications/GhosttySim.app in the Dock.
      Future upgrades:
        Run brew upgrade ghosttysim, then choose Restart or Later in GhosttySim.
    EOS
  end

  test do
    app = prefix/"GhosttySim.app"
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", app
    assert_match version.to_s, shell_output("#{app}/Contents/MacOS/ghostty +version")
    assert_predicate bin/"gsim", :executable?
    assert_predicate libexec/"ghosttysim-launch", :executable?
    assert_equal pkg_version.to_s, (libexec/"ready").read
    assert_equal opt_prefix.to_s, shell_output("/usr/bin/plutil -extract GhosttySimBrewPrefix raw '#{app}/Contents/Info.plist'").strip
    assert_path_exists app/"Contents/Resources/skills/gsim-setup/SKILL.md"
  end
end

__END__
--- a/macos/Ghostty.xcodeproj/project.pbxproj
+++ b/macos/Ghostty.xcodeproj/project.pbxproj
@@ -7,6 +7,7 @@
 	objects = {
 
 /* Begin PBXBuildFile section */
+		BB98B93A6DDF4A13A12FE901 /* Embed Sparkle */ = {isa = PBXBuildFile; fileRef = A51BFC262B30F1B800E92F16; settings = {ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }; };
 		29C15B1D2CDC3B2900520DD4 /* bat in Resources */ = {isa = PBXBuildFile; fileRef = 29C15B1C2CDC3B2000520DD4 /* bat */; };
 		55154BE02B33911F001622DC /* ghostty in Resources */ = {isa = PBXBuildFile; fileRef = 55154BDF2B33911F001622DC /* ghostty */; };
 		552964E62B34A9B400030505 /* vim in Resources */ = {isa = PBXBuildFile; fileRef = 552964E52B34A9B400030505 /* vim */; };
@@ -14,7 +15,7 @@
 		819324642F24FF2100A9ED8F /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = A5B30538299BEAAB0047F10C /* Assets.xcassets */; };
 		8F3A9B4C2FA6B88000A18D13 /* Ghostty.sdef in Resources */ = {isa = PBXBuildFile; fileRef = 8F3A9B4B2FA6B88000A18D13 /* Ghostty.sdef */; };
 		9351BE8E3D22937F003B3499 /* nvim in Resources */ = {isa = PBXBuildFile; fileRef = 9351BE8E2D22937F003B3499 /* nvim */; };
-		A51BFC272B30F1B800E92F16 /* Sparkle in Frameworks */ = {isa = PBXBuildFile; productRef = A51BFC262B30F1B800E92F16 /* Sparkle */; };
+		A51BFC272B30F1B800E92F16 /* Sparkle in Frameworks */ = {isa = PBXBuildFile; fileRef = A51BFC262B30F1B800E92F16 /* Sparkle */; };
 		A546F1142D7B68D7003B11A0 /* locale in Resources */ = {isa = PBXBuildFile; fileRef = A546F1132D7B68D7003B11A0 /* locale */; };
 		A553F4142E06EB1600257779 /* Ghostty.icon in Resources */ = {isa = PBXBuildFile; fileRef = A553F4122E06EB1600257779 /* Ghostty.icon */; };
 		A56B880B2A840447007A0E29 /* Carbon.framework in Frameworks */ = {isa = PBXBuildFile; fileRef = A56B880A2A840447007A0E29 /* Carbon.framework */; };
@@ -52,6 +53,15 @@
 /* End PBXContainerItemProxy section */
 
 /* Begin PBXCopyFilesBuildPhase section */
+		BB98B93A6DDF4A13A12FE902 /* Embed Frameworks */ = {
+			isa = PBXCopyFilesBuildPhase;
+			buildActionMask = 2147483647;
+			dstPath = "";
+			dstSubfolderSpec = 10;
+			files = (BB98B93A6DDF4A13A12FE901, );
+			name = "Embed Frameworks";
+			runOnlyForDeploymentPostprocessing = 0;
+		};
 		819324572F24E74E00A9ED8F /* Copy DockTilePlugin */ = {
 			isa = PBXCopyFilesBuildPhase;
 			buildActionMask = 2147483647;
@@ -66,6 +76,7 @@
 /* End PBXCopyFilesBuildPhase section */
 
 /* Begin PBXFileReference section */
+		A51BFC262B30F1B800E92F16 /* Sparkle */ = {isa = PBXFileReference; lastKnownFileType = wrapper.xcframework; path = Sparkle.xcframework; sourceTree = SOURCE_ROOT; };
 		29C15B1C2CDC3B2000520DD4 /* bat */ = {isa = PBXFileReference; lastKnownFileType = folder; name = bat; path = "../zig-out/share/bat"; sourceTree = "<group>"; };
 		3B39CAA42B33949B00DABEB8 /* GhosttyReleaseLocal.entitlements */ = {isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = GhosttyReleaseLocal.entitlements; sourceTree = "<group>"; };
 		55154BDF2B33911F001622DC /* ghostty */ = {isa = PBXFileReference; lastKnownFileType = folder; name = ghostty; path = "../zig-out/share/ghostty"; sourceTree = "<group>"; };
@@ -286,12 +297,12 @@
 			isa = PBXNativeTarget;
 			buildConfigurationList = A5B30540299BEAAB0047F10C /* Build configuration list for PBXNativeTarget "Ghostty" */;
 			buildPhases = (
-				FC501E0B2F46B410007AE49D /* Run SwiftLint */,
 				A5B3052D299BEAAA0047F10C /* Sources */,
 				A5B3052E299BEAAA0047F10C /* Frameworks */,
 				A5B3052F299BEAAA0047F10C /* Resources */,
 				D2512E8FBE53E24513DE1122 /* Bundle gsim */,
 				819324572F24E74E00A9ED8F /* Copy DockTilePlugin */,
+				BB98B93A6DDF4A13A12FE902 /* Embed Frameworks */,
 			);
 			buildRules = (
 			);
@@ -303,7 +314,6 @@
 			);
 			name = Ghostty;
 			packageProductDependencies = (
-				A51BFC262B30F1B800E92F16 /* Sparkle */,
 			);
 			productName = Ghostty;
 			productReference = A5B30531299BEAAA0047F10C /* Ghostty.app */;
@@ -346,7 +356,6 @@
 			);
 			mainGroup = A5B30528299BEAAA0047F10C;
 			packageReferences = (
-				A51BFC252B30F1B700E92F16 /* XCRemoteSwiftPackageReference "Sparkle" */,
 			);
 			productRefGroup = A5B30532299BEAAA0047F10C /* Products */;
 			projectDirPath = "";
@@ -1117,24 +1126,6 @@
 		};
 /* End XCConfigurationList section */
 
-/* Begin XCRemoteSwiftPackageReference section */
-		A51BFC252B30F1B700E92F16 /* XCRemoteSwiftPackageReference "Sparkle" */ = {
-			isa = XCRemoteSwiftPackageReference;
-			repositoryURL = "https://github.com/sparkle-project/Sparkle";
-			requirement = {
-				kind = exactVersion;
-				version = 2.9.6;
-			};
-		};
-/* End XCRemoteSwiftPackageReference section */
-
-/* Begin XCSwiftPackageProductDependency section */
-		A51BFC262B30F1B800E92F16 /* Sparkle */ = {
-			isa = XCSwiftPackageProductDependency;
-			package = A51BFC252B30F1B700E92F16 /* XCRemoteSwiftPackageReference "Sparkle" */;
-			productName = Sparkle;
-		};
-/* End XCSwiftPackageProductDependency section */
 	};
 	rootObject = A5B30529299BEAAA0047F10C /* Project object */;
 }
