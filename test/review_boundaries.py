"""Adversarial path, history and durable checkpoint regressions using real Git."""
import json
import os
import shlex
import shutil
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

BB = str(Path(sys.argv.pop(1)).resolve())

class Boundaries(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="bb-boundaries-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "source"
        self.repo.mkdir()
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@localhost")
        (self.repo / "sub").mkdir()
        (self.repo / "root.txt").write_text("root")
        (self.repo / "sub/child.txt").write_text("child")
        self.git("add", ".")
        self.git("commit", "-qm", "Source")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.repo, text=True).strip()

    def bb(self, *args, cwd=None, code=0, env=None):
        p = subprocess.run([BB, "--json", *args], cwd=cwd or self.repo,
                           capture_output=True, text=True, env=env)
        self.assertEqual(code, p.returncode, p.stderr)
        return json.loads(p.stdout) if code == 0 else p

    def wrapper(self, body):
        directory = self.root / "wrapper"
        directory.mkdir(exist_ok=True)
        script = directory / "git"
        real = shlex.quote(shutil.which("git"))
        script.write_text("#!/bin/sh\n" + body + f'\nexec {real} "$@"\n')
        script.chmod(0o755)
        return dict(os.environ, PATH=str(directory) + os.pathsep + os.environ["PATH"])

    def test_changed_capture_and_interrupted_restore_preserve_work(self):
        self.bb("init", "demo")
        self.bb("card", "create", "demo", "one", "Draft", "Recoverable", "project")
        attempt = self.bb("card", "claim", "demo", "one", "you")["operation_id"]
        scratch = self.root / "scratch"
        scratch.mkdir()
        (scratch / "a").write_text("original")
        (scratch / "b").write_text("second")
        marker = shlex.quote(str(self.root / "changed"))
        file = shlex.quote(str(scratch / "a"))
        env = self.wrapper(f'if [ "$1" = hash-object ] && [ ! -e {marker} ]; then '
                           f'touch {marker}; printf changed > {file}; fi')
        before = self.bb("status")
        self.bb("card", "hand-back", "demo", "one", "you", attempt, str(scratch), code=3, env=env)
        self.assertEqual(before, self.bb("status"))
        self.assertEqual("changed", (scratch / "a").read_text())
        self.bb("card", "hand-back", "demo", "one", "you", attempt, str(scratch))
        blob = self.git("hash-object", str(scratch / "b"))
        env = self.wrapper(f'if [ "$1" = show ] && [ "$2" = {blob} ]; then '
                           'echo "injected read failure" >&2; exit 1; fi')
        destination = self.root / "partial"
        before = self.bb("status")
        error = self.bb("card", "restore", "demo", "one", str(destination), code=4, env=env)
        self.assertIn("destination retained", error.stderr)
        self.assertEqual("changed", (destination / "a").read_text())
        self.assertEqual(before, self.bb("status"))
        self.bb("card", "restore", "demo", "one", str(destination), code=3)
        self.assertEqual("second", (scratch / "b").read_text())

    def test_nested_setup_and_instruction_display(self):
        head = self.git("rev-parse", "HEAD")
        index = (self.repo / ".git/index").read_bytes()
        nested = self.repo / "sub"
        self.bb("init", "demo", cwd=nested)
        paths = self.bb("status")["state"]["projects"][0]["modules"]["project"]
        self.assertIn("root.txt", paths)
        self.assertIn("sub/child.txt", paths)
        self.assertNotIn("child.txt", paths)
        self.bb("project", "configure", cwd=nested)
        output = self.root / "board.html"
        self.bb("board", "export", str(output), cwd=nested)
        self.assertIn("Shared-tree v0 work", output.read_text())
        self.assertEqual(head, self.git("rev-parse", "HEAD"))
        self.assertEqual(index, (self.repo / ".git/index").read_bytes())

    def test_whitespace_root_does_not_write_to_sibling(self):
        sibling = self.root / "collision"
        sibling.mkdir()
        target = self.root / "collision "
        self.repo.rename(target)
        self.repo = target
        self.bb("init", "demo")
        self.assertTrue((target / ".botboard/project.json").is_file())
        self.assertEqual([], list(sibling.iterdir()))

    def test_shallow_identity_refused_before_scaffold(self):
        self.git("commit", "--allow-empty", "-qm", "Second")
        clone = self.root / "shallow"
        subprocess.run(["git", "clone", "-q", "--depth=1", self.repo.as_uri(), str(clone)], check=True)
        error = self.bb("init", "demo", cwd=clone, code=2)
        self.assertIn("unshallow", error.stderr)
        self.assertFalse((clone / ".botboard").exists())
        self.bb("init", "--bare", cwd=clone)
        subprocess.run(["git", "fetch", "-q", "--unshallow"], cwd=clone, check=True)
        self.bb("init", "demo", cwd=clone)
        self.bb("project", "configure", cwd=clone)

    def test_checkpoint_survives_mutation_pruning_and_nested_restore(self):
        self.bb("init", "demo")
        self.bb("card", "create", "demo", "one", "Draft", "Restored exactly", "project")
        attempt = self.bb("card", "claim", "demo", "one", "you")["operation_id"]
        scratch = self.root / "scratch"
        (scratch / "empty/nested").mkdir(parents=True)
        executable = scratch / "run"
        executable.write_bytes(b"#!/bin/sh\nexit 0\n")
        executable.chmod(0o755)
        self.bb("card", "hand-back", "demo", "one", "you", attempt, str(scratch))
        state = self.bb("status")["state"]
        oid = state["cards"][0]["checkpoint"]
        path = "refs/heads/botboard:checkpoints/" + oid
        self.assertEqual(oid, self.git("rev-parse", path))
        self.bb("message", "send", "demo", "you", "all", "Another mutation")
        self.assertEqual(oid, self.git("rev-parse", path))
        self.git("reflog", "expire", "--expire=now", "--all")
        self.git("gc", "--prune=now")
        destination = self.root / "restored"
        self.bb("card", "restore", "demo", "one", str(destination), cwd=self.repo / "sub")
        self.assertTrue((destination / "empty/nested").is_dir())
        self.assertEqual(executable.read_bytes(), (destination / "run").read_bytes())
        self.assertTrue(os.stat(destination / "run").st_mode & 0o111)
        dangling = self.root / "dangling"
        dangling.symlink_to(self.root / "missing")
        self.bb("card", "restore", "demo", "one", str(dangling), code=3)
        self.assertTrue(dangling.is_symlink())

if __name__ == "__main__":
    unittest.main()
