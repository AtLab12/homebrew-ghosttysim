"""Track the latest published GhosttySim release without executing its source."""
import hashlib
import json
from pathlib import Path
import re
import tarfile
import tempfile
import subprocess
from urllib.request import urlopen

repo = "AtLab12/ghosttySim"
formula = Path(__file__).resolve().parents[1] / "Formula/ghosttysim.rb"


def check_project(source, project, version, lock, delegate):
    if delegate.count("applicationLaunchTime = ProcessInfo.processInfo.systemUptime") != 1:
        raise ValueError("Check the Homebrew update monitor launch hook")
    if project.count(f"MARKETING_VERSION = {version};") < 2:
        raise ValueError("Check app and Dock plugin versions")
    sparkle = next(pin["state"]["version"] for pin in lock["pins"] if pin["identity"] == "sparkle")
    if f"/{sparkle}/Sparkle-for-Swift-Package-Manager.zip" not in source:
        raise ValueError("Review the Sparkle version and checksum")
    patch = source.split("\n__END__\n", 1)[1]
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "macos/Ghostty.xcodeproj/project.pbxproj"
        path.parent.mkdir(parents=True)
        path.write_text(project)
        subprocess.run(["git", "apply", "--check", "-"], cwd=folder, input=patch, text=True, check=True)


def update(release):
    tag = release["tag_name"]
    if release["draft"] or release["prerelease"] or not re.fullmatch(r"gsim-v\d+\.\d+\.\d+", tag):
        raise ValueError(f"Unexpected release: {tag}")
    version = tag.removeprefix("gsim-v")
    source = formula.read_text()
    block = re.compile(r'^  url "https://github\.com/AtLab12/ghosttySim/archive/refs/tags/gsim-v[\d.]+\.tar\.gz"\n'
                       r'  version "([\d.]+)"\n  sha256 "[0-9a-f]{64}"$', re.M)
    current = block.search(source)[1]
    if tuple(map(int, version.split("."))) <= tuple(map(int, current.split("."))):
        print(f"Already at {current}")
        return
    url = f"https://github.com/{repo}/archive/refs/tags/{tag}.tar.gz"
    with tempfile.TemporaryFile() as archive, urlopen(url, timeout=90) as response:
        digest = hashlib.sha256()
        while data := response.read(1024 * 1024):
            digest.update(data)
            archive.write(data)
        archive.seek(0)
        with tarfile.open(fileobj=archive, mode="r:gz") as tar:
            root = f"ghosttySim-{tag}/macos/Ghostty.xcodeproj"
            project = tar.extractfile(f"{root}/project.pbxproj").read().decode()
            lock = json.load(tar.extractfile(f"{root}/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"))
            delegate = tar.extractfile(f"ghosttySim-{tag}/macos/Sources/App/AppDelegate.swift").read().decode()
            check_project(source, project, version, lock, delegate)
    source = re.sub(r"^  revision [0-9]+\n", "", source, flags=re.M)
    formula.write_text(block.sub(f'  url "{url}"\n  version "{version}"\n  sha256 "{digest.hexdigest()}"', source))
    print(f"Updated {current} to {version}")


if __name__ == "__main__":
    release = subprocess.check_output(["gh", "api", f"repos/{repo}/releases/latest"])
    update(json.loads(release))
