"""Installer failure boundaries; accepts an actual locally built binary archive."""
import hashlib
import io
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest

ARCHIVE = Path(sys.argv.pop(1)).resolve()
INSTALL = Path(__file__).resolve().parents[1] / "ci/install.sh"


class Install(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-install-test-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.prefix = self.root / "prefix with spaces"

    def install(self, archive=ARCHIVE):
        return subprocess.run(["sh", str(INSTALL), "--archive", str(archive), "--prefix", str(self.prefix)],
                              text=True, capture_output=True)

    def test_install_upgrade_and_failed_upgrade(self):
        first = self.install()
        self.assertEqual(0, first.returncode, first.stderr)
        old = (self.prefix / "bin/bb").resolve()
        second = self.install()
        self.assertEqual(0, second.returncode, second.stderr)
        current = (self.prefix / "bin/bb").resolve()
        self.assertNotEqual(old, current)
        self.assertTrue(old.exists())
        bad = self.root / "bad.tar.gz"
        shutil.copyfile(ARCHIVE, bad)
        Path(str(bad) + ".sha256").write_text("0" * 64 + "  bad.tar.gz\n")
        self.assertNotEqual(0, self.install(bad).returncode)
        self.assertEqual(current, (self.prefix / "bin/bb").resolve())
        result = subprocess.run([str(current), "--version"], capture_output=True, text=True)
        self.assertEqual(0, result.returncode)
        self.assertEqual("bb " + (INSTALL.parent.parent / "VERSION").read_text().strip(), result.stdout.strip())

    def test_unrelated_binary_is_preserved(self):
        (self.prefix / "bin").mkdir(parents=True)
        (self.prefix / "bin/bb").write_text("not ours")
        self.assertNotEqual(0, self.install().returncode)
        self.assertEqual("not ours", (self.prefix / "bin/bb").read_text())

    def test_unrelated_symlink_is_preserved(self):
        (self.prefix / "bin").mkdir(parents=True)
        target = self.prefix / "libexec/botboard/custom/bin/bb"
        target.parent.mkdir(parents=True)
        target.write_text("not installer-owned")
        link = self.prefix / "bin/bb"
        link.symlink_to("../libexec/botboard/custom/bin/bb")
        result = self.install()
        self.assertNotEqual(0, result.returncode)
        self.assertEqual("../libexec/botboard/custom/bin/bb", str(link.readlink()))
        self.assertEqual("not installer-owned", target.read_text())

    def test_traversal_and_symlink_archives_refused(self):
        for kind in ["traversal", "symlink"]:
            archive = self.root / (kind + ".tar.gz")
            with tarfile.open(archive, "w:gz") as tar:
                item = tarfile.TarInfo("../escape" if kind == "traversal" else "pkg/link")
                if kind == "symlink":
                    item.type = tarfile.SYMTYPE
                    item.linkname = "/tmp/escape"
                    tar.addfile(item)
                else:
                    item.size = 1
                    tar.addfile(item, io.BytesIO(b"x"))
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            Path(str(archive) + ".sha256").write_text(digest + "  " + archive.name + "\n")
            self.assertNotEqual(0, self.install(archive).returncode)
            self.assertFalse(self.prefix.exists())


if __name__ == "__main__":
    unittest.main()
