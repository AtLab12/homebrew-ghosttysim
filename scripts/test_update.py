"""Offline regression checks for the tap updater."""
from io import BytesIO
from pathlib import Path
from unittest import TestCase, main
from unittest.mock import patch
import hashlib
import tarfile
import tempfile

import update


class ReleaseTest(TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        old = update.formula
        self.addCleanup(setattr, update, "formula", old)
        update.formula = Path(tmp.name) / "ghosttysim.rb"
        self.original = old.read_text()
        update.formula.write_text(self.original)

    def test_rejects_non_releases(self):
        for tag, draft, prerelease in [("gsim-v99.0.0", True, False), ("gsim-v99.0.0", False, True),
                                        ("unexpected", False, False)]:
            with self.assertRaises(ValueError):
                update.update(dict(tag_name=tag, draft=draft, prerelease=prerelease))
        update.update(dict(tag_name="gsim-v0.0.1", draft=False, prerelease=False))
        self.assertEqual(update.formula.read_text(), self.original)

    def test_requires_update_monitor_launch_hook(self):
        for delegate in ("", "applicationLaunchTime = ProcessInfo.processInfo.systemUptime\n" * 2):
            with self.assertRaisesRegex(ValueError, "launch hook"):
                update.check_project(self.original, "", "2.2.0", {}, delegate)

    @patch.object(update, "check_project")
    def test_updates_only_release_fields(self, check):
        data = BytesIO()
        with tarfile.open(fileobj=data, mode="w:gz") as archive:
            project = tarfile.TarInfo("ghosttySim-gsim-v99.1.2/macos/Ghostty.xcodeproj/project.pbxproj")
            contents = b"MARKETING_VERSION = 99.1.2;\n" * 2
            project.size = len(contents)
            archive.addfile(project, BytesIO(contents))
            lock = tarfile.TarInfo("ghosttySim-gsim-v99.1.2/macos/Ghostty.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
            lock.size = 2
            archive.addfile(lock, BytesIO(b"{}"))
            delegate = tarfile.TarInfo("ghosttySim-gsim-v99.1.2/macos/Sources/App/AppDelegate.swift")
            contents = b"applicationLaunchTime = ProcessInfo.processInfo.systemUptime"
            delegate.size = len(contents)
            archive.addfile(delegate, BytesIO(contents))
        payload = data.getvalue()
        with patch.object(update, "urlopen", return_value=BytesIO(payload)):
            update.update(dict(tag_name="gsim-v99.1.2", draft=False, prerelease=False))
        check.assert_called_once()
        result = update.formula.read_text()
        self.assertIn('version "99.1.2"', result)
        self.assertIn("gsim-v99.1.2.tar.gz", result)
        self.assertIn(hashlib.sha256(payload).hexdigest(), result)
        self.assertNotIn("  revision ", result)
        self.assertEqual(result.split("  depends_on", 1)[1], self.original.split("  depends_on", 1)[1])


if __name__ == "__main__":
    main()
