"""Transport and setup must preserve unrelated refs, authority and source files."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())

class Transport(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-transport-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "source"
        self.repo.mkdir()
        self.remote = self.root / "remote.git"
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        self.git("init", "--bare", "-q", str(self.remote))
        self.git("remote", "add", "origin", str(self.remote))
        self.bb("init", "demo", "--remote", "origin")

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, text=True,
                              capture_output=True, check=True).stdout.strip()

    def bb(self, *args, code=0):
        p = subprocess.run([BB, "--json", *args], cwd=self.repo,
                           capture_output=True, text=True)
        self.assertEqual(code, p.returncode, p.stderr)
        return json.loads(p.stdout) if code == 0 else p

    def test_unsupported_source_path_does_not_leave_invalid_scaffold(self):
        fresh = self.root / "unsupported"
        fresh.mkdir()
        def git(*args):
            return subprocess.run(["git", *args], cwd=fresh, capture_output=True,
                                  text=True, check=True).stdout.strip()
        git("init", "-q")
        git("config", "user.name", "Test")
        git("config", "user.email", "test@localhost")
        (fresh / "line\nbreak").write_text("preserve source")
        git("add", ".")
        git("commit", "-qm", "Valid Git path, unsupported protocol path")
        head = git("rev-parse", "HEAD")
        index = (fresh / ".git/index").read_bytes()
        p = subprocess.run([BB, "init", "demo"], cwd=fresh, capture_output=True, text=True)
        self.assertEqual(2, p.returncode, p.stderr)
        self.assertFalse((fresh / ".botboard").exists())
        self.assertFalse((fresh / "AGENTS.md").exists())
        self.assertEqual(head, git("rev-parse", "HEAD"))
        self.assertEqual(index, (fresh / ".git/index").read_bytes())

    def test_board_push_does_not_publish_annotated_tags(self):
        tip = self.bb("status")["board_commit"]
        self.git("tag", "-a", "private-note", tip, "-m", "Keep local")
        self.git("config", "push.followTags", "true")
        self.bb("message", "send", "demo", "you", "all", "Board only")
        self.assertEqual("", self.git("ls-remote", "--tags", "origin"))
        self.assertTrue(self.git("rev-parse", "refs/tags/private-note"))

    def test_status_does_not_prune_local_tags(self):
        self.git("tag", "local-source", "HEAD")
        tag = self.git("rev-parse", "refs/tags/local-source")
        self.git("config", "fetch.prune", "true")
        self.git("config", "fetch.pruneTags", "true")
        self.bb("status")
        self.assertEqual(tag, self.git("rev-parse", "refs/tags/local-source"))

    def test_failed_remote_selection_preserves_existing_authority(self):
        before = self.git("config", "--get", "botboard.remote")
        self.git("remote", "add", "missing", str(self.root / "does-not-exist.git"))
        self.bb("init", "--bare", "--remote", "missing", code=4)
        self.assertEqual(before, self.git("config", "--get", "botboard.remote"))
        self.bb("status")

if __name__ == "__main__":
    unittest.main()
