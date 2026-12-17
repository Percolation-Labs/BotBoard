"""Real Git tests for source isolation and exact preparation observations."""
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())

class Edges(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-edges-")
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name)
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        self.bb("init", "demo")

    def git(self, *args, input=None):
        return subprocess.run(["git", *args], cwd=self.repo, input=input, text=True,
                              capture_output=True, check=True).stdout.strip()

    def bb(self, *args, code=0, env=None):
        p = subprocess.run([BB, "--json", *args], cwd=self.repo, env=env,
                           capture_output=True, text=True)
        self.assertEqual(code, p.returncode, p.stderr)
        return json.loads(p.stdout) if code == 0 else p

    def wrapper(self, body):
        directory = self.repo / "wrapper"
        directory.mkdir()
        script = directory / "git"
        real = shlex.quote(shutil.which("git"))
        script.write_text("#!/bin/sh\n" + body + f'\nexec {real} "$@"\n')
        script.chmod(0o755)
        return dict(os.environ, PATH=str(directory) + os.pathsep + os.environ["PATH"])

    def test_invalid_operation_has_no_setup_effects(self):
        directory = tempfile.TemporaryDirectory(prefix="bb-invalid-init-")
        self.addCleanup(directory.cleanup)
        fresh = Path(directory.name)
        result = subprocess.run([BB, "--operation", "invalid/id", "init", "demo"],
                                cwd=fresh, capture_output=True, text=True)
        self.assertEqual(2, result.returncode, result.stderr)
        self.assertEqual([], list(fresh.iterdir()))

    def test_symbolic_board_ref_cannot_initialize_source(self):
        self.git("symbolic-ref", "HEAD", "refs/heads/new-source")
        self.git("symbolic-ref", "refs/heads/alias", "refs/heads/new-source")
        self.git("config", "botboard.ref", "refs/heads/alias")
        self.bb("init", "--bare", code=2)
        self.assertEqual("", self.git("for-each-ref", "refs/heads/new-source"))
        self.assertEqual("refs/heads/new-source", self.git("symbolic-ref", "refs/heads/alias"))

    def test_ref_retarget_during_publication_preserves_source(self):
        self.git("update-ref", "-d", "refs/heads/botboard")
        self.git("symbolic-ref", "HEAD", "refs/heads/new-source")
        real = shlex.quote(shutil.which("git"))
        env = self.wrapper(f'if [ "$1" = update-ref ]; then {real} symbolic-ref '
                           'refs/heads/botboard refs/heads/new-source; fi')
        result = subprocess.run([BB, "init", "--bare"], cwd=self.repo, env=env,
                                capture_output=True, text=True)
        # Git versions differ on replacing a dangling symref with --no-deref.
        # Acceptance or refusal is safe; writing through it into source is not.
        self.assertIn(result.returncode, (0, 4), result.stderr)
        self.assertEqual("", self.git("for-each-ref", "refs/heads/new-source"))
        if result.returncode == 0:
            self.assertTrue(self.git("rev-parse", "refs/heads/botboard"))
            direct = subprocess.run(["git", "symbolic-ref", "-q", "refs/heads/botboard"],
                                    cwd=self.repo, capture_output=True)
            self.assertEqual(1, direct.returncode)
        else:
            self.assertIn("Initialization was not accepted", result.stderr)
            self.assertEqual("refs/heads/new-source", self.git("symbolic-ref", "refs/heads/botboard"))

    def test_checkpoint_uses_validated_base(self):
        self.bb("card", "create", "demo", "one", "Draft", "Pinned base", "project")
        attempt = self.bb("card", "claim", "demo", "one", "you")["operation_id"]
        base = self.git("rev-parse", "HEAD^{tree}")
        blob = self.git("hash-object", "-w", "--stdin", input="unrelated")
        tree = self.git("mktree", input=f"100644 blob {blob}\tother\n")
        other = self.git("commit-tree", tree, input="Unrelated root\n")
        scratch = self.repo / "scratch"
        scratch.mkdir()
        (scratch / "draft").write_text("preserve")
        real = shlex.quote(shutil.which("git"))
        env = self.wrapper(f'if [ "$1" = hash-object ]; then {real} update-ref HEAD {other}; fi')
        self.bb("card", "hand-back", "demo", "one", "you", attempt, str(scratch), env=env)
        checkpoint = self.bb("status")["state"]["cards"][0]["checkpoint"]
        self.assertEqual(base, self.git("rev-parse", checkpoint + ":base"))
        self.assertEqual(other, self.git("rev-parse", "HEAD"))

    def test_bundle_entrypoint_must_be_a_file(self):
        manifest = self.repo / ".botboard/bundle/manifest.json"
        data = json.loads(manifest.read_text())
        data["entrypoints"] = ["skills"]
        manifest.write_text(json.dumps(data))
        before = self.bb("status")
        self.bb("project", "configure", code=2)
        self.assertEqual(before, self.bb("status"))

if __name__ == "__main__":
    unittest.main()
