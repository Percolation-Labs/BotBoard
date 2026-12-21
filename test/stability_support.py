"""Shared real-Git fixture for the finite v0 surface and batch suites."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest


class BoardCase(unittest.TestCase):
    binary = None

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-stability-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "source"
        self.repo.mkdir()
        self.authority = self.repo
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        (self.repo / "source.txt").write_text("committed")
        (self.repo / "parallel.txt").write_text("independent work")
        self.git("add", ".")
        self.git("commit", "-qm", "Source")
        self.bb("init", "demo")
        self.bb("agent", "register", "demo", "other", "Other")
        self.config = self.repo / ".botboard/project.json"
        paths = json.loads(self.config.read_text())["modules"]["project"]
        self.configure(finish_policy="commit", max_active_cards=100,
                       modules={"project": ["source.txt"],
                                "coordination": [p for p in paths if p != "source.txt"]})
        self.git("add", ".")
        self.git("commit", "-qm", "Scaffold and module boundaries")
        self.head = self.git("rev-parse", "HEAD")
        (self.repo / "parallel.txt").write_text("staged")
        self.git("add", "parallel.txt")
        (self.repo / "parallel.txt").write_text("unique unstaged")
        self.index = (self.repo / ".git/index").read_bytes()
        self.scratch = self.root / "scratch"
        self.scratch.mkdir()
        (self.scratch / "draft").write_text("unique draft")

    def git(self, *args, cwd=None):
        return subprocess.run(["git", *args], cwd=cwd or self.repo, text=True,
                              capture_output=True, check=True).stdout.strip()

    def call(self, *args):
        return subprocess.run([self.binary, "--json", *args], cwd=self.repo,
                              capture_output=True, text=True)

    def bb(self, *args, code=0):
        p = self.call(*args)
        self.assertEqual(code, p.returncode, (args, p.stderr))
        return json.loads(p.stdout) if code == 0 else p

    def tip(self):
        return self.git("rev-parse", "refs/heads/botboard", cwd=self.authority)

    def state(self):
        return json.loads(self.git("show", "refs/heads/botboard:state.json", cwd=self.authority))

    def reset_board(self, tip):
        self.git("update-ref", "refs/heads/botboard", tip, cwd=self.authority)

    def preserved(self):
        self.assertEqual(self.head, self.git("rev-parse", "HEAD"))
        self.assertEqual(self.index, (self.repo / ".git/index").read_bytes())
        self.assertEqual("unique unstaged", (self.repo / "parallel.txt").read_text())
        self.assertEqual("unique draft", (self.scratch / "draft").read_text())

    def configure(self, **updates):
        settings = json.loads(self.config.read_text())
        settings.update(updates)
        self.config.write_text(json.dumps(settings))
        self.bb("project", "configure")

    def card(self, name="one"):
        self.bb("card", "create", "demo", name, "Outcome", "Observed", "project")

    def claim(self, card="one", actor="you", operation=None):
        prefix = ["--operation", operation] if operation else []
        return self.bb(*prefix, "card", "claim", "demo", card, actor)["operation_id"]

    def checked(self, args, expected, operation="matrix-operation"):
        before = self.tip()
        command = ["--operation", operation, *args]
        result = self.bb(*command, code=expected)
        if expected:
            self.assertEqual(before, self.tip())
        else:
            after = self.tip()
            self.assertEqual(before, self.git("rev-parse", after + "^", cwd=self.authority))
            self.assertEqual(result, self.bb(*command))
            self.assertEqual(after, self.tip())
        self.preserved()
        # Public decoding must also accept every produced state.
        self.assertEqual(self.state(), self.bb("status")["state"])
        return result

    def remote(self):
        remote = self.root / "remote.git"
        self.git("init", "--bare", "-q", str(remote))
        self.git("remote", "add", "origin", str(remote))
        self.git("push", "-q", "origin", "refs/heads/botboard")
        self.bb("init", "--bare", "--remote", "origin")
        self.authority = remote
